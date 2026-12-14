"""Local snapshots. A new export replaces only its own source family."""

import hashlib
import json
import sqlite3
from collections import Counter
from datetime import datetime, timezone

from .strength import read_sets


def connect(path):
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys=ON")
    db.execute("PRAGMA temp_store=MEMORY")
    db.executescript("""
        CREATE TABLE IF NOT EXISTS files (
            family TEXT PRIMARY KEY, sha256 TEXT NOT NULL, imported TEXT NOT NULL,
            skipped TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS samples (
            family TEXT REFERENCES files ON DELETE CASCADE,
            metric TEXT, source TEXT, start TEXT, end TEXT, day TEXT,
            value REAL, unit TEXT, raw_unit TEXT, identity TEXT, zone TEXT,
            duplicates INTEGER DEFAULT 0, conflict INTEGER DEFAULT 0,
            PRIMARY KEY(family, metric, source, identity)
        );
        CREATE INDEX IF NOT EXISTS by_day ON samples(day);
        CREATE TABLE IF NOT EXISTS sets (
            row_number INTEGER PRIMARY KEY, day TEXT, workout TEXT, exercise TEXT,
            kind TEXT, base REAL, load REAL, reps REAL, rir REAL
        );
    """)
    return db


def _digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def _rows(family, samples):
    for s in samples:
        # Group sleep by the recorded end date. Preserve both original offsets.
        day = (s.end if s.metric == "sleep" else s.start)[:10]
        identity = "id:" + s.key if s.key else json.dumps(
            [s.start, s.end, s.value, s.unit], separators=(",", ":")
        )
        yield (family, s.metric, s.source, s.start, s.end, day,
               s.value, s.unit, s.raw_unit, identity, s.zone)


def refresh(db, inputs):
    """Refresh all supplied snapshots together or roll the entire batch back."""
    with db:
        for family, path in inputs.items():
            digest = _digest(path)
            if db.execute("SELECT 1 FROM files WHERE family=? AND sha256=?",
                          (family, digest)).fetchone():
                continue
            db.execute("DELETE FROM files WHERE family=?", (family,))
            db.execute("INSERT INTO files VALUES(?,?,?,?)",
                       (family, digest, datetime.now(timezone.utc).isoformat(), "{}"))
            skipped = Counter()
            if family == "workouts":
                db.execute("DELETE FROM sets")
                count = db.executemany("INSERT INTO sets VALUES(?,?,?,?,?,?,?,?,?)",
                                       read_sets(path)).rowcount
            else:
                if family == "apple":
                    from .apple import read_apple as reader
                elif family == "nutrition":
                    from .nutrition import read_nutrition as reader
                else:
                    raise ValueError("Unsupported input type.")
                count = db.executemany("""
                    INSERT INTO samples
                        (family,metric,source,start,end,day,value,unit,raw_unit,identity,zone)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?)
                    ON CONFLICT(family,metric,source,identity) DO UPDATE SET
                        duplicates=duplicates+1,
                        conflict=conflict OR value!=excluded.value OR unit!=excluded.unit
                            OR start!=excluded.start OR end!=excluded.end
                """, _rows(family, reader(path, skipped))).rowcount
            if not count:
                raise ValueError(f"No usable {family} rows. Keeping the previous snapshots.")
            if digest != _digest(path):
                raise ValueError("An export changed while reading. Retry with a stable copy.")
            db.execute("UPDATE files SET skipped=? WHERE family=?",
                       (json.dumps(skipped), family))
