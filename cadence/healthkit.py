"""Validate and merge one ordered, read-only HealthKit change batch."""

from datetime import date, datetime, timedelta, timezone
from hashlib import sha256
import json
import math
import re
import unicodedata
from uuid import UUID

UNITS = {"steps": "count", "weight": "lb", "resting_hr": "bpm", "sleep": "h"}
STAMP = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d\d:[0-5]\d)")


def revision(db):
    row = db.execute("SELECT id FROM health_updates ORDER BY rowid DESC LIMIT 1").fetchone()
    return row[0] if row else "-"


def _require(valid):
    if not valid:
        raise ValueError("Invalid HealthKit update.")


def _identifier(text):
    _require(isinstance(text, str) and len(text) == 36)
    key = str(UUID(text))
    _require(key == text.lower())
    return key


def _timestamp(text):
    _require(isinstance(text, str) and STAMP.fullmatch(text))
    stamp = datetime.fromisoformat(text)
    _require(date(1900, 1, 1) <= stamp.date() <= date.today() + timedelta(days=2))
    return stamp


def _unique(fields):
    obj = dict(fields)
    _require(len(obj) == len(fields))
    return obj


def _changes(batch):
    seen = set()
    for removal, rows in ((True, batch["deleted"]), (False, batch["samples"])):
        for row in rows:
            keys = {"id", "metric"}
            if not removal:
                keys.update(("source", "start", "end", "zone", "value", "unit"))
            _require(isinstance(row, dict) and row.keys() == keys)
            key = _identifier(row["id"])
            metric = row["metric"]
            _require(isinstance(metric, str) and metric in UNITS and key not in seen)
            seen.add(key)
            if removal:
                yield key, metric, None
                continue
            for name in ("source", "zone"):
                text = row[name]
                _require(isinstance(text, str) and 0 < len(text) <= 256 and text.strip()
                         and all(c.isprintable() or unicodedata.category(c) == "Zs" for c in text))
            start, end = _timestamp(row["start"]), _timestamp(row["end"])
            value = row["value"]
            _require(end >= start and row["unit"] == UNITS[metric]
                     and type(value) in (int, float) and 0 <= value < 1e12)
            if metric == "sleep":
                duration = (end - start).total_seconds() / 3600
                _require(math.isclose(duration, value, abs_tol=1e-6))
            row["day"] = (end if metric == "sleep" else start).date().isoformat()
            yield key, metric, row


def apply_update(db, payload):
    """Apply inside the caller's transaction so review failures can roll back too."""
    if not db.in_transaction:
        raise RuntimeError("HealthKit updates require a transaction.")
    batch = json.loads(payload, object_pairs_hook=_unique)
    _require(isinstance(batch, dict) and batch.keys() ==
             {"version", "id", "parent", "samples", "deleted"})
    _require(type(batch["version"]) is int and batch["version"] == 1)
    _require(isinstance(batch["samples"], list) and isinstance(batch["deleted"], list))
    _require(len(batch["samples"]) + len(batch["deleted"]) <= 200_000)
    current = revision(db)
    key = _identifier(batch["id"])
    digest = sha256(payload).hexdigest()
    if current == key and db.execute(
        "SELECT 1 FROM health_updates WHERE id=? AND digest=?", (key, digest)
    ).fetchone():
        return key
    if batch["parent"] != current or db.execute(
        "SELECT 1 FROM health_updates WHERE id=?", (key,)
    ).fetchone():
        raise ValueError("Out-of-order HealthKit update. Pair with the current Mac review.")
    if current == "-" and not batch["samples"]:
        raise ValueError("The first HealthKit update needs readable samples.")

    now = datetime.now(timezone.utc).isoformat()
    db.execute("DELETE FROM review_cache")
    db.execute("""INSERT INTO files VALUES ('healthkit',?,?,'{}')
                  ON CONFLICT(family) DO UPDATE SET sha256=excluded.sha256, imported=excluded.imported""",
               (digest, now))
    for identity, metric, sample in _changes(batch):
        previous = db.execute("SELECT metric FROM health_ids WHERE id=?", (identity,)).fetchone()
        _require(not previous or previous[0] == metric)
        db.execute("INSERT OR IGNORE INTO health_ids VALUES (?,?)", (identity, metric))
        db.execute("DELETE FROM samples WHERE family='healthkit' AND identity=?", ("id:" + identity,))
        if sample:
            # Keep this marker after a move or deletion so an old XML day cannot reappear.
            db.execute("INSERT OR IGNORE INTO health_days VALUES (:metric,:source,:day)", sample)
            db.execute("""
                INSERT INTO samples(family,metric,source,start,end,day,value,unit,raw_unit,identity,zone)
                VALUES ('healthkit',:metric,:source,:start,:end,:day,:value,:unit,:unit,:identity,:zone)
            """, dict(sample, identity="id:" + identity))
    db.execute("INSERT INTO health_updates VALUES (?,?,?)", (key, digest, now))
    return key
