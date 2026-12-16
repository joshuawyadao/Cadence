from datetime import date
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from cadence.__main__ import _prepare, build, default_folder


EXPORT = (
    '<HealthData><Record type="HKQuantityTypeIdentifierStepCount" '
    'sourceName="Fictional" unit="count" value="300" '
    'startDate="2024-02-03 08:00:00 +0000" '
    'endDate="2024-02-03 08:10:00 +0000"/></HealthData>'
)


class RebrandUpgradeTests(unittest.TestCase):
    def test_both_commands_open_the_same_history(self):
        with TemporaryDirectory() as temporary:
            home = Path(temporary)
            source = home / "export.xml"
            source.write_text(EXPORT)
            env = dict(os.environ, HOME=temporary)

            def run(module, *args):
                return subprocess.run([sys.executable, "-B", "-m", module, *args],
                                      env=env, capture_output=True, text=True, check=True).stdout

            expected = default_folder(home).resolve() / "Cadence.html"
            self.assertEqual(Path(run("cadence", "--apple", str(source)).strip()), expected)
            self.assertEqual(Path(run("saturday").strip()), expected)
            self.assertIn("See the rhythm in your routine.", run("cadence", "--help"))

    def test_fresh_and_existing_history_keep_separate_private_outputs(self):
        with TemporaryDirectory() as temporary:
            home = Path(temporary)
            base = home / "Library/Application Support"
            current = base / "Cadence"
            previous = base / "Saturday"
            self.assertEqual(default_folder(home), current)
            previous.mkdir(parents=True)
            old_report = previous / "Saturday.html"
            old_summary = previous / "Saturday.json"
            old_report.write_text("previous report")
            old_summary.write_text("previous summary")
            source = home / "export.xml"
            source.write_text(EXPORT)
            # A legacy database selects the existing private folder in place.
            legacy_report = build(previous, {"apple": source}, date(2024, 2, 3))
            self.assertEqual(default_folder(home), previous)
            self.assertEqual(legacy_report, (previous / "Cadence.html").resolve())
            self.assertTrue((previous / "Cadence.json").exists())
            self.assertEqual(old_report.read_text(), "previous report")
            self.assertEqual(old_summary.read_text(), "previous summary")
            # A separate Cadence history takes priority when one exists.
            build(current, {"apple": source}, date(2024, 2, 3))
            self.assertEqual(default_folder(home), current)

    def test_previous_outputs_are_guarded_as_input_and_symlinks(self):
        with TemporaryDirectory() as temporary:
            folder = Path(temporary) / "review"
            folder.mkdir()
            previous = folder / "Saturday.json"
            previous.write_text("previous summary")
            with self.assertRaises(ValueError):
                build(folder, {"apple": previous}, date(2024, 2, 3))
            previous.unlink()
            previous.symlink_to(folder.parent / "outside")
            with self.assertRaises(ValueError):
                _prepare(folder, {}, date(2024, 2, 3), receiving=True)


if __name__ == "__main__":
    unittest.main()
