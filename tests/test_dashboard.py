from datetime import date
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from cadence.__main__ import build
from cadence.dashboard import muscle, snapshot
from cadence.healthkit import apply_update
from cadence.review import review
from cadence.store import connect
from tests.test_healthkit import batch, sample


class DashboardTests(unittest.TestCase):
    def test_specific_movements_and_unknown(self):
        for name, group in [
            ("Leg Curl", "Hamstrings"), ("Wrist Curl", "Forearms"),
            ("Cable Curl", "Biceps"), ("Seated Row", "Back"),
            ("Close-Grip Bench Press", "Triceps"), ("Bench Press", "Chest"),
            ("Romanian Deadlift", "Hamstrings"), ("Unclassified", "Other"),
        ]:
            self.assertEqual(muscle(name), group)

    def test_row_terms_match_whole_words(self):
        for name, group in [
            ("Seated Cable Row", "Back"), ("Bent-Over Rows", "Back"),
            ("Rowing Machine", "Back"), ("Pull-Up", "Back"),
            ("Upright Row", "Shoulders"), ("Upright Rows", "Shoulders"),
            ("Bench Press (Narrow Grip)", "Chest"),
            ("Narrow Grip Bench Press", "Chest"), ("Ball Throw", "Other"),
        ]:
            with self.subTest(exercise=name):
                self.assertEqual(muscle(name), group)

    def test_private_summary_contains_no_raw_records(self):
        with TemporaryDirectory() as temp:
            folder = Path(temp)
            output = folder / "out"
            source = folder / "export.xml"
            source.write_text("""<HealthData>
              <Record type="HKQuantityTypeIdentifierStepCount" unit="count" value="500"
                sourceName="Fictional iPhone" uuid="fictional-identifier"
                startDate="2024-02-03 08:35:01 +0000" endDate="2024-02-03 08:45:01 +0000"/>
            </HealthData>""")
            report = build(output, {"apple": source}, date(2024, 2, 3))
            file = output / "Cadence.json"
            raw = file.read_text()
            data = json.loads(raw)
            self.assertEqual(data["version"], 1)
            self.assertEqual(data["sources"]["apple"]["latest"], "2024-02-03")
            self.assertIsInstance(data["sources"]["apple"]["imported_at"], int)
            self.assertEqual(data["sources"]["nutrition"], {"latest": None, "imported_at": None})
            self.assertEqual(data["sources"]["workouts"], {"latest": None, "imported_at": None})
            self.assertTrue(report.exists())
            self.assertFalse(file.stat().st_mode & 0o077)
            for private in ("Fictional", "fictional-identifier", "08:35:01", str(source)):
                self.assertNotIn(private, raw)
            periods = data["periods"]
            self.assertEqual([p["id"] for p in periods], ["4", "12", "26", "all"])
            self.assertEqual([len(p["training"]) for p in periods], [4, 12, 26, 1])
            self.assertEqual([p["effort"] for p in periods], [True, True, False, False])
            self.assertEqual(periods[1]["metrics"]["steps"]["weeks"][-1]["average"], 500)
            self.assertFalse(periods[-1]["metrics"]["steps"]["compare"])
            with self.assertRaises(ValueError):
                build(output, {"apple": file}, date(2024, 2, 3))

    def test_sources_use_full_effective_history_and_completed_workouts(self):
        with TemporaryDirectory() as temp:
            db = connect(Path(temp) / "synthetic.sqlite")
            self.addCleanup(db.close)
            end = date(2024, 3, 30)
            self.assertEqual(snapshot(db, review(db, end))["sources"], {
                family: {"latest": None, "imported_at": None}
                for family in ("apple", "nutrition", "workouts")})
            with db:
                db.execute("INSERT INTO files VALUES('nutrition','a','2024-04-01T00:00:00+00:00','{}')")
                db.execute("INSERT INTO samples(family,metric,source,start,end,day,value,unit,raw_unit,identity,zone) "
                           "VALUES('nutrition','protein','Synthetic','2024-04-02','2024-04-02','2024-04-02',20,'g','g','a','')")
                db.execute("INSERT INTO sets VALUES(1,'2024-04-04','Synthetic','Lift','Standard',0,10,4,1)")
                db.execute("INSERT INTO sets VALUES(2,'2024-04-05','Synthetic','Hold','Standard',0,0,NULL,NULL)")
                db.execute("INSERT INTO files VALUES('workouts','b','invalid','{}')")
                db.execute("INSERT INTO files VALUES('apple','c','2024-03-31T00:00:00+00:00','{}')")
                db.execute("INSERT INTO samples(family,metric,source,start,end,day,value,unit,raw_unit,identity,zone) "
                           "VALUES('apple','steps','Synthetic','2024-03-29','2024-03-29','2024-03-29',20,'count','count','legacy','')")
            first = snapshot(db, review(db, end))["sources"]
            self.assertEqual(first["nutrition"], {"latest": "2024-04-02", "imported_at": 1711929600})
            self.assertEqual(first["workouts"], {"latest": "2024-04-04", "imported_at": None})
            self.assertEqual(first["apple"], {"latest": "2024-03-29", "imported_at": 1711843200})
            update = batch(samples=[sample(start="2024-04-06T08:00:00Z", end="2024-04-06T08:05:00Z")])
            with db:
                db.execute("BEGIN IMMEDIATE")
                apply_update(db, update)
            apple = snapshot(db, review(db, end))["sources"]["apple"]
            self.assertEqual(apple["latest"], "2024-04-06")
            self.assertIsInstance(apple["imported_at"], int)
            self.assertEqual(snapshot(db, review(db, end))["sources"]["apple"], apple)
            record_id = json.loads(update)["samples"][0]["id"]
            with db:
                db.execute("BEGIN IMMEDIATE")
                apply_update(db, batch(parent=json.loads(update)["id"],
                                       deleted=[{"metric": "steps", "id": record_id}]))
            self.assertEqual(snapshot(db, review(db, end))["sources"]["apple"]["latest"], "2024-03-29")
