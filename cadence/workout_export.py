"""Mac-only handoff from a staged workout export to verified Bridge archives."""

import csv
from datetime import date, datetime, timezone
from hashlib import file_digest
import json
import os
from pathlib import Path
import shutil
import stat
import sys
import tempfile
from xml.etree.ElementTree import ParseError
from zipfile import BadZipFile

ROOT = Path(__file__).resolve().parents[1]
if __package__ in (None, ""):
    sys.path.insert(0, str(ROOT))

from cadence.__main__ import default_folder
from cadence._bridge.importers import load_exercise_log_with_diagnostics
from cadence._bridge.ooxml import XlsxPackage
from cadence.bridge_sync import refresh_workouts
from cadence.bridge_workspace import EmptyWorkspace, InvalidArchive, WorkspaceError, archives
from cadence.strength import set_values


class InvalidLog(ValueError):
    pass


class PublishError(ValueError):
    pass


def _digest(path):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest()


def _regular(path):
    try:
        info = path.lstat()
    except OSError as exc:
        raise InvalidLog("The staged workout export is missing.") from exc
    if not stat.S_ISREG(info.st_mode) or info.st_size == 0:
        raise InvalidLog("Expected a complete regular export.")
    return info


def _verify_existing_archive(path, size, digest):
    """Accept an interrupted publication only after checking the complete file."""
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size != size:
        raise PublishError("The archive destination is not a matching regular file.")
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        if (not os.path.samestat(info, os.fstat(stream.fileno()))
                or file_digest(stream, "sha256").hexdigest() != digest):
            raise PublishError("The existing workout archive does not match the export.")
    return info


def _archive(workspace, source, before, digest, validation):
    """Publish the complete file first, then expose it to both readers via a manifest."""
    now = datetime.now(timezone.utc)
    span = f"{validation['first_workout']}_to_{validation['last_workout']}"
    name = f"{now.date()}--{span}--MacroFactor-Exercise-Log--{digest[:12]}{source.suffix.lower()}"
    destination = workspace / "archive" / "macrofactor" / name
    manifest = workspace / "manifests" / now.strftime("%Y%m%dT%H%M%S%fZ--ingest.json")
    entry = {
        "kind": "macrofactor", "source": str(source), "original_name": source.name,
        "source_modified_at": datetime.fromtimestamp(before.st_mtime, timezone.utc).isoformat(),
        "archive": str(destination), "sha256": digest, "bytes": before.st_size,
        "deduplicated": False, "validation": validation,
    }
    payload = {"schema_version": 2, "workspace": str(workspace), "ingested_at": now.isoformat(),
               "entries": [entry], "current": {}, "errors": []}
    try:
        with (tempfile.NamedTemporaryFile(dir=destination.parent, prefix=".cadence-") as copy,
              tempfile.NamedTemporaryFile(dir=manifest.parent, prefix=".cadence-") as metadata):
            with os.fdopen(os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as original:
                if not os.path.samestat(before, os.fstat(original.fileno())):
                    raise InvalidLog("The staged export was replaced.")
                shutil.copyfileobj(original, copy)
            copy.flush()
            os.fsync(copy.fileno())
            if _digest(Path(copy.name)) != digest or _digest(source) != digest:
                raise InvalidLog("The staged export changed during publication.")
            # A crash between links can leave a complete archive without a manifest.
            try:
                os.link(copy.name, destination)
            except FileExistsError:
                archive = _verify_existing_archive(destination, before.st_size, digest)
                entry["deduplicated"] = True
            else:
                archive = os.fstat(copy.fileno())
            try:
                metadata.write(json.dumps(payload).encode("utf-8"))
                metadata.flush()
                os.fsync(metadata.fileno())
                current = destination.lstat()
                if (not os.path.samestat(archive, current) or current.st_size != archive.st_size
                        or current.st_mtime_ns != archive.st_mtime_ns):
                    raise PublishError("The workout archive changed during publication.")
                os.link(metadata.name, manifest)
            except OSError:
                if not entry["deduplicated"] and os.path.samestat(archive, destination.lstat()):
                    destination.unlink()
                raise
    except OSError as exc:
        raise PublishError("Could not publish the workout archive.") from exc


def publish(workspace: Path, source: Path, folder: Path):
    workspace = Path(workspace)
    source = Path(source)
    if not workspace.is_absolute() or not source.is_absolute() or source.suffix.lower() not in {".csv", ".xlsx"}:
        raise InvalidLog("Expected an absolute CSV or XLSX path.")
    if (folder.resolve().is_relative_to(workspace.resolve()) or workspace.resolve().is_relative_to(folder.resolve())
            or workspace.resolve().is_relative_to(ROOT)):
        raise WorkspaceError("Keep the Bridge workspace separate from Cadence and its history.")
    if source.is_symlink() or source.parent.is_symlink():
        raise InvalidLog("Export path must be a regular file.")
    before = _regular(source)
    digest = _digest(source)
    try:
        if source.suffix.lower() == ".csv":
            # DictReader pads truncated rows. Require a complete record before parsing.
            with source.open(encoding="utf-8-sig", newline="") as stream:
                rows = csv.reader(stream, strict=True)
                columns = len(next(rows, []))
                if any(row and len(row) != columns for row in rows):
                    raise InvalidLog("The workout export has a partial row.")
        elif len(XlsxPackage(source).sheets) != 1:
            # The archive preserves the entire file, including any unrelated sheets.
            raise InvalidLog("Export the workout log alone.")
        parsed = load_exercise_log_with_diagnostics(source)
        if parsed.skipped_rows or not parsed.records:
            raise InvalidLog("The workout log is incomplete.")
        records = parsed.records
        for record in records:
            set_values(record)  # Reject nonfinite values before writing anything to Bridge.
            if not record.exercise or not record.set_type:
                raise InvalidLog("The workout log contains an incomplete set.")
            if record.reps is None and not record.has_set_duration_or_distance:
                raise InvalidLog("The workout log contains an unmeasured set.")
            if record.reps is not None and record.reps < 0:
                raise InvalidLog("The workout log contains negative reps.")
        # Archive the full log. Match Bridge's positive-rep rule for the review.
        completed = [r.workout_date for r in records if r.reps is not None and r.reps > 0]
        if not completed:
            raise InvalidLog("The workout log has no completed sets.")
        first = min(r.workout_date for r in records)
        last = max(r.workout_date for r in records)
        if last > date.today():
            raise InvalidLog("The log contains a future workout.")
    except (OSError, ValueError, OverflowError, csv.Error, BadZipFile, ParseError, RuntimeError) as exc:
        raise InvalidLog("The export is not a complete pound workout log.") from exc
    after = _regular(source)
    if (not os.path.samestat(before, after) or before.st_size != after.st_size
            or before.st_mtime_ns != after.st_mtime_ns or _digest(source) != digest):
        raise InvalidLog("The export changed while being validated.")
    # Verify every existing archive before adding one. An empty workspace is valid.
    try:
        existing = archives(workspace)
    except EmptyWorkspace:
        existing = ()
    if not any(entry.digest == digest for entry in existing):
        validation = {"type": "macrofactor_export", "first_workout": first.isoformat(),
                      "last_workout": last.isoformat(), "row_count": len(records),
                      "exercise_count": len({r.exercise for r in records if r.exercise})}
        _archive(workspace, source, before, digest, validation)
    result = refresh_workouts(workspace, folder)
    result["exportLatest"] = max(completed).isoformat()
    return result


def main():
    os.umask(0o077)
    try:
        body = sys.stdin.buffer.read(16385)
        if len(body) > 16384:
            return 13
        request = json.loads(body)
        if (not isinstance(request, dict) or set(request) != {"workspace", "file"}
                or not all(isinstance(value, str) for value in request.values())):
            return 13
        result = publish(Path(request["workspace"]), Path(request["file"]), default_folder())
    except WorkspaceError:
        return 10
    except EmptyWorkspace:
        return 11
    except InvalidArchive:
        return 12
    except InvalidLog:
        return 13
    except PublishError:
        return 14
    except Exception:
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
