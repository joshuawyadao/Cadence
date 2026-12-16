from datetime import date, timedelta
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from xml.etree.ElementTree import ParseError

from cadence.__main__ import build
from cadence.render import render
from cadence.review import review, saturday
from cadence.store import connect, refresh

END = date(2024, 3, 30)
START = END - timedelta(days=83)


def record(day, value, source="A", start="08:00", end="08:10", key=""):
    return (f'<Record type="HKQuantityTypeIdentifierStepCount" unit="count" value="{value}" '
            f'sourceName="{source}" startDate="{day} {start}:00 -0800" '
            f'endDate="{day} {end}:00 -0800" uuid="{key}"/>')


class ReviewTests(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.path = self.folder / "export.xml"
        self.db = connect(":memory:")
        self.addCleanup(self.db.close)

    def load(self, records):
        self.path.write_text(f"<HealthData>{records}</HealthData>")
        refresh(self.db, {"apple": self.path})
        return review(self.db, END)

    def test_duplicates_overlap_and_correction(self):
        one = record(END, 100)
        rows = one * 2 + record(END, 1000, "B", "08:00", "09:00")
        rows += record(END, 1200, "B", "08:30", "09:30")
        rows += record(START, 11, key="sync") + record(START, 22, key="sync")
        data = self.load(rows)
        self.assertEqual(self.load(rows), data)
        a, b = data["coverage"]
        self.assertEqual((a["duplicates"], a["conflicts"], a["withheld"]), (2, 1, 1))
        self.assertEqual(b["withheld"], 1)
        self.assertEqual(data["trends"]["steps"]["recent"]["average"], 100)
        corrected = self.load(record(END, 90))
        self.assertEqual(corrected["trends"]["steps"]["recent"]["average"], 90)
        self.path.write_text("<HealthData>")
        with self.assertRaises(ParseError):
            refresh(self.db, {"apple": self.path})
        self.assertEqual(review(self.db, END), corrected)

    def test_saturday_halves_missing_and_extra_days(self):
        self.assertEqual(saturday(END + timedelta(days=1)), END)
        self.assertEqual(saturday(END), END)
        days = [-1, 0, 14, 41, 42, 63, 83, 84]
        data = self.load("".join(record(START + timedelta(days=i), i+1) for i in days))
        steps = data["trends"]["steps"]
        self.assertTrue(steps["compare"])
        self.assertEqual(steps["gaps"], 78)
        self.assertEqual(steps["prior"]["average"], (1+15+42)/3)
        self.assertEqual(steps["recent"]["average"], (43+64+84)/3)
        self.assertIsNone(steps["weeks"][1]["average"])
        self.assertIn("Weekly evidence", render(data))

    def test_daily_workbook_and_device_are_alternatives(self):
        from openpyxl import Workbook

        book = Workbook()
        sheet = book.active
        sheet.title = "Steps"
        sheet.append(["Date", "Steps"])
        dates = [START + timedelta(weeks=i) for i in range(12)]
        for day in dates:
            sheet.append([day, 900])
        path = self.folder / "daily.xlsx"
        book.save(path)
        book.close()
        self.load("".join(record(day, 800) for day in dates))
        refresh(self.db, {"nutrition": path})
        data = review(self.db, END)
        self.assertEqual(len(data["coverage"]), 2)
        self.assertEqual(data["trends"]["steps"]["family"], "apple")
        self.assertEqual(data["trends"]["steps"]["recent"]["average"], 800)
        html = render(data)
        self.assertIn("900 (6d)", html)
        self.assertIn("800 (6d)", html)
        self.assertIn("No usable data this period", html)
        sparse = self.load(record(END, 700))
        self.assertEqual(sparse["trends"]["steps"]["family"], "nutrition")

    def test_sleep_union_and_html_escaping(self):
        def sleep(start, end):
            return (f'<Record type="HKCategoryTypeIdentifierSleepAnalysis" '
                    f'value="HKCategoryValueSleepAnalysisAsleep" sourceName="&lt;script&gt;" '
                    f'startDate="{END} {start}:00 +0000" endDate="{END} {end}:00 +0000"/>')
        data = self.load(sleep("01:00", "04:00") + sleep("03:00", "06:00"))
        self.assertEqual(data["trends"]["sleep"]["recent"]["average"], 5)
        html = render(data)
        self.assertNotIn("<script>", html)
        self.assertIn("&lt;script&gt;", html)
        self.assertIn("Snapshot", html)
        self.assertNotIn("Example", html)

    def test_cli_output_and_retained_history(self):
        self.load(record(END, 101))
        folder = self.folder / "out"
        report = build(folder, {"apple": self.path}, END)
        self.assertEqual(report.stat().st_mode & 0o077, 0)
        original = report.read_bytes()
        self.assertIn("<title>Cadence · Weekly review</title>", original.decode())
        self.assertIn("See the rhythm in your routine.", original.decode())
        self.assertIn("Sunday to Saturday", original.decode())
        self.assertNotIn("<script", original.decode())
        self.assertEqual(original, build(folder, {}, END).read_bytes())
        with self.assertRaises(ValueError):
            build(folder, {"apple": report}, END)
        with self.assertRaises(ValueError):
            build(Path.cwd(), {}, END)
        with self.assertRaises(ValueError):
            build(folder, {}, START)
