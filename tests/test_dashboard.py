from datetime import date
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from saturday.__main__ import build
from saturday.dashboard import muscle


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
            file = output / "Saturday.json"
            raw = file.read_text()
            data = json.loads(raw)
            self.assertEqual(data["version"], 1)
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
