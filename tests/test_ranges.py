"""Synthetic range and comparison checks for the native dashboard."""

from datetime import date, timedelta
import unittest

from saturday.review import all_weeks, review
from saturday.store import connect


END = date(2024, 3, 30)


class RangeTests(unittest.TestCase):
    def setUp(self):
        self.db = connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.execute(
            "INSERT INTO files(family,sha256,imported,skipped) VALUES('apple','fixture','now','{}')"
        )

    def add_step(self, day, value, source="Watch"):
        stamp = day.isoformat()
        self.db.execute("""
            INSERT INTO samples
                (family,metric,source,start,end,day,value,unit,raw_unit,identity,zone)
            VALUES ('apple','steps',?,?,?,?,?,'count','count',?,'')
        """, (source, stamp, stamp, stamp, value, stamp))

    def add_set(self, index, day, load, rir=None):
        self.db.execute("""
            INSERT INTO sets(row_number,day,workout,exercise,kind,base,load,reps,rir)
            VALUES (?,?,'A','Fictional lift','Standard Set',0,?,8,?)
        """, (index, day.isoformat(), load, rir))

    def test_one_week_snapshot_has_no_comparison(self):
        self.add_step(END, 500)
        data = review(self.db, END, 1)
        self.assertEqual(data["start"], END - timedelta(days=6))
        self.assertEqual(len(data["training"]), 1)
        self.assertEqual(data["trends"]["steps"]["recent"], {"average": 500, "days": 1})
        self.assertEqual(data["trends"]["steps"]["prior"], {"average": None, "days": 0})
        self.assertFalse(data["trends"]["steps"]["compare"])
        self.assertEqual(data["lifts"], [])
        with self.assertRaises(ValueError):
            review(self.db, END, 0)

    def test_four_weeks_match_effort_and_require_two_observed_weeks(self):
        start = END - timedelta(days=27)
        for week in (0, 1, 2, 3):
            self.add_step(start + timedelta(weeks=week), 100 + week * 10)
        for index, (week, load, rir) in enumerate(((0, 100, 2), (1, 110, 2),
                                                   (2, 120, 2), (3, 130, 2),
                                                   (0, 500, None), (3, 500, None))):
            self.add_set(index, start + timedelta(weeks=week), load, rir)
        data = review(self.db, END, 4)
        steps = data["trends"]["steps"]
        self.assertTrue(steps["compare"])
        self.assertEqual(steps["prior"]["average"], 105)
        self.assertEqual(steps["recent"]["average"], 125)
        self.assertEqual((data["lifts"][0]["prior"], data["lifts"][0]["recent"],
                          data["lifts"][0]["rir"]), (105, 125, 2))

    def test_odd_middle_week_is_omitted_from_both_halves(self):
        start = END - timedelta(days=34)
        for index, (week, value) in enumerate(((0, 10), (1, 20), (2, 900),
                                                (3, 30), (4, 40))):
            day = start + timedelta(weeks=week)
            self.add_step(day, value)
            self.add_set(index, day, value)
        data = review(self.db, END, 5)
        steps = data["trends"]["steps"]
        self.assertEqual(len(steps["weeks"]), 5)
        self.assertEqual((steps["prior"]["average"], steps["recent"]["average"]), (15, 35))
        self.assertEqual(steps["gaps"], 30)
        self.assertEqual((data["lifts"][0]["prior"], data["lifts"][0]["recent"],
                          data["lifts"][0]["rir"]), (15, 35, None))

    def test_middle_week_only_source_stays_available_as_snapshot(self):
        start = END - timedelta(days=34)
        middle = start + timedelta(weeks=2)
        self.add_step(middle, 900)
        self.add_step(middle + timedelta(days=1), 1100)
        self.add_step(start, 500, source="Sparse")
        data = review(self.db, END, 5)
        selected = data["trends"]["steps"]
        self.assertEqual(selected["source"], "Watch")
        self.assertEqual((selected["prior"]["days"], selected["recent"]["days"]), (0, 0))
        self.assertEqual(selected["weeks"][2], {"average": 1000, "days": 2})
        self.assertFalse(selected["compare"])
        self.assertEqual(selected["dates"], [middle.isoformat(),
                                             (middle + timedelta(days=1)).isoformat()])

    def test_long_range_uses_unreported_effort_and_discloses_it(self):
        start = END - timedelta(weeks=26) + timedelta(days=1)
        self.add_set(1, start, 80)
        self.add_set(2, END, 90)
        data = review(self.db, END, 26)
        self.assertEqual((data["lifts"][0]["prior"], data["lifts"][0]["recent"],
                          data["lifts"][0]["rir"]), (80, 90, None))
        self.assertEqual(review(self.db, END, 26, match_effort=True)["lifts"], [])

    def test_all_history_starts_with_workouts_then_falls_back_to_samples(self):
        self.assertEqual(all_weeks(self.db, END), 1)
        self.add_step(END - timedelta(weeks=30), 100)
        self.assertEqual(all_weeks(self.db, END), 31)
        self.add_set(1, END - timedelta(weeks=10), 80)
        self.assertEqual(all_weeks(self.db, END), 11)
        earlier = END - timedelta(weeks=12)
        self.assertEqual(all_weeks(self.db, earlier), 19)


if __name__ == "__main__":
    unittest.main()
