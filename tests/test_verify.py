"""Exercise the public verification command against tiny, isolated suites."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest


class VerifyCommandTests(unittest.TestCase):
    def invoke(self, source, *args):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tools").mkdir()
            (root / "tools/__init__.py").touch()
            shutil.copyfile(Path(__file__).resolve().parents[1] / "tools/verify.py",
                            root / "tools/verify.py")
            (root / "tests").mkdir()
            (root / "tests/test_sample.py").write_text(source)
            return subprocess.run(
                [sys.executable, "-B", "-m", "tools.verify", *args], cwd=root,
                env=dict(os.environ, PYTHONPATH=""), capture_output=True, text=True, timeout=15,
            )

    def check_summary(self, source, outcome, ran, failures=0, errors=0, skipped=0):
        result = self.invoke(source, "--summary-json")
        self.assertEqual(result.returncode, 0 if outcome == "passed" else 1)
        self.assertEqual(result.stderr, "")
        self.assertEqual(len(result.stdout.splitlines()), 1)
        self.assertEqual(json.loads(result.stdout), {
            "version": 1, "outcome": outcome, "tests_run": ran,
            "failures": failures, "errors": errors, "skipped": skipped,
        })

    def test_summary_runs_once_and_excludes_discovery_test_and_child_output(self):
        self.check_summary("""
import atexit, os, subprocess, sys, unittest
print("fixture at discovery")
atexit.register(print, "fixture at shutdown")

class Sample(unittest.TestCase):
    def test_once(self):
        with open("once", "x"):
            pass
        os.write(2, b"fixture on stderr")
        subprocess.run([sys.executable, "-c", "print('child output')"], check=True)
""", "passed", 1)

    def test_empty_and_skipped_are_incomplete(self):
        self.check_summary("", "incomplete", 0)
        self.check_summary(SAMPLE + "    def test_skip(self): self.skipTest('fixture')",
                           "incomplete", 1, skipped=1)

    def test_failures_and_errors_take_precedence_over_skips(self):
        self.check_summary(SAMPLE + """
    def test_ok(self): pass
    def test_fail(self): self.fail("fixture")
    def test_error(self): raise RuntimeError("fixture")
    def test_skip(self): self.skipTest("fixture")
""", "failed", 4, failures=1, errors=1, skipped=1)

    def test_setup_error_before_any_test_is_a_failure(self):
        self.check_summary(SAMPLE + """
    @classmethod
    def setUpClass(cls): raise RuntimeError("fixture")
    def test_never(self): pass
""", "failed", 0, errors=1)

    def test_unexpected_success_cannot_report_a_pass(self):
        self.check_summary(SAMPLE + """
    @unittest.expectedFailure
    def test_surprise(self): pass
""", "failed", 1, failures=1)

    def test_expected_failure_is_incomplete_and_counted_as_skipped(self):
        self.check_summary(SAMPLE + """
    @unittest.expectedFailure
    def test_known_failure(self): self.fail("fixture")
""", "incomplete", 1, skipped=1)

    def test_discovery_import_error_is_failed_without_leaking_details(self):
        self.check_summary('raise RuntimeError("private fixture detail")',
                           "failed", 1, errors=1)

    def test_verbose_command_keeps_strict_exit_and_diagnostics(self):
        for case, code, message in [
            ("def test_ok(self): pass", 0, "test_ok"),
            ("def test_skip(self): self.skipTest('fixture')", 1, "CI requires every test"),
            ("@unittest.expectedFailure\n    def test_known(self): self.fail('fixture')",
             1, "CI requires every test"),
            ("def test_fail(self): self.fail('fixture')", 1, "FAILED"),
            ("def test_error(self): raise RuntimeError('fixture')", 1, "RuntimeError"),
            ("pass", 1, "No Cadence tests discovered."),
        ]:
            with self.subTest(case=case):
                result = self.invoke(SAMPLE + "    " + case)
                self.assertEqual(result.returncode, code)
                self.assertEqual(result.stdout, "")
                self.assertIn(message, result.stderr)


SAMPLE = "import unittest\nclass Sample(unittest.TestCase):\n"
