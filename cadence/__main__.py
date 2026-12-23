"""Run with python3 -m cadence. All personal outputs stay outside the checkout."""

import argparse
from contextlib import closing
from datetime import date
import json
import os
from pathlib import Path
import sqlite3
import sys
from tempfile import NamedTemporaryFile
from xml.etree.ElementTree import ParseError
from zipfile import BadZipFile

from .dashboard import snapshot
from .healthkit import apply_update, revision
from .render import render
from .review import review, saturday
from .store import connect, refresh, remember_summary


def write_private(target, content):
    with NamedTemporaryFile("w", encoding="utf-8", dir=target.parent, delete=False) as tmp:
        try:
            tmp.write(content)
            tmp.flush()
            os.replace(tmp.name, target)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def default_folder(home=None):
    """Reuse an existing private database in place without moving user files."""
    base = (home or Path.home()) / "Library/Application Support"
    current = base / "Cadence"
    previous = base / "Saturday"
    if not (current / "history.sqlite").exists() and (previous / "history.sqlite").exists():
        return previous
    return current


def _prepare(folder, inputs, end, *, receiving=False):
    if end.weekday() != 5 or end > date.today():
        raise ValueError("Choose a Saturday no later than today.")
    root = Path(__file__).resolve().parents[1]
    folder = folder.resolve()
    database = folder / "history.sqlite"
    report = folder / "Cadence.html"
    summary = folder / "Cadence.json"
    outputs = (database, report, summary, folder / "Saturday.html", folder / "Saturday.json")
    if folder.is_relative_to(root) or any(path.is_symlink() for path in outputs):
        raise ValueError("Choose a private folder outside the repository.")
    for path in inputs.values():
        if path.resolve().is_relative_to(root) or path.resolve() in outputs:
            raise ValueError("Keep original exports outside Git and separate from outputs.")
        if not path.is_file():
            raise ValueError("Input file missing. Check your export paths.")
    if not inputs and not database.exists() and not receiving:
        raise ValueError("Provide at least one export for your first review.")
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    return database, report, summary


def _generate(db, end, report, summary, payload=None):
    with db:
        if not db.in_transaction:
            db.execute("BEGIN IMMEDIATE")
        if payload is not None:
            accepted = apply_update(db, payload)
        data = review(db, end)
        result = snapshot(db, data)
        encoded = json.dumps(result, allow_nan=False, separators=(",", ":"))
        page = render(data, result["calendar_reviews"])
        remember_summary(db, encoded.encode("utf-8"))
    write_private(summary, encoded)
    write_private(report, page)
    if payload is not None:
        return json.dumps({"revision": accepted, "review": result}, allow_nan=False,
                          separators=(",", ":")).encode()
    return result


def build(folder, inputs, end):
    database, report, summary = _prepare(folder, inputs, end)
    with closing(connect(database)) as db:
        refresh(db, inputs)
        _generate(db, end, report, summary)
    return report


def receive_review(folder, address, end):
    from .receiver import receive
    from .pairing import present, wifi_address

    if not address:
        address = wifi_address()
    database, report, summary = _prepare(folder, {}, end, receiving=True)
    with closing(connect(database)) as db:
        try:
            receive(address, revision(db),
                    lambda body: _generate(db, end, report, summary, body), present)
        finally:
            if sys.stdout.isatty():
                print("\033[?1049l", end="", flush=True)
    return report


def main():
    parser = argparse.ArgumentParser(prog="python3 -m cadence",
                                     description="Cadence · See the rhythm in your routine.")
    parser.add_argument("--apple", type=Path, help="Complete Apple Health ZIP or export.xml")
    parser.add_argument("--nutrition", type=Path, help="MacroFactor nutrition XLSX")
    parser.add_argument("--workouts", type=Path, help="All-time granular workout CSV in pounds")
    parser.add_argument("--bridge", type=Path, metavar="WORKSPACE",
                        help="Refresh once from a validated Workout Bridge local-data folder")
    parser.add_argument("--receive", metavar="MAC_IP", nargs="?", const="",
                        help="Receive one HealthKit update on this Mac's private IPv4 address")
    parser.add_argument("--ending", type=date.fromisoformat, default=saturday(date.today()),
                        help="Review through Saturday YYYY-MM-DD")
    args = parser.parse_args()
    os.umask(0o077)
    folder = default_folder()
    inputs = {k: v for k, v in vars(args).items() if k in {"apple", "workouts", "nutrition"} and v}
    try:
        if args.bridge is not None:
            from .bridge_sync import refresh_workouts
            if inputs or args.receive is not None:
                parser.error("Run --bridge separately from file imports and --receive.")
            status = refresh_workouts(args.bridge, folder, args.ending)
            print(f"Checked {status['exports']} workout archives. "
                  f"Cadence has {status['sets']} sets across {status['days']} days. "
                  f"Conflicting days: {status['conflicts']}.")
        elif args.receive is not None:
            if inputs:
                parser.error("Run manual imports separately from --receive.")
            print(receive_review(folder, args.receive, args.ending))
        else:
            print(build(folder, inputs, args.ending))
    except (OSError, ValueError, BadZipFile, ParseError, RuntimeError, sqlite3.Error) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
