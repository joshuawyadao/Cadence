import importlib.util
import tempfile
import unittest
from datetime import date
from pathlib import Path

from saturday.store import connect, refresh
from saturday.strength import matched_lifts

START = date(2024, 1, 7)
END = date(2024, 3, 30)


class Workouts(unittest.TestCase):
    def setUp(self):
        self.db = connect(":memory:")
        self.addCleanup(self.db.close)

    def test_matching_and_daily_heaviest(self):
        rows = [
            ("2024-01-07", 10), ("2024-01-07", 12), ("2024-01-14", 16),
            ("2024-02-17", 15), ("2024-02-18", 18), ("2024-03-30", 20),
            ("2024-03-31", 99),
        ]
        for n, (day, weight) in enumerate(rows):
            self.db.execute("INSERT INTO sets VALUES(?,?, '', 'Lift','Standard Set',0,?,8,1)",
                            (n, day, weight))
        for n, (base, reps, rir, kind) in enumerate([
            (2, 8, 1, "Standard"), (0, 8, None, "Standard"), (0, 8, 0, "Standard"),
            (0, 7, 1, "Standard"), (0, 8, 1, "Warm Up")
        ], 20):
            self.db.execute("INSERT INTO sets VALUES(?,'2024-03-30','','Lift',?,?,99,?,?)",
                            (n, kind, base, reps, rir))
        for n, day in enumerate(("2024-01-07", "2024-03-30"), 30):
            self.db.execute("INSERT INTO sets VALUES(?,?,'','No external load','Standard Set',0,0,8,1)",
                            (n, day))
        row, = matched_lifts(self.db, START, END)
        self.assertEqual((row["prior"], row["recent"], row["prior_n"], row["recent_n"]),
                         (15, 19, 3, 2))

    @unittest.skipUnless(importlib.util.find_spec("macrofactor_bridge"), "Bridge optional")
    def test_bridge_repeats_corrections_and_rollback(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "workout.csv"
            header = "Date,Workout,Exercise,Exercise Base Weight (lb),Set Type,Weight (lb),Reps,RIR\n"
            content = header + "2024-01-09,A,Lift,0,Standard,30,10,1\n" * 2
            path.write_text(content)
            inputs = {"workouts": path}
            refresh(self.db, inputs)
            refresh(self.db, inputs)
            self.assertEqual(path.read_text(), content)
            self.assertEqual(self.db.execute("SELECT count(*) FROM sets").fetchone()[0], 2)
            path.write_text(content.replace("30", "35"))
            refresh(self.db, inputs)
            path.write_text(header + "bad row\n")
            with self.assertRaises(ValueError):
                refresh(self.db, inputs)
            self.assertEqual(self.db.execute("SELECT sum(load) FROM sets").fetchone()[0], 70)
