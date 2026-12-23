"""Invented strength history for Phase 4 weekly bests."""

from datetime import date
from unittest.mock import patch
import unittest

from cadence.dashboard import snapshot
from cadence.review import review
from cadence.store import connect
from cadence.strength import weekly_bests


END = date(2024, 6, 29)


class WeeklyBestsTests(unittest.TestCase):
    def setUp(self):
        self.db = connect(":memory:")
        self.addCleanup(self.db.close)
        self.row = 0

    def add(self, day, load, *, name="Cable Row", base=0, reps=8, rir=2, kind="Standard"):
        self.row += 1
        self.db.execute(
            "INSERT INTO sets VALUES(?,?, '', ?, ?, ?, ?, ?, ?)",
            (self.row, day, name, kind, base, load, reps, rir),
        )

    def test_last_complete_week_uses_all_prior_matching_days(self):
        self.add("2023-06-01", 80)
        self.add("2023-06-01", 90)
        self.add("2024-06-15", 100)
        self.add("2024-06-22", 105)
        self.add("2024-06-23", 105)
        self.add("2024-06-24", 110)
        self.add("2024-06-29", 110)
        self.add("2024-06-30", 999)
        self.add("2024-06-29", 500, rir=None)
        self.add("2024-06-29", 500, kind="Warm Up")
        self.add("2024-06-29", 500, base=1)
        self.add("2024-06-29", 500, reps=9)
        self.add("2024-06-29", 500, rir=1)
        self.add("2024-06-29", 500, rir=-1)
        self.add("2024-06-29", 0)
        self.add("2024-06-29", 500, name="First ever")
        result = weekly_bests(self.db, END)
        self.assertEqual(result, [{
            "name": "Cable Row", "base": 0, "reps": 8, "rir": 2,
            "prior": 105, "recent": 110, "prior_day": "2024-06-22",
            "recent_day": "2024-06-24", "prior_n": 3,
        }])
        self.assertEqual(snapshot(self.db, review(self.db, END))["weekly_bests"], result)

    def test_earlier_peak_outside_selected_period_prevents_a_false_best(self):
        self.add("2023-01-10", 125)
        self.add("2024-06-22", 100)
        self.add("2024-06-23", 120)
        self.assertEqual(snapshot(self.db, review(self.db, END))["weekly_bests"], [])

    def test_ties_small_changes_and_corrected_history(self):
        self.add("2024-06-01", 100)
        self.add("2024-06-23", 100)
        self.assertEqual(weekly_bests(self.db, END), [])
        self.add("2024-06-24", 100.001)
        self.assertEqual(weekly_bests(self.db, END), [])
        self.add("2024-06-25", 101)
        self.assertEqual(len(weekly_bests(self.db, END)), 1)
        self.db.execute("DELETE FROM sets WHERE day='2024-06-25'")
        self.assertEqual(weekly_bests(self.db, END), [])

    def test_partial_week_withholds_bests(self):
        self.add("2024-06-01", 50)
        self.add("2024-06-29", 55)
        with patch("cadence.dashboard.date") as mocked_date:
            mocked_date.today.return_value = END
            self.assertEqual(snapshot(self.db, review(self.db, END))["weekly_bests"], [])

    def test_null_base_matches_null_base_and_missing_effort_does_not(self):
        self.add("2024-06-01", 50, base=None, rir=0)
        self.add("2024-06-23", 55, base=None, rir=0)
        self.add("2024-06-23", 100, base=0, rir=0)
        self.add("2024-06-01", 40, name="Unknown effort", rir=None)
        self.add("2024-06-23", 45, name="Unknown effort", rir=None)
        self.assertEqual([row["name"] for row in weekly_bests(self.db, END)], ["Cable Row"])
        self.assertIsNone(weekly_bests(self.db, END)[0]["base"])


if __name__ == "__main__":
    unittest.main()
