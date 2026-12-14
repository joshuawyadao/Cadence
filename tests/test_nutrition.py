"""Synthetic MacroFactor sheets. No private export values belong in this test."""

from collections import Counter
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from openpyxl import Workbook

from saturday.nutrition import read_nutrition


class NutritionReaderTests(unittest.TestCase):
    def _workbook(self, sheets):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = Path(folder.name) / "synthetic.xlsx"
        workbook = Workbook()
        workbook.remove(workbook.active)
        for name, rows in sheets.items():
            sheet = workbook.create_sheet(name)
            for row in rows:
                sheet.append(row)
        workbook.save(path)
        return path

    def test_selective_metrics_and_food_rows_are_aggregated(self):
        path = self._workbook({
            "Quick Export": [
                ["Export generated for fictional person"],
                ["Date", "Scale Weight (lb)", "Steps", "Expenditure (kcal)",
                 "Calories (kcal)", "Protein (g)", "Weight Trend (lb)"],
                [date(2026, 4, 4), 180.0, 6000, 2400, 1800, 100, 179],
                [date(2026, 4, 5), None, 0, None, None, None, None],
            ],
            "Food Log": [
                ["Date", "Food", "Calories (kcal)", "Protein (g)", "Carbs (g)", "Fat (g)", "Fiber (g)", "Calories Target"],
                [date(2026, 4, 4), "fictional meal A", 500, 25, 50, 20, 5, 2000],
                [date(2026, 4, 4), "fictional meal B", 700, 35, 60, 30, 8, 2000],
                [date(2026, 4, 5), "fictional meal C", 0, 0, None, None, None, 2000],
            ],
            "Workout Log": [["Date", "Exercise", "Weight"], [date(2026, 4, 4), "Imaginary Lift", 100]],
        })
        skipped = Counter()
        samples = list(read_nutrition(path, skipped))
        by_key = {(s.start, s.metric): s for s in samples}
        self.assertEqual(by_key[("2026-04-04", "weight")].value, 180)
        self.assertEqual(by_key[("2026-04-04", "steps")].value, 6000)
        self.assertEqual(by_key[("2026-04-04", "expenditure")].value, 2400)
        self.assertEqual(by_key[("2026-04-04", "calories")].value, 1200)
        self.assertEqual(by_key[("2026-04-04", "protein")].value, 60)
        self.assertEqual(by_key[("2026-04-04", "carbs")].value, 110)
        self.assertEqual(by_key[("2026-04-04", "fat")].value, 50)
        self.assertEqual(by_key[("2026-04-04", "fiber")].value, 13)
        self.assertEqual(by_key[("2026-04-05", "steps")].value, 0)
        self.assertEqual(by_key[("2026-04-05", "calories")].value, 0)
        self.assertNotIn(("2026-04-05", "weight"), by_key)
        self.assertNotIn(("2026-04-05", "fiber"), by_key)
        self.assertEqual(len(samples), 11)
        self.assertTrue(all(sample.start == sample.end for sample in samples))
        self.assertTrue(all(sample.key == f"{sample.start}:{sample.metric}" for sample in samples))

    def test_units_and_invalid_rows(self):
        path = self._workbook({
            "Quick Export": [
                ["Date", "Weight (kg)", "Steps", "Expenditure (kJ)"],
                ["2026-04-04", 80, 1000, 8368],
                ["nonsense", 90, 2000, 8368],
                ["2026-04-05", -1, "unknown", None],
            ],
            "Food Log": [
                ["Date", "Energy (kJ)", "Protein (mg)"],
                ["04/04/2026", 4184, 30000],
            ],
        })
        skipped = Counter()
        samples = {(s.start, s.metric): s for s in read_nutrition(path, skipped)}
        self.assertAlmostEqual(samples[("2026-04-04", "weight")].value, 176.36981, places=4)
        self.assertEqual(samples[("2026-04-04", "expenditure")].value, 2000)
        self.assertEqual(samples[("2026-04-04", "calories")].value, 1000)
        self.assertEqual(samples[("2026-04-04", "protein")].value, 30)
        self.assertEqual(skipped["invalid_date"], 1)
        self.assertEqual(skipped["invalid_value_or_unit"], 2)

    def test_missing_and_unknown_sheets(self):
        path = self._workbook({"Workout Log": [["Date", "Calories"], [date(2026, 4, 4), 100]]})
        skipped = Counter()
        self.assertEqual(list(read_nutrition(path, skipped)), [])
        self.assertEqual(skipped["missing_quickexport_sheet"], 1)
        self.assertEqual(skipped["missing_foodlog_sheet"], 1)

    def test_all_time_daily_sheets_and_unlogged_zero_days(self):
        path = self._workbook({
            "Calories & Macros": [
                ["Date", "Calories (kcal)", "Fat (g)", "Carbs (g)", "Protein (g)"],
                [date(2025, 2, 1), 2010, 70, 210, 130],
                [date(2025, 2, 2), 0, 0, 0, 0],
                [date(2025, 2, 3), None, None, None, None],
                [date(2025, 2, 4), None, None, 45, None],
            ],
            "Scale Weight": [
                ["Date", "Weight (lb)", "Fat Percent"],
                [date(2025, 2, 1), 182, 24],
                [date(2025, 2, 2), 181, None],
            ],
            "Steps": [
                ["Date", "Steps"], [date(2025, 2, 1), 6100],
                [date(2025, 2, 2), 0],
            ],
            "Expenditure": [
                ["Date", "Expenditure"], [date(2025, 2, 1), 2650],
            ],
            "Micronutrients": [
                ["Date", "Fiber (g)", "Vitamin C (mg)"],
                [date(2025, 2, 1), 19, 90],
            ],
            "Body Metrics": [
                ["Date", "Waist (in)"], [date(2025, 2, 1), 34],
            ],
            "Food Log": [
                ["Date", "Calories (kcal)"], [date(2025, 2, 1), 999],
            ],
            "Quick Export": [
                ["Date", "Steps"], [date(2025, 2, 1), 999],
            ],
            "Workouts": [
                ["Date", "Exercise", "Weight (lb)"], [date(2025, 2, 1), "Fictional", 120],
            ],
        })
        skipped = Counter()
        rows = list(read_nutrition(path, skipped))
        values = {(s.start, s.metric): s.value for s in rows}
        self.assertEqual(values[("2025-02-01", "calories")], 2010)
        self.assertEqual(values[("2025-02-01", "steps")], 6100)
        self.assertEqual(values[("2025-02-01", "body_fat")], 24)
        self.assertEqual(values[("2025-02-01", "waist")], 34)
        self.assertEqual(values[("2025-02-01", "fiber")], 19)
        self.assertEqual(values[("2025-02-01", "expenditure")], 2650)
        self.assertEqual(values[("2025-02-02", "steps")], 0)
        self.assertNotIn(("2025-02-02", "calories"), values)
        self.assertNotIn(("2025-02-03", "calories"), values)
        self.assertEqual(values[("2025-02-04", "carbs")], 45)
        self.assertEqual(skipped["unlogged_macro_day"], 2)
        self.assertEqual({s.source for s in rows}, {
            "MacroFactor Calories & Macros", "MacroFactor Scale Weight",
            "MacroFactor Steps", "MacroFactor Expenditure",
            "MacroFactor Micronutrients", "MacroFactor Body Metrics",
        })

    def test_all_time_invalid_duplicate_and_missing_sheet(self):
        path = self._workbook({
            "Calories & Macros": [
                ["Date", "Calories (kcal)", "Protein (g)"],
                [date(2025, 2, 1), 2000, 120],
                [date(2025, 2, 1), 2100, 130],
                [date(2025, 2, 2), -5, "unknown"],
            ],
            "Scale Weight": [
                ["Date", "Weight (kg)", "Fat Percent"],
                [date(2025, 2, 1), 80, 150],
            ],
        })
        skipped = Counter()
        values = {(s.start, s.metric): s.value for s in read_nutrition(path, skipped)}
        self.assertEqual(values[("2025-02-01", "calories")], 2000)
        self.assertAlmostEqual(values[("2025-02-01", "weight")], 176.36981, places=4)
        self.assertNotIn(("2025-02-01", "body_fat"), values)
        self.assertEqual(skipped["duplicate_daily_day"], 2)
        self.assertEqual(skipped["invalid_value_or_unit"], 3)
        self.assertEqual(skipped["unlogged_macro_day"], 1)
        self.assertEqual(skipped["missing_steps_sheet"], 1)

    def test_auxiliary_daily_sheet_does_not_override_legacy_layout(self):
        path = self._workbook({
            "Quick Export": [
                ["Date", "Steps"], [date(2025, 2, 1), 4000],
            ],
            "Food Log": [
                ["Date", "Calories (kcal)"], [date(2025, 2, 1), 1800],
            ],
            "Steps": [
                ["Date", "Steps"], [date(2025, 2, 1), 9000],
            ],
        })
        skipped = Counter()
        rows = list(read_nutrition(path, skipped))
        self.assertEqual({s.metric: s.value for s in rows},
                         {"steps": 4000, "calories": 1800})
        self.assertEqual({s.source for s in rows},
                         {"MacroFactor Quick Export", "MacroFactor Food Log"})


if __name__ == "__main__":
    unittest.main()
