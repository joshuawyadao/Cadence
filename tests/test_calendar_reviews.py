"""Calendar boundaries and the shared daily evidence used by native and offline views."""

from datetime import date, timedelta
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from cadence.__main__ import build
from cadence.calendar_reviews import calendar_reviews
from cadence.dashboard import snapshot
from cadence.healthkit import apply_update
from cadence.review import review
from cadence.store import connect
from tests.test_healthkit import batch, sample
from tests.test_review import record


class CalendarReviewTests(unittest.TestCase):
    def setUp(self):
        self.db = connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.execute("INSERT INTO files VALUES('apple','synthetic','now','{}')")

    def step(self, day, value=100, source="Watch", conflict=False):
        stamp = str(day)
        self.db.execute("""
            INSERT INTO samples(family,metric,source,start,end,day,value,unit,raw_unit,identity,zone,conflict)
            VALUES('apple','steps',?,?,?,?,?,'count','count',?,'',?)
        """, (source, stamp, stamp, stamp, value, stamp, conflict))

    def lift(self, day, load=50, reps=5, rir=1):
        self.db.execute("""
            INSERT INTO sets VALUES(NULL,?,'Test','Squat','Standard Set',45,?,?,?)
        """, (day, load, reps, rir))

    def archive(self, cutoff=date(2024, 3, 30)):
        data = snapshot(self.db, review(self.db, cutoff))
        return {(entry["months"], entry["start"]): entry for entry in data["calendar_reviews"]}

    def test_calendar_boundaries_with_older_health_and_future_records(self):
        self.step("2023-12-31")
        self.step("2024-01-01")
        self.lift("2024-03-30")
        self.step("2024-03-31", 5000)
        self.lift("2024-04-01")
        archive = self.archive()
        self.assertEqual(list(archive), [
            (1, "2024-03-01"), (1, "2024-01-01"), (1, "2023-12-01"),
            (3, "2024-01-01"), (3, "2023-10-01"), (6, "2024-01-01"),
            (6, "2023-07-01"), (12, "2024-01-01"), (12, "2023-01-01"),
        ])
        for (_, start), entry in archive.items():
            previous = start.startswith("2023")
            january = entry["months"] == 1 and start == "2024-01-01"
            self.assertEqual(entry["partial"], not previous and not january)
            expected = "2023-12-31" if previous else "2024-01-31" if january else "2024-03-30"
            self.assertEqual(entry["end"], expected)
        self.assertEqual(archive[12, "2024-01-01"]["metrics"]["steps"]["overall"], {"average": 100, "days": 1})
        self.assertEqual(archive[12, "2024-01-01"]["training"], ["2024-03-30"])
        self.assertEqual(archive[1, "2024-03-01"]["metrics"], {})

    def test_completed_quarter_half_and_leap_year_compare_exact_days(self):
        for offset in range(366):
            self.step(date(2024, 1, 1) + timedelta(days=offset), offset)
        archive = self.archive(date(2025, 1, 4))
        for months, start, end, first, count in (
            (3, "2024-04-01", "2024-06-30", 91, 91),
            (6, "2024-07-01", "2024-12-31", 182, 184),
            (12, "2024-01-01", "2024-12-31", 0, 366),
        ):
            item = archive[months, start]
            self.assertEqual(item["end"], end)
            metric = item["metrics"]["steps"]
            half = count // 2
            self.assertTrue(metric["compare"])
            self.assertEqual(metric["prior"]["average"], first + (half - 1) / 2)
            self.assertEqual(metric["recent"]["average"], first + count - (half + 1) / 2)

    def test_leap_day_and_middle_day_affect_overall_but_not_both_halves(self):
        for day in range(1, 30):
            self.step(f"2024-02-{day:02}", 100 if day < 15 else 900 if day == 15 else 200)
        for day, load in [(1, 40), (1, 50), (14, 60), (15, 999), (29, 70)]:
            self.lift(f"2024-02-{day:02}", load)
        self.lift("2024-02-16", 999, rir=None)
        self.lift("2024-02-17", 999, reps=0)
        self.lift("2024-02-18", 999, reps=None)
        item = self.archive()[1, "2024-02-01"]
        self.assertEqual(item["end"], "2024-02-29")
        self.assertFalse(item["partial"])
        steps = item["metrics"]["steps"]
        self.assertTrue(steps["compare"])
        self.assertEqual(steps["prior"], {"average": 100, "days": 14})
        self.assertEqual(steps["recent"], {"average": 200, "days": 14})
        self.assertEqual(steps["overall"], {"average": 5100 / 29, "days": 29})
        self.assertEqual(item["training"], ["2024-02-01", "2024-02-14", "2024-02-15", "2024-02-16", "2024-02-29"])
        lift, = item["lifts"]
        self.assertEqual((lift["prior"], lift["recent"], lift["prior_n"], lift["recent_n"]), (55, 70, 2, 1))
        self.assertEqual((lift["rir"], lift["group"]), (1, "Quads"))

    def test_source_coverage_threshold_conflicts_and_unknown_days(self):
        for day in range(1, 22):
            self.step(f"2024-01-{day:02}", 999, source="Lopsided")
        for day in [*range(1, 9), *range(17, 24)]:
            self.step(f"2024-01-{day:02}", 200, source="Synthetic iPhone")
        self.step("2024-01-24", 123, source="Synthetic iPhone", conflict=True)
        self.step("2024-02-01", 100, conflict=True)
        archive = self.archive()
        self.assertNotIn((1, "2024-02-01"), archive)
        self.assertFalse(archive[1, "2024-01-01"]["metrics"]["steps"]["compare"])
        self.step("2024-01-31", 0, source="Synthetic iPhone")
        steps = self.archive()[1, "2024-01-01"]["metrics"]["steps"]
        self.assertTrue(steps["compare"])
        self.assertEqual(steps["source"], "Apple Health · iPhone")
        self.assertEqual(steps["recent"], {"average": 175, "days": 8})
        self.assertEqual(steps["withheld"], 1)
        self.assertNotIn("2024-01-24", steps["dates"])

    def test_partial_end_on_last_saturday_and_one_day_snapshot(self):
        for day in range(31):
            self.step(date(2024, 8, 1) + timedelta(days=day))
        self.lift("2024-08-01")
        self.lift("2024-08-31")
        for partial in (True, False):
            august = next(calendar_reviews(self.db, date(2024, 8, 31), partial_saturday=partial))
            self.assertEqual(august["partial"], partial)
            self.assertEqual(august["metrics"]["steps"]["compare"], not partial)
            self.assertEqual(bool(august["lifts"]), not partial)
        self.step("2025-02-01")
        item = self.archive(date(2025, 2, 1))[1, "2025-02-01"]
        self.assertTrue(item["partial"])
        self.assertEqual(item["metrics"]["steps"]["recent"], {"days": 0, "average": None})
        self.assertFalse(item["metrics"]["steps"]["compare"])

    def test_healthkit_correction_then_deletion_does_not_revive_xml(self):
        self.step("2024-03-30", 99, "A")
        row = sample(240)
        with self.db:
            revision = apply_update(self.db, batch(samples=[row]))
        steps = self.archive()[1, "2024-03-01"]["metrics"]["steps"]
        self.assertEqual(steps["overall"], {"days": 1, "average": 240})
        self.assertIn("HealthKit", steps["source"])
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            apply_update(self.db, batch(parent=revision, deleted=[dict(metric="steps", id=row["id"])]))
        self.assertEqual(self.archive(), {})

    def test_manual_reports_share_the_same_archive(self):
        with TemporaryDirectory() as tmp:
            source = Path(tmp) / "export.xml"
            source.write_text(f"<HealthData>{record(date(2023, 7, 1), 450)}</HealthData>")
            report = build(Path(tmp) / "history", {"apple": source}, date(2024, 3, 30))
            data = json.loads(report.with_suffix(".json").read_bytes())
            html = report.read_text()
            self.assertEqual(len(data["calendar_reviews"]), 4)
            self.assertIn("Calendar reviews", html)
            for entry in data["calendar_reviews"]:
                self.assertIn(f'{entry["start"]} – {entry["end"]}', html)
