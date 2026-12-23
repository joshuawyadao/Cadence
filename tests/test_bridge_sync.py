"""Exercise the Mac and CLI import paths with temporary, synthetic archives."""

from contextlib import closing
from datetime import date, timedelta
from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from cadence.__main__ import build
from cadence._bridge.importers import load_exercise_log_with_diagnostics
from cadence.app_sync import exchange
from cadence.bridge_sync import refresh_workouts
from cadence.bridge_workspace import InvalidArchive, EmptyWorkspace, WorkspaceError
from cadence.store import connect, remember_summary
from cadence.strength import read_sets
from tests.test_bridge_parser import HEADER, workbook
from tests.test_healthkit import batch, sample

END = date(2024, 3, 30)


def row(day, load, base=45):
    return f"{day},Day A,Squat,Standard Set,{load},5,1,{base}\n"


def files(root):
    return {p.relative_to(root): (p.stat().st_mtime_ns, p.read_bytes())
            for p in root.rglob("*") if p.is_file()}


class BridgeSyncTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.folder = self.home / "Library/Application Support/Cadence"
        self.workspace = self.home / "Workout Bridge/local-data"
        for name in ("manifests", "inbox/macrofactor", "archive/macrofactor", "current"):
            (self.workspace / name).mkdir(parents=True)
        self.summary = self.folder / "Cadence.json"
        self.number = 0

    def add(self, *rows, xlsx=False, count=None):
        self.number += 1
        path = self.workspace / "archive/macrofactor" / (f"log{self.number}" + (".xlsx" if xlsx else ".csv"))
        if xlsx:
            workbook(path, HEADER.strip().split(","), rows[0].strip().split(","))
        else:
            path.write_text(HEADER + "".join(rows))
        dates = [line.split(",")[0] for line in rows]
        entry = dict(kind="macrofactor", archive=str(path), sha256=sha256(path.read_bytes()).hexdigest(),
                     source_modified_at=f"2024-04-{self.number:02}T12:00:00+00:00",
                     validation=dict(first_workout=min(dates), last_workout=max(dates),
                                     row_count=count if count is not None else len(rows)))
        (self.workspace / f"manifests/{self.number}--ingest.json").write_text(json.dumps({"entries": [entry]}))
        return path

    def read(self):
        return refresh_workouts(self.workspace, self.folder, END)

    def stored(self):
        with closing(connect(self.folder / "history.sqlite")) as db:
            return [tuple(r) for r in db.execute("SELECT day,load,base FROM sets ORDER BY day,load,base")]

    def test_missing_inbox_and_weekly_shortcuts_never_supply_history(self):
        for name in ("inbox/macrofactor/temp.csv", "current/log.csv", "archive/macrofactor/no-manifest.csv"):
            (self.workspace / name).write_text(HEADER + row(END, 800))
        with self.assertRaises(EmptyWorkspace):
            self.read()
        with self.assertRaises(WorkspaceError):
            refresh_workouts(self.workspace.parent, self.folder, END)
        self.assertFalse(self.folder.exists())

    def test_repeat_narrow_supplement_and_exact_superset_keep_real_repeated_sets(self):
        earlier = END - timedelta(days=65)
        same = row(earlier, 100)
        self.add(same, same, row(END, 120))
        self.add(same, same, row(END, 120))
        self.add(row(END, 120), row(END, 120), row(END, 120, 0))
        originals = files(self.workspace)
        self.assertEqual(self.read(), dict(exports=2, sets=5, days=2, latest=str(END),
                                           conflicts=0, changed=True))
        self.assertEqual(files(self.workspace), originals)
        result = json.loads(self.summary.read_bytes())["periods"][1]
        self.assertEqual(sum(result["training"]), 2)
        self.assertEqual([(l["prior"], l["recent"], l["base"]) for l in result["lifts"]],
                         [(100, 120, 45)])
        previous = files(self.folder)
        with patch("cadence.bridge_sync.load_exercise_log_with_diagnostics", side_effect=AssertionError):
            self.assertFalse(self.read()["changed"])
        self.assertEqual(files(self.folder), previous)
        self.add(row(END - timedelta(days=1), 180), xlsx=True)
        self.assertEqual(self.read()["sets"], 6)
        self.assertEqual(len(self.stored()), 6)
        self.assertEqual(self.stored()[0], (str(earlier), 100, 45))

    def test_date_conflicts_use_one_ranked_source_and_can_correct_a_bridge_day(self):
        self.add(row(END, 80))
        self.read()
        self.add(row(END - timedelta(days=1), 70), row(END, 95))
        self.assertEqual(self.read()["conflicts"], 1)
        self.add(row(END, 130))
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual(self.stored(), [("2024-03-29", 70, 45), ("2024-03-30", 95, 45)])
        self.assertEqual(self.read()["conflicts"], 1)

    def test_narrow_or_conflicting_bridge_input_preserves_manual_dates(self):
        manual = self.home / "manual.csv"
        manual.write_text(HEADER + row(END, 100) + row(END - timedelta(days=70), 80))
        build(self.folder, {"workouts": manual}, END)
        self.add(row(END, 120), row(END - timedelta(days=1), 130))
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual([r[1] for r in self.stored()], [80, 130, 100])
        build(self.folder, {"workouts": manual}, END)
        self.assertEqual([r[1] for r in self.stored()], [80, 100])

    def test_matching_archive_does_not_claim_a_manual_date(self):
        manual = self.home / "manual.csv"
        manual.write_text(HEADER + row(END, 100))
        build(self.folder, {"workouts": manual}, END)
        self.add(row(END, 100))
        self.assertEqual(self.read()["conflicts"], 0)

        # A broader, higher-ranked archive can add a day but cannot rewrite the manual one.
        self.add(row(END - timedelta(days=1), 70), row(END, 95))
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual(self.stored(), [("2024-03-29", 70, 45), ("2024-03-30", 100, 45)])

    def replace_with_older_cli(self, load):
        # The pre-Bridge writer replaces the whole snapshot without knowing about
        # Bridge bookkeeping. Exercise that transaction against a newer database.
        manual = self.home / "manual.csv"
        manual.write_text(HEADER + row(END, load))
        with closing(connect(self.folder / "history.sqlite")) as db, db:
            db.execute("DELETE FROM review_cache")
            db.execute("DELETE FROM files WHERE family='workouts'")
            db.execute("INSERT INTO files VALUES('workouts',?,?,?)",
                       (sha256(manual.read_bytes()).hexdigest(), "2024-04-03T12:00:00+00:00", "{}"))
            db.execute("DELETE FROM sets")
            db.executemany("INSERT INTO sets VALUES(?,?,?,?,?,?,?,?,?)", read_sets(manual))

    def test_older_cli_correction_survives_return_to_bridge(self):
        self.add(row(END, 100))
        self.read()
        self.replace_with_older_cli(135)
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual(self.stored(), [(str(END), 135, 45)])
        self.assertFalse(self.read()["changed"])

    def test_older_cli_matching_day_stays_manual_while_new_dates_are_correctable(self):
        earlier = END - timedelta(days=1)
        self.add(row(earlier, 70), row(END, 100))
        self.read()
        self.replace_with_older_cli(100)
        self.assertEqual(self.read()["conflicts"], 0)
        self.add(row(earlier, 75), row(END, 95), row(END - timedelta(days=2), 65))
        self.assertEqual(self.read()["conflicts"], 2)
        self.assertEqual([r[1] for r in self.stored()], [65, 75, 100])

    def test_unchanged_legacy_bridge_snapshot_keeps_correction_rights(self):
        self.add(row(END, 100))
        self.read()
        with closing(connect(self.folder / "history.sqlite")) as db, db:
            db.execute("DROP TABLE bridge_snapshot")
        # Recreating the table can invalidate the review's modification time.
        self.assertEqual(self.read()["conflicts"], 0)
        self.assertFalse(self.read()["changed"])
        self.add(row(END - timedelta(days=1), 70), row(END, 95))
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual([r[1] for r in self.stored()], [70, 95])

    def test_unverified_legacy_dates_are_preserved_after_archives_change(self):
        self.add(row(END, 100))
        self.read()
        with closing(connect(self.folder / "history.sqlite")) as db, db:
            db.execute("DROP TABLE bridge_snapshot")
        self.add(row(END - timedelta(days=1), 70), row(END, 95))
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual([r[1] for r in self.stored()], [70, 100])

    def test_failures_roll_back_and_never_publish_partial_history(self):
        self.add(row(END, 100))
        self.read()
        previous = files(self.folder)
        path = self.add(row(END - timedelta(days=1), 90))
        with patch("cadence.__main__.snapshot", side_effect=ValueError("failed")):
            with self.assertRaises(ValueError):
                self.read()
        self.assertEqual(self.stored(), [(str(END), 100, 45)])
        self.assertEqual(self.summary.read_bytes(), previous[Path("Cadence.json")][1])
        self.add(row(END - timedelta(days=2), 85), row(END, 105))
        self.assertEqual(self.read()["conflicts"], 1)
        self.assertEqual([r[1] for r in self.stored()], [85, 90, 105])
        path.write_text("half copied")
        with self.assertRaises(InvalidArchive):
            self.read()
        self.assertEqual([r[1] for r in self.stored()], [85, 90, 105])

    def test_archive_change_during_read_cannot_reach_history(self):
        self.add(row(END, 100))
        self.read()
        path = self.add(row(END - timedelta(days=1), 90))
        previous = files(self.folder)

        def replace_after_parse(source):
            result = load_exercise_log_with_diagnostics(source)
            if source == path:
                path.write_text(HEADER + row(END, 150))
            return result

        with patch("cadence.bridge_sync.load_exercise_log_with_diagnostics", replace_after_parse):
            with self.assertRaises(InvalidArchive):
                self.read()
        self.assertEqual(files(self.folder), previous)

    @unittest.skipUnless(importlib.util.find_spec("macrofactor_bridge"), "Bridge parity needs upstream")
    def test_real_bridge_intake_and_ranked_history_agree(self):
        from macrofactor_bridge.local_workspace import archive_inbox
        from macrofactor_bridge.managed_history import ExportSource, consolidate
        from macrofactor_bridge.importers import load_exercise_log_with_diagnostics as upstream
        from cadence.bridge_workspace import archives
        inbox = self.workspace / "inbox/macrofactor"
        older = row(END - timedelta(days=20), 80)
        recent = row(END, 100)
        for index, rows in enumerate([older * 2 + recent, recent * 2, row(END, 150)]):
            (inbox / f"week-{index}.csv").write_text(HEADER + rows)
        archive_inbox(self.workspace)
        sources = tuple(ExportSource(item.path, item.digest, item.modified,
                                     upstream(item.path).records, 0) for item in archives(self.workspace))
        _, expected, conflicts = consolidate(sources)
        original = files(self.workspace)
        status = self.read()
        self.assertEqual(files(self.workspace), original)
        self.assertEqual(self.stored(), [(r.workout_date.isoformat(), float(r.weight), 45) for r in expected])
        self.assertEqual((len(expected), status["conflicts"]), (4, len(conflicts)))

    def test_bad_manifest_count_and_nonfinite_weights_never_commit(self):
        path = self.add(row(END, 80), count=100)
        with self.assertRaises(InvalidArchive):
            self.read()
        (self.workspace / "manifests/1--ingest.json").unlink()
        path.unlink()
        self.add(row(END, "NaN"))
        with self.assertRaises(InvalidArchive):
            self.read()
        self.assertFalse(self.summary.exists())

    def test_phone_gets_workouts_without_a_new_healthkit_revision(self):
        receipt = json.loads(exchange(batch(samples=[sample(120)]), self.folder, END))
        self.add(row(END, 100))
        self.read()
        synced = json.loads(exchange(batch(parent=receipt["revision"]), self.folder, END))
        self.assertEqual(synced["revision"], receipt["revision"])
        self.assertEqual(synced["review"], json.loads(self.summary.read_bytes()))
        period = synced["review"]["periods"][1]
        self.assertEqual(sum(period["training"]), 1)
        self.assertEqual(period["metrics"]["steps"]["recent"]["average"], 120)
        self.assertNotIn(str(self.workspace), json.dumps(synced))
        self.assertNotIn("Day A", json.dumps(synced))
        self.summary.unlink()
        self.assertTrue(self.read()["changed"])
        self.assertTrue(self.summary.exists())
        self.assertTrue(refresh_workouts(self.workspace, self.folder, END + timedelta(days=7))["changed"])

    def test_weekly_best_appears_after_saturday_then_expires_without_new_phone_data(self):
        receipt = json.loads(exchange(batch(samples=[sample(120)]), self.folder, END))
        poll = batch(parent=receipt["revision"])
        self.add(row(END - timedelta(days=7), 80), row(END, 95))

        # The same report cutoff becomes complete on Sunday, before a new export arrives.
        with patch("cadence.dashboard.date") as dashboard, patch("cadence.app_sync.date") as sync:
            dashboard.today.return_value = sync.today.return_value = END
            self.read()
            saturday = json.loads(exchange(poll, self.folder, END))["review"]
            self.assertTrue(all(period["partial"] for period in saturday["periods"]))
            self.assertEqual(saturday["weekly_bests"], [])

            dashboard.today.return_value = sync.today.return_value = END + timedelta(days=1)
            sunday = json.loads(exchange(poll, self.folder, END))
            self.assertEqual(sunday["revision"], receipt["revision"])
            self.assertFalse(any(period["partial"] for period in sunday["review"]["periods"]))
            best, = sunday["review"]["weekly_bests"]
            self.assertEqual((best["recent_day"], best["recent"]), (str(END), 95))
            self.assertEqual(sunday["review"], json.loads(self.summary.read_bytes()))

        following = json.loads(exchange(poll, self.folder, END + timedelta(days=7)))
        self.assertEqual(following["revision"], receipt["revision"])
        self.assertEqual(following["review"]["weekly_bests"], [])
        self.assertEqual(following["review"]["periods"][1]["training"][-3:], [1, 1, 0])

    def test_corrected_archive_retracts_best_without_losing_training_days(self):
        receipt = json.loads(exchange(batch(samples=[sample(120)]), self.folder, END))
        poll = batch(parent=receipt["revision"])
        earlier = END - timedelta(days=7)
        self.add(row(earlier, 80), row(END, 95))
        self.read()
        first = json.loads(exchange(poll, self.folder, END))["review"]
        self.assertEqual(len(first["weekly_bests"]), 1)

        # A wider archive corrects the prior high above the most recent set.
        self.add(row(earlier - timedelta(days=1), 75), row(earlier, 100), row(END, 95))
        self.assertEqual(self.read()["conflicts"], 1)
        corrected = json.loads(exchange(poll, self.folder, END))
        self.assertEqual(corrected["revision"], receipt["revision"])
        self.assertEqual(corrected["review"]["weekly_bests"], [])
        self.assertEqual(corrected["review"]["periods"][1]["training"][-2:], [2, 1])
        self.assertEqual(corrected["review"], json.loads(self.summary.read_bytes()))

    def test_bridge_cache_upgrade_preserves_source_dates_and_delivers_weekly_bests(self):
        receipt = json.loads(exchange(batch(samples=[sample(120)]), self.folder, END))
        earlier = END - timedelta(days=7)
        later = END + timedelta(days=1)
        self.add(row(earlier, 80), row(END, 95), row(later, 110))
        self.assertTrue(self.read()["changed"])
        current = json.loads(self.summary.read_bytes())
        # Source status includes Sunday, while the recap stops at Saturday.
        self.assertEqual(current["sources"]["workouts"]["latest"], str(later))
        best, = current["weekly_bests"]
        self.assertEqual((best["prior_day"], best["prior"], best["recent_day"], best["recent"]),
                         (str(earlier), 80, str(END), 95))

        # Recreate a verified Phase 3 cache without changing the archive or revision.
        legacy = current.copy()
        legacy.pop("weekly_bests")
        encoded = json.dumps(legacy).encode()
        with closing(connect(self.folder / "history.sqlite")) as db, db:
            remember_summary(db, encoded)
        self.summary.write_bytes(encoded)
        (self.folder / "Cadence.html").touch()
        self.assertTrue(self.read()["changed"])
        self.assertEqual(json.loads(self.summary.read_bytes()), current)
        self.assertFalse(self.read()["changed"])
        synced = json.loads(exchange(batch(parent=receipt["revision"]), self.folder, END))
        self.assertEqual(synced, {"revision": receipt["revision"], "review": current})

    def test_isolated_engine_and_manual_cli_use_same_review(self):
        root = Path(__file__).resolve().parents[1]
        resources = self.home / "resources"
        env = dict(os.environ, HOME=str(self.home), SRCROOT=str(root), TARGET_BUILD_DIR=str(self.home),
                   UNLOCALIZED_RESOURCES_FOLDER_PATH=resources.name)
        subprocess.run(["sh", "tools/bundle_history.sh"], env=env, check=True)
        script = resources / "History/cadence/bridge_sync.py"
        def run(path):
            return subprocess.run([sys.executable, "-I", "-S", "-B", str(script)], input=str(path).encode(),
                                  env={"HOME": str(self.home)}, capture_output=True)
        self.assertEqual(run(self.home / "missing").returncode, 10)
        self.assertEqual(run(self.workspace).returncode, 11)
        export = self.add(row(END, 120))
        response = run(self.workspace)
        self.assertEqual(response.returncode, 0, response.stderr)
        self.assertEqual(json.loads(response.stdout)["sets"], 1)
        self.assertNotIn(str(self.workspace).encode(), response.stdout)
        self.assertEqual(response.stderr, b"")
        original = self.summary.read_bytes()
        command = [sys.executable, "-B", "-m", "cadence", "--bridge", str(self.workspace)]
        cli = subprocess.run(command, env=env, capture_output=True)
        self.assertEqual(cli.returncode, 0, cli.stderr)
        self.assertEqual(self.summary.read_bytes(), original)
        mixed = subprocess.run(command + ["--workouts", str(export)], env=env, capture_output=True)
        self.assertNotEqual(mixed.returncode, 0)
        export.write_text("not verified")
        failed = run(self.workspace)
        self.assertEqual((failed.returncode, failed.stderr, failed.stdout), (12, b"", b""))
        self.assertEqual(self.summary.read_bytes(), original)
