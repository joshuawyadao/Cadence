from contextlib import closing
from datetime import date, timedelta
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from cadence.app_sync import exchange
from cadence.store import connect, refresh, remember_summary
from tests.test_healthkit import sample, batch
from tests.test_review import record


class AppSyncTests(unittest.TestCase):
    def test_isolated_bundled_entry_point(self):
        root = Path(__file__).resolve().parents[1]
        with TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            resources = tmp / "Cadence.app/Contents/Resources"
            environment = dict(os.environ, SRCROOT=str(root), TARGET_BUILD_DIR=str(tmp),
                               UNLOCALIZED_RESOURCES_FOLDER_PATH="Cadence.app/Contents/Resources")
            subprocess.run(["sh", str(root / "tools/bundle_history.sh")], env=environment, check=True)
            history = resources / "History"
            expected = {"__init__", "__main__", "app_sync", "bridge_sync", "bridge_workspace", "calendar_reviews",
                        "dashboard", "healthkit",
                        "render", "review", "store", "strength", "workout_export"}
            self.assertEqual({p.stem for p in (history / "cadence").glob("*.py")}, expected)
            self.assertEqual({p.name for p in (history / "cadence/_bridge").iterdir()},
                             {"__init__.py", "models.py", "ooxml.py", "importers.py", "LICENSE"})
            home = tmp / "home"
            home.mkdir()
            environment = {"HOME": str(home), "PATH": "/usr/bin:/bin"}
            script = history / "cadence/app_sync.py"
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
            summary = folder / "Cadence.json"
            report = folder / "Cadence.html"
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

    def test_unchanged_sync_rejects_a_same_week_summary_from_another_history(self):
        with TemporaryDirectory() as tmp:
            folder = Path(tmp) / "paired"
            other = Path(tmp) / "other"
            end = date(2024, 3, 30)
            expected = json.loads(exchange(batch(samples=[sample(120)]), folder, end))
            exchange(batch(samples=[sample(900)]), other, end)
            summary = folder / "Cadence.json"
            summary.write_bytes((other / "Cadence.json").read_bytes())
            poll = batch(parent=expected["revision"])
            self.assertEqual(json.loads(exchange(poll, folder, end)), expected)
            self.assertEqual(json.loads(summary.read_bytes()), expected["review"])

    def test_unchanged_sync_refreshes_older_review_without_weekly_bests(self):
        with TemporaryDirectory() as tmp:
            folder = Path(tmp)
            end = date(2024, 3, 30)
            expected = json.loads(exchange(batch(samples=[sample()]), folder, end))
            self.assertEqual(expected["review"]["weekly_bests"], [])
            summary = folder / "Cadence.json"
            legacy = dict(expected["review"])
            legacy.pop("weekly_bests")
            summary.write_text(json.dumps(legacy))
            # Simulate a valid pre-upgrade cache, including its committed digest.
            with closing(connect(folder / "history.sqlite")) as db, db:
                remember_summary(db, summary.read_bytes())
            os.utime(summary, None)
            os.utime(folder / "Cadence.html", None)
            receipt = json.loads(exchange(batch(parent=expected["revision"]), folder, end))
            self.assertEqual(receipt, expected)
            self.assertEqual(json.loads(summary.read_bytes()), expected["review"])

    def test_unchanged_sync_upgrades_a_history_without_a_summary_digest(self):
        with TemporaryDirectory() as tmp:
            folder = Path(tmp)
            end = date(2024, 3, 30)
            expected = json.loads(exchange(batch(samples=[sample()]), folder, end))
            with closing(sqlite3.connect(folder / "history.sqlite")) as db:
                db.execute("DROP TABLE IF EXISTS review_cache")
            self.assertEqual(exchange(b"", folder, end).decode(), expected["revision"])
            summary = folder / "Cadence.json"
            summary.write_text(json.dumps(expected["review"] | {"extra": "unverified"}))
            (folder / "Cadence.html").touch()
            poll = batch(parent=expected["revision"])
            self.assertEqual(json.loads(exchange(poll, folder, end)), expected)
            modified = summary.stat().st_mtime_ns
            self.assertEqual(json.loads(exchange(poll, folder, end)), expected)
            self.assertEqual(summary.stat().st_mtime_ns, modified)

    def test_unchanged_sync_upgrades_verified_review_without_source_metadata_once(self):
        self.check_metadata_upgrade("sources")

    def test_unchanged_sync_upgrades_verified_review_without_calendar_once(self):
        self.check_metadata_upgrade("calendar_reviews")

    def check_metadata_upgrade(self, field):
        with TemporaryDirectory() as tmp:
            folder = Path(tmp)
            end = date(2024, 3, 30)
            expected = json.loads(exchange(batch(samples=[sample()]), folder, end))
            summary = folder / "Cadence.json"
            old = expected["review"].copy()
            old.pop(field)
            encoded = json.dumps(old).encode()
            summary.write_bytes(encoded)
            with closing(connect(folder / "history.sqlite")) as db, db:
                remember_summary(db, encoded)
            # Both outputs are current so only the missing metadata triggers a rebuild.
            summary.touch()
            (folder / "Cadence.html").touch()
            poll = batch(parent=expected["revision"])
            refreshed = json.loads(exchange(poll, folder, end))
            self.assertEqual(refreshed["review"], expected["review"])
            self.assertEqual(refreshed["revision"], expected["revision"])
            stamp = summary.stat().st_mtime_ns
            self.assertEqual(json.loads(exchange(poll, folder, end)), refreshed)
            self.assertEqual(summary.stat().st_mtime_ns, stamp)

    def test_import_invalidates_a_summary_even_when_file_times_look_current(self):
        with TemporaryDirectory() as tmp:
            folder = Path(tmp)
            end = date(2024, 3, 30)
            first = json.loads(exchange(batch(samples=[sample(120)]), folder, end))
            source = folder / "export.xml"
            source.write_text(f"<HealthData>{record(end - timedelta(days=1), 240)}</HealthData>")
            # Import committed, but report generation was interrupted.
            with closing(connect(folder / "history.sqlite")) as db:
                refresh(db, {"apple": source})
            (folder / "Cadence.html").touch()
            (folder / "Cadence.json").touch()
            reply = json.loads(exchange(batch(parent=first["revision"]), folder, end))
            self.assertEqual(reply["revision"], first["revision"])
            self.assertEqual(reply["review"]["periods"][1]["metrics"]["steps"]["recent"]["average"], 180)

    def test_rejects_malformed_and_oversized(self):
        with TemporaryDirectory() as tmp:
            for body in (b"{", b'[]', b'{}', b'x' * (64 * 1024 * 1024 + 1),
                         b'{"version":1,"version":1,"id":"x","parent":"-","samples":[],"deleted":[]}',
                         batch(version=True), batch(id="bad"), batch(samples={}, deleted=[])):
                with self.subTest(size=len(body)), self.assertRaises(ValueError):
                    exchange(body, Path(tmp) / "private", date(2024, 3, 30))
