"""Synthetic checks for the optional offline calendar archive."""

from datetime import date
import unittest

from cadence.render import render
from cadence.review import review
from cadence.store import connect


class CalendarHTMLTests(unittest.TestCase):
    def setUp(self):
        self.db = connect(":memory:")
        self.addCleanup(self.db.close)
        self.weekly = review(self.db, date(2024, 3, 30))

    @staticmethod
    def item(months, *, partial=False):
        return {
            "months": months, "start": "2024-03-01", "end": "2024-03-30",
            "partial": partial, "training": ["2024-03-02", "2024-03-09"],
            "lifts": [{"name": "<Fictional Lift>", "prior": 80, "recent": 85,
                       "base": 45, "rir": 2, "reps": 8, "prior_n": 2, "recent_n": 2}],
            "metrics": {"steps": {"title": "Steps <sample>", "source": "Watch <fictional>",
                                  "unit": "count", "overall": {"average": 5000, "days": 20},
                                  "prior": {"average": 4000, "days": 10},
                                  "recent": {"average": 6000, "days": 10},
                                  "dates": ["2024-03-01", "2024-03-02"],
                                  "withheld": 1, "compare": not partial}},
        }

    def test_archive_has_four_navigable_ranges_and_escaped_evidence(self):
        page = render(self.weekly, [self.item(n) for n in (1, 3, 6, 12)])
        for title in ("Months", "Quarters", "Half-years", "Years"):
            self.assertIn(f"{title} · 1</summary>", page)
        self.assertIn("Calendar reviews", page)
        self.assertIn("20/30 logged days", page)
        self.assertIn("First half 4,000 → last half 6,000", page)
        self.assertIn("10/15 and 10/15 logged days", page)
        self.assertIn("Logged training dates · 2", page)
        self.assertIn("&lt;Fictional Lift&gt;", page)
        self.assertIn("Watch &lt;fictional&gt;", page)
        self.assertIn("Steps &lt;sample&gt;", page)
        self.assertNotIn("<Fictional Lift>", page)
        self.assertNotIn("<sample>", page)

    def test_partial_snapshot_hides_comparison(self):
        page = render(self.weekly, [self.item(1, partial=True)])
        self.assertIn("In progress through selected Saturday", page)
        self.assertIn("Snapshot · Comparison unavailable", page)
        self.assertNotIn("First half 4,000", page)

    def test_old_callers_keep_weekly_report(self):
        page = render(self.weekly)
        self.assertIn("Weekly review", page)
        self.assertNotIn("Calendar reviews", page)


if __name__ == "__main__":
    unittest.main()
