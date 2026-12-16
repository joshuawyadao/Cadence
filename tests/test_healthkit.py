"""Synthetic HealthKit changes over a pre-existing Saturday store."""

from datetime import date
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from uuid import uuid4

from saturday.__main__ import _generate
from saturday.healthkit import apply_update, revision
from saturday.review import review
from saturday.store import connect, refresh
from tests.test_review import END, START, record


def sample(value=300, **fields):
    row = dict(id=str(uuid4()), metric="steps", unit="count", value=value,
               start=f"{END}T08:00:00.000-07:00", end=f"{END}T08:05:00.000-07:00",
               source="A", zone="America/Los_Angeles")
    return row | fields


def batch(parent="-", samples=(), deleted=(), **fields):
    return json.dumps(dict(version=1, parent=parent, id=str(uuid4()),
                           samples=samples, deleted=deleted) | fields).encode()


class HealthKitTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.db = connect(self.folder / "history.sqlite")
        self.addCleanup(self.db.close)

    def merge(self, payload):
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            return apply_update(self.db, payload)

    def manual(self, records):
        path = self.folder / "export.xml"
        path.write_text(f"<HealthData>{records}</HealthData>")
        refresh(self.db, {"apple": path})

    def trends(self):
        return review(self.db, END)["trends"]

    def test_legacy_days_survive_partial_changes_and_reimports(self):
        original = record(START, 100) + record(END, 200)
        self.manual(original)
        a = sample()
        b = sample(40, start=f"{END}T09:00:00Z", end=f"{END}T09:05:00Z")
        first = batch(samples=[a, b])
        parent = self.merge(first)
        self.assertEqual(parent, self.merge(first))
        self.assertEqual(self.db.execute("SELECT count(*) FROM health_updates").fetchone()[0], 1)
        self.assertEqual(self.trends()["steps"]["prior"]["average"], 100)
        self.assertEqual(self.trends()["steps"]["recent"]["average"], 340)
        parent = self.merge(batch(parent, [a | {"value": 200}]))
        self.assertEqual(self.trends()["steps"]["recent"]["average"], 240)
        self.manual(original + record(END, 8888, source="Other"))
        self.assertEqual(self.trends()["steps"]["recent"]["average"], 240)
        parent = self.merge(batch(parent, deleted=[dict(metric="steps", id=b["id"])]))
        self.assertEqual(self.trends()["steps"]["recent"]["average"], 200)
        self.manual(original)
        self.merge(batch(parent, deleted=[dict(metric="steps", id=a["id"])]))
        self.assertEqual(self.trends()["steps"]["dates"], [str(START)])
        self.assertEqual(self.db.execute("SELECT count(*) FROM samples WHERE family='apple'").fetchone()[0], 2)
        self.assertEqual(self.db.execute("PRAGMA integrity_check").fetchone()[0], "ok")

    def test_move_and_unknown_deletion_mask_matching_xml_uuids(self):
        a, b = sample(), sample()
        self.manual(record(START, 10, key=a["id"].upper()) + record(START, 15, key=b["id"]))
        parent = self.merge(batch(samples=[a], deleted=[dict(metric="steps", id=b["id"])]))
        self.assertEqual(self.trends()["steps"]["dates"], [str(END)])
        self.merge(batch(parent, [a | {"source": "Other"}]))
        self.assertEqual(self.trends()["steps"]["source"], "Other")
        self.assertEqual(self.db.execute("SELECT count(*) FROM review_samples").fetchone()[0], 1)

    def test_late_replay_forks_and_malformed_rows_roll_back(self):
        a = sample()
        first = batch(samples=[a])
        parent = self.merge(first)
        current = self.merge(batch(parent, [a | {"value": 100}]))
        invalid = [first, batch(parent, [a]), batch(current, [a], id=parent),
                   batch(current, [a, a]), batch(current, [a], version=True),
                   batch(current, [a], deleted=[dict(metric="steps", id=a["id"])]),
                   batch(current, [a | dict(metric="weight", unit="lb")]),
                   b'{"id":"x","id":"y"}', b"{"]
        for changes in (dict(value=float("nan")), dict(value=-1), dict(unit="kg"), dict(zone=""),
                        dict(value=True), dict(metric="bogus"), dict(start="2024-03-30T05:00:00"),
                        dict(start="2024-03-30T05:00:00+00:60"), dict(end="2024-01-01T00:00:00Z"),
                        dict(source="bad\nsource"), dict(id="bad")):
            invalid.append(batch(current, [a, sample(**changes)]))
        for payload in invalid:
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                self.merge(payload)
            self.assertEqual(revision(self.db), current)
            self.assertEqual(self.trends()["steps"]["recent"]["average"], 100)

    def test_sleep_offsets_partial_access_and_empty_delta(self):
        with self.assertRaises(ValueError):
            self.merge(batch())
        a = sample(7, metric="sleep", unit="h", start="2024-03-09T23:00:00-08:00",
                   end="2024-03-10T07:00:00-07:00")
        b = sample(60, metric="resting_hr", unit="bpm")
        c = sample(160, metric="weight", unit="lb")
        parent = self.merge(batch(samples=[a, b, c]))
        self.merge(batch(parent))
        trends = self.trends()
        self.assertEqual(trends["sleep"]["recent"]["average"], 7)
        self.assertEqual(trends["sleep"]["dates"], ["2024-03-10"])
        self.assertEqual(trends["weight"]["recent"]["average"], 160)
        self.assertEqual(trends["resting_hr"]["recent"]["average"], 60)
        self.assertNotIn("steps", trends)

    def test_review_is_private_and_failed_generation_does_not_advance(self):
        report, summary = self.folder / "Saturday.html", self.folder / "Saturday.json"
        row = sample(source="Example’s\u00a0iPhone")
        payload = batch(samples=[row])
        with patch("saturday.__main__.snapshot", side_effect=ValueError("bad summary")):
            with self.assertRaises(ValueError):
                _generate(self.db, END, report, summary, payload)
        self.assertEqual(revision(self.db), "-")
        response = json.loads(_generate(self.db, END, report, summary, payload))
        self.assertEqual(response["revision"], revision(self.db))
        self.assertEqual(response["review"], json.loads(summary.read_text()))
        for key in ("id", "start", "source", "zone"):
            self.assertNotIn(row[key], json.dumps(response, ensure_ascii=False))
        self.assertIn("HealthKit", summary.read_text())
        for path in (report, summary):
            self.assertFalse(path.stat().st_mode & 0o077)
