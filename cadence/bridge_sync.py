"""Local Mac entry point for the read-only Workout Bridge connection."""

from collections import Counter, defaultdict
from contextlib import closing
import csv
from datetime import date, datetime, timezone
from decimal import DecimalException
from hashlib import sha256
import json
import os
from pathlib import Path
import sys
from xml.etree.ElementTree import ParseError
from zipfile import BadZipFile

# Isolated mode ignores the ambient Python path, including the selected workspace.
ROOT = Path(__file__).resolve().parents[1]
if __package__ in (None, ""):
    sys.path.insert(0, str(ROOT))

from cadence.__main__ import _generate, _prepare, default_folder
from cadence._bridge.importers import load_exercise_log_with_diagnostics
from cadence.app_sync import _current_review
from cadence.bridge_workspace import Archive, EmptyWorkspace, InvalidArchive, WorkspaceError, archives
from cadence.review import saturday
from cadence.store import connect
from cadence.strength import set_values


def _read(source: Archive):
    """Verify the metadata against the parsed export before selecting completed sets."""
    log = load_exercise_log_with_diagnostics(source.path)
    dates = [r.workout_date for r in log.records]
    if (not dates or (source.count is not None and source.count != len(dates))
            or min(dates) != source.first or max(dates) != source.last):
        raise InvalidArchive("Workout dates or row count differ from the Bridge manifest.")
    days = defaultdict(list)
    for record in log.records:
        if not record.exercise or not record.set_type or record.reps is None:
            continue
        if not record.reps.is_finite():
            raise InvalidArchive("Invalid repetition count.")
        if record.reps > 0:
            days[record.workout_date].append(record)
    if not days:
        raise InvalidArchive("The archive has no completed sets.")
    # Mirror Bridge's broad-history ranking. Ties use the original modification
    # time and digest, never which filename or manifest we encountered first.
    rank = (not log.skipped_rows, len(days), (max(days) - min(days)).days,
            sum(map(len, days.values())), max(days), source.modified, source.digest)
    return rank, source.digest, days


def _identity(row):
    day, workout, lift, kind, base, weight, reps, rir = row
    return (workout, lift, kind.casefold(), base, weight, reps, rir)


def _consolidate(sources):
    """A date is one multiset of sets. A second export is never a second workout."""
    selected = {}
    conflicts = set()
    try:
        for _, digest, days in sorted(map(_read, sources), reverse=True):
            for day, records in days.items():
                rows = [set_values(r) for r in records]
                signature = Counter((_identity(row), r.workout_duration_seconds)
                                    for row, r in zip(rows, records, strict=True))
                key = day.isoformat()
                if key in selected:
                    previous = selected[key][0]
                    if signature <= previous:
                        continue
                    if not previous <= signature:
                        conflicts.add(key)
                        continue
                selected[key] = signature, digest, rows
    except (OSError, ValueError, OverflowError, DecimalException, csv.Error, KeyError,
            BadZipFile, ParseError, RuntimeError) as exc:
        raise InvalidArchive("A validated workout archive could not be read.") from exc
    return selected, conflicts


def _apply(db, sources, fingerprint, selected, conflicts):
    # Older manual importers replace files and sets but leave Bridge bookkeeping
    # untouched. Revoke every old date before recording the next snapshot.
    if not db.execute("""
        SELECT 1 FROM bridge_snapshot JOIN files USING (sha256)
        WHERE family='workouts'
    """).fetchone():
        db.execute("DELETE FROM bridge_days")
    # A new Bridge winner can correct a date previously supplied by an archive
    # still in this workspace. Never replace unrelated manual history on conflict.
    active = {source.digest for source in sources}
    owners = dict(db.execute("SELECT day, source_sha256 FROM bridge_days"))
    for day, (_, digest, rows) in sorted(selected.items()):
        previous = Counter(_identity(row) for row in db.execute(
            "SELECT day,workout,exercise,kind,base,load,reps,rir FROM sets WHERE day=?", (day,)))
        incoming = Counter(map(_identity, rows))
        if incoming < previous:
            continue
        # A matching export does not give Bridge permission to replace a manual date later.
        if incoming == previous and day not in owners:
            continue
        if not previous <= incoming:
            conflicts.add(day)
            if owners.get(day) not in active:
                continue
        if previous != incoming:
            db.execute("DELETE FROM sets WHERE day=?", (day,))
            db.executemany("INSERT INTO sets(day,workout,exercise,kind,base,load,reps,rir) "
                           "VALUES(?,?,?,?,?,?,?,?)", rows)
        db.execute("INSERT OR REPLACE INTO bridge_days VALUES(?,?)", (day, digest))
    notices = {"conflicting_workout_days": len(conflicts)} if conflicts else {}
    db.execute("INSERT OR REPLACE INTO files VALUES('workouts',?,?,?)",
               (fingerprint, datetime.now(timezone.utc).isoformat(), json.dumps(notices)))
    db.execute("DELETE FROM review_cache")


def refresh_workouts(workspace: Path, folder: Path, end: date | None = None):
    """Check the selected workspace once. Return only aggregate status to the Mac."""
    end = end or saturday(date.today())
    root = workspace.expanduser()
    if folder.resolve().is_relative_to(root.resolve()) or root.resolve().is_relative_to(ROOT):
        raise WorkspaceError("Keep the Bridge workspace separate from Cadence and its history.")
    sources = archives(root)
    inputs = [(s.digest, s.modified, s.first.isoformat(), s.last.isoformat(), s.count) for s in sources]
    fingerprint = sha256(json.dumps(["bridge-v1", inputs]).encode()).hexdigest()
    database, report, summary = _prepare(folder, {}, end, receiving=True)
    with closing(connect(database)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        saved = db.execute("SELECT skipped FROM files WHERE family='workouts' AND sha256=?",
                           (fingerprint,)).fetchone()
        if saved is None:
            selected, conflicts = _consolidate(sources)
            if archives(root) != sources:
                raise InvalidArchive("The Bridge workspace changed during refresh. Retry when stable.")
            _apply(db, sources, fingerprint, selected, conflicts)
            count = len(conflicts)
        else:
            count = json.loads(saved[0]).get("conflicting_workout_days", 0)
        # Also recognize an unchanged, verified Bridge snapshot from before
        # this marker existed. Subsequent unchanged refreshes stay read-only.
        db.execute("""
            INSERT INTO bridge_snapshot VALUES (1, ?)
            ON CONFLICT(id) DO UPDATE SET sha256=excluded.sha256
            WHERE bridge_snapshot.sha256 != excluded.sha256
        """, (fingerprint,))
        sets, days, latest = db.execute(
            "SELECT count(*),count(DISTINCT day),max(day) FROM sets").fetchone()
        if saved is None:
            _generate(db, end, report, summary)
            changed = True
        else:
            _, changed = _current_review(db, database, report, summary, end)
        return dict(exports=len(sources), sets=sets, days=days, latest=latest,
                    conflicts=count, changed=changed)


def main():
    # Local app only. The paired endpoint has no workspace or file selection command.
    os.umask(0o077)
    try:
        encoded = sys.stdin.buffer.read(16385)
        if len(encoded) > 16384 or not encoded.startswith(b"/"):
            return 10
        result = refresh_workouts(Path(encoded.decode("utf-8")), default_folder())
    except WorkspaceError:
        return 10
    except EmptyWorkspace:
        return 11
    except InvalidArchive:
        return 12
    except Exception:
        # Do not send paths or health data to process logs.
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
