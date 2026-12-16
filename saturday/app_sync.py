"""Private request entry point for Saturday's bundled Mac history engine."""

from contextlib import closing
from datetime import date
import json
import os
from pathlib import Path
import sys

# Isolated Python omits the script directory from sys.path. Admit only our bundled tree.
ROOT = Path(__file__).resolve().parents[1]
if __package__ in (None, ""):
    sys.path.insert(0, str(ROOT))

from saturday.__main__ import _generate, _prepare
from saturday.healthkit import _identifier, _unique, revision
from saturday.review import saturday
from saturday.store import connect

MAX_BODY = 64 * 1024 * 1024


def _current_review(db, database: Path, report: Path, summary: Path, end: date):
    try:
        if min(report.stat().st_mtime_ns, summary.stat().st_mtime_ns) < database.stat().st_mtime_ns:
            raise ValueError("The review needs an update.")
        data = json.loads(summary.read_text(encoding="utf-8"))
        if (data["version"] != 1 or [p["id"] for p in data["periods"]] !=
                ["4", "12", "26", "all"] or
                any(p["end"] != end.isoformat() or p.get("partial") != (end >= date.today())
                    for p in data["periods"])):
            raise ValueError("The review is from another Saturday.")
        return data
    except (OSError, ValueError, KeyError, TypeError):
        # Rebuild after a manual import, an older Saturday or missing output.
        _generate(db, end, report, summary)
        return json.loads(summary.read_text(encoding="utf-8"))


def exchange(body: bytes, folder: Path, end: date | None = None) -> bytes:
    """Empty request probes the revision; empty changes return a fresh review."""
    if len(body) > MAX_BODY:
        raise ValueError("Update exceeds the size limit.")
    end = end or saturday(date.today())
    database, report, summary = _prepare(folder, {}, end, receiving=True)
    with closing(connect(database)) as db:
        if not body:
            return revision(db).encode("ascii")
        request = json.loads(body, object_pairs_hook=_unique)
        if not isinstance(request, dict) or set(request) != {"version", "id", "parent", "samples", "deleted"}:
            raise ValueError("Invalid update.")
        _identifier(request["id"])
        if (type(request["version"]) is not int or request["version"] != 1 or
                not isinstance(request["samples"], list) or
                not isinstance(request["deleted"], list)):
            raise ValueError("Invalid update.")
        if request["samples"] == [] and request["deleted"] == []:
            if request["parent"] != revision(db):
                raise ValueError("Out-of-order update.")
            if revision(db) == "-":
                raise ValueError("The first review needs readable samples.")
            data = _current_review(db, database, report, summary, end)
            return json.dumps({"revision": revision(db), "review": data},
                              allow_nan=False, separators=(",", ":")).encode()
        return _generate(db, end, report, summary, body)


def main() -> None:
    os.umask(0o077)
    folder = Path.home() / "Library/Application Support/Saturday"
    try:
        data = sys.stdin.buffer.read(MAX_BODY + 1)
        result = exchange(data, folder)
    except Exception:
        # The transport reports failure without leaking records or local paths.
        sys.stderr.write("Saturday could not update the local review.\n")
        raise SystemExit(1)
    sys.stdout.buffer.write(result)


if __name__ == "__main__":
    main()
