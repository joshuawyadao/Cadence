"""Run with python3 -m saturday. All personal outputs stay outside the checkout."""

import argparse
from contextlib import closing
from datetime import date
import json
import os
from pathlib import Path
import sqlite3
from tempfile import NamedTemporaryFile
from xml.etree.ElementTree import ParseError
from zipfile import BadZipFile

from .dashboard import snapshot
from .render import render
from .review import review, saturday
from .store import connect, refresh


def write_private(target, content):
    with NamedTemporaryFile("w", encoding="utf-8", dir=target.parent, delete=False) as tmp:
        try:
            tmp.write(content)
            tmp.flush()
            os.replace(tmp.name, target)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def build(folder, inputs, end):
    if end.weekday() != 5 or end > date.today():
        raise ValueError("Choose a Saturday no later than today.")
    root = Path(__file__).resolve().parents[1]
    folder = folder.resolve()
    database = folder / "history.sqlite"
    report = folder / "Saturday.html"
    summary = folder / "Saturday.json"
    outputs = (database, report, summary)
    if folder.is_relative_to(root) or any(path.is_symlink() for path in outputs):
        raise ValueError("Choose a private folder outside the repository.")
    for path in inputs.values():
        if path.resolve().is_relative_to(root) or path.resolve() in outputs:
            raise ValueError("Keep original exports outside Git and separate from outputs.")
        if not path.is_file():
            raise ValueError("Input file missing. Check your export paths.")
    if not inputs and not database.exists():
        raise ValueError("Provide at least one export for your first review.")
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    with closing(connect(database)) as db:
        refresh(db, inputs)
        data = review(db, end)
        encoded = json.dumps(snapshot(db, data), allow_nan=False, separators=(",", ":"))
    page = render(data)
    write_private(summary, encoded)
    write_private(report, page)
    return report


def main():
    parser = argparse.ArgumentParser(description="Refresh local snapshots and write a private review.")
    parser.add_argument("--apple", type=Path, help="Complete Apple Health ZIP or export.xml")
    parser.add_argument("--nutrition", type=Path, help="MacroFactor nutrition XLSX")
    parser.add_argument("--workouts", type=Path, help="All-time granular workout CSV in pounds")
    parser.add_argument("--ending", type=date.fromisoformat, default=saturday(date.today()),
                        help="Review through Saturday YYYY-MM-DD")
    args = parser.parse_args()
    os.umask(0o077)
    folder = Path.home() / "Library/Application Support/Saturday"
    inputs = {k: v for k, v in vars(args).items() if k != "ending" and v is not None}
    try:
        print(build(folder, inputs, args.ending))
    except (OSError, ValueError, BadZipFile, ParseError, RuntimeError, sqlite3.Error) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
