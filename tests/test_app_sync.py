from datetime import date, timedelta
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from saturday.app_sync import exchange
from tests.test_healthkit import sample, batch


class AppSyncTests(unittest.TestCase):
    def test_isolated_bundled_entry_point(self):
        root = Path(__file__).resolve().parents[1]
        with TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            resources = tmp / "Saturday.app/Contents/Resources"
            environment = dict(os.environ, SRCROOT=str(root), TARGET_BUILD_DIR=str(tmp),
                               UNLOCALIZED_RESOURCES_FOLDER_PATH="Saturday.app/Contents/Resources")
            subprocess.run(["sh", str(root / "tools/bundle_history.sh")], env=environment, check=True)
            history = resources / "History"
            expected = {"__init__", "__main__", "app_sync", "dashboard", "healthkit",
                        "render", "review", "store", "strength"}
            self.assertEqual({p.stem for p in (history / "saturday").glob("*.py")}, expected)
            home = tmp / "home"
            home.mkdir()
            environment = {"HOME": str(home), "PATH": "/usr/bin:/bin"}
            script = history / "saturday/app_sync.py"
            python = sys.executable
            def run(payload):
                return subprocess.run([python, "-I", "-S", "-B", str(script)],
                                      input=payload, capture_output=True, env=environment)
            self.assertEqual(run(b"").stdout, b"-")
            created = run(batch(samples=[sample()]))
            self.assertEqual(created.returncode, 0)
            self.assertIn(b'"review"', created.stdout)
            self.assertEqual(run(b"").stdout, json.loads(created.stdout)["revision"].encode())

    def test_probe_update_and_unchanged_review(self):
        with TemporaryDirectory() as tmp:
            folder = Path(tmp) / "private"
            end = date(2024, 3, 30)
            self.assertEqual(exchange(b"", folder, end), b"-")
            with self.assertRaises(ValueError):
                exchange(batch(), folder, end)
            row = sample(value=120)
            receipt = json.loads(exchange(batch(samples=[row]), folder, end))
            revision = receipt["revision"]
            self.assertEqual(exchange(b"", folder, end).decode(), revision)
            self.assertEqual(receipt["review"]["periods"][1]["metrics"]["steps"]["recent"]["average"], 120)
            poll = batch(parent=revision)
            unchanged = json.loads(exchange(poll, folder, end))
            self.assertEqual(unchanged["revision"], revision)
            self.assertEqual(unchanged["review"], receipt["review"])
            self.assertEqual(exchange(b"", folder, end).decode(), revision)
            summary = folder / "Saturday.json"
            report = folder / "Saturday.html"
            original_mtime = summary.stat().st_mtime_ns
            self.assertEqual(json.loads(exchange(poll, folder, end))["revision"], revision)
            self.assertEqual(summary.stat().st_mtime_ns, original_mtime)
            report.unlink()
            self.assertEqual(json.loads(exchange(poll, folder, end))["revision"], revision)
            self.assertTrue(report.exists())
            self.assertEqual(json.loads(exchange(poll, folder, end + timedelta(days=7))
                                        )["review"]["periods"][0]["end"], "2024-04-06")
            with self.assertRaises(ValueError):
                exchange(batch(parent="-", samples=[sample()]), folder, end)

    def test_rejects_malformed_and_oversized(self):
        with TemporaryDirectory() as tmp:
            for body in (b"{", b'[]', b'{}', b'x' * (64 * 1024 * 1024 + 1),
                         b'{"version":1,"version":1,"id":"x","parent":"-","samples":[],"deleted":[]}',
                         batch(version=True), batch(id="bad"), batch(samples={}, deleted=[])):
                with self.subTest(size=len(body)), self.assertRaises(ValueError):
                    exchange(body, Path(tmp) / "private", date(2024, 3, 30))
