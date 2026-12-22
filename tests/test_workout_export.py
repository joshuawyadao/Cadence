"""Workout-only archive handoff with synthetic MacroFactor files."""

from datetime import datetime, timezone
from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from cadence.bridge_workspace import WorkspaceError, archives
from cadence.workout_export import InvalidLog, PublishError, publish
from tests.test_bridge_parser import HEADER, ROW, workbook


class WorkoutExportTests(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name)
        self.workspace = self.home / "bridge" / "local-data"
        self.history = self.home / "cadence"
        for directory in ("inbox/macrofactor", "archive/macrofactor", "manifests"):
            (self.workspace / directory).mkdir(parents=True)
        self.source = self.home / "private" / "workout.csv"
        self.source.parent.mkdir()
        self.source.write_text(HEADER + ROW)

    def test_publish_and_reuse_verified_archive(self):
        first = publish(self.workspace, self.source, self.history)
        self.assertEqual(first["exportLatest"], "2024-03-30")
        self.assertEqual((first["exports"], first["sets"]), (1, 1))
        self.assertEqual(len(archives(self.workspace)), 1)
        self.assertEqual(len(list((self.workspace / "manifests").iterdir())), 1)
        second = publish(self.workspace, self.source, self.history)
        self.assertEqual(second["exports"], 1)
        self.assertEqual(len(list((self.workspace / "manifests").iterdir())), 1)
        self.assertEqual(list((self.workspace / "inbox/macrofactor").iterdir()), [])

    def publish_with_manifest_error(self, error):
        link = os.link

        def fail_manifest(src, dst):
            if dst.name.endswith("--ingest.json"):
                raise error
            link(src, dst)

        with patch("cadence.workout_export.os.link", side_effect=fail_manifest):
            publish(self.workspace, self.source, self.history)

    def interrupt_before_manifest(self):
        # Keep the UTC date fixed even if a test spans midnight.
        clock = self.enterContext(patch("cadence.workout_export.datetime", wraps=datetime))
        clock.now.return_value = datetime.now(timezone.utc)
        # Simulate termination outside the ordinary OSError cleanup path.
        with self.assertRaisesRegex(RuntimeError, "interrupted"):
            self.publish_with_manifest_error(RuntimeError("interrupted"))
        archive, = (self.workspace / "archive/macrofactor").iterdir()
        self.assertEqual(archive.read_bytes(), self.source.read_bytes())
        self.assertEqual(list((self.workspace / "manifests").iterdir()), [])
        return archive

    def test_retry_recovers_unmanifested_archive_once(self):
        archive = self.interrupt_before_manifest()
        original = archive.stat()
        for _ in range(2):
            result = publish(self.workspace, self.source, self.history)
            self.assertEqual((result["exports"], result["sets"]), (1, 1))
            self.assertEqual(list(archive.parent.iterdir()), [archive])
            self.assertTrue(os.path.samestat(original, archive.stat()))
            self.assertEqual(archives(self.workspace)[0].path, archive)
        manifest, = (self.workspace / "manifests").iterdir()
        entry, = json.loads(manifest.read_text())["entries"]
        self.assertIs(entry["deduplicated"], True)
        self.assertEqual(entry["sha256"], sha256(self.source.read_bytes()).hexdigest())
        if importlib.util.find_spec("macrofactor_bridge"):
            from macrofactor_bridge.local_workspace import verified_archives
            upstream, = verified_archives(self.workspace)
            self.assertEqual(upstream["sha256"], entry["sha256"])

    def test_retry_rejects_same_size_mismatch_and_symlink(self):
        archive = self.interrupt_before_manifest()
        changed = b"!" + self.source.read_bytes()[1:]
        archive.write_bytes(changed)
        with self.assertRaises(PublishError):
            publish(self.workspace, self.source, self.history)
        self.assertEqual(archive.read_bytes(), changed)
        archive.unlink()
        archive.symlink_to(self.source)
        with self.assertRaises(PublishError):
            publish(self.workspace, self.source, self.history)
        self.assertTrue(archive.is_symlink())
        self.assertEqual(list((self.workspace / "manifests").iterdir()), [])

    def test_retry_keeps_existing_archive_if_manifest_fails_again(self):
        archive = self.interrupt_before_manifest()
        error = OSError("manifest unavailable")
        with self.assertRaises(PublishError) as failure:
            self.publish_with_manifest_error(error)
        self.assertIs(failure.exception.__cause__, error)
        self.assertEqual(archive.read_bytes(), self.source.read_bytes())
        self.assertEqual(list((self.workspace / "manifests").iterdir()), [])

    def test_retry_after_review_failure_reuses_the_committed_archive(self):
        # Publication succeeded, but the local review could not be regenerated.
        with patch("cadence.workout_export.refresh_workouts", side_effect=OSError("interrupted")):
            with self.assertRaises(OSError):
                publish(self.workspace, self.source, self.history)

        archive, = archives(self.workspace)
        manifest, = (self.workspace / "manifests").iterdir()
        before = manifest.read_bytes()
        result = publish(self.workspace, self.source, self.history)
        self.assertEqual((result["exports"], result["sets"]), (1, 1))
        self.assertEqual(archives(self.workspace), (archive,))
        self.assertEqual(list((self.workspace / "manifests").iterdir()), [manifest])
        self.assertEqual(manifest.read_bytes(), before)
        self.assertEqual(len(list((self.workspace / "archive/macrofactor").iterdir())), 1)

    def test_only_completed_sets_determine_export_date(self):
        self.source.write_text(HEADER + ROW + "2024-04-01,Day A,Squat,Standard Set,100,0,1,45\n")
        result = publish(self.workspace, self.source, self.history)
        self.assertEqual((result["sets"], result["exportLatest"]), (1, "2024-03-30"))

    def test_mixed_workout_keeps_measured_rows_without_counting_them_as_reps(self):
        header = HEADER.strip() + ",Duration,Distance short (Yd),Distance long (Mi)"
        rows = [ROW.strip() + ",,,",
                "2024-03-31,B,Hold,Standard Set,,,,,30,,",
                "2024-03-31,B,Hold,Standard Set,,,,,0,,",
                "2024-04-01,C,Carry,Standard Set,50,,,,,20,",
                "2024-04-02,D,Walk,Standard Set,,,,,,,0.5"]
        self.source.write_text("\n".join([header, *rows]) + "\n")
        result = publish(self.workspace, self.source, self.history)
        self.assertEqual((result["sets"], result["days"], result["exportLatest"]), (1, 1, "2024-03-30"))
        archive, = archives(self.workspace)
        self.assertEqual((archive.count, archive.last.isoformat()), (5, "2024-04-02"))
        self.assertEqual(archive.path.read_bytes(), self.source.read_bytes())
        retry = publish(self.workspace, self.source, self.history)
        self.assertEqual((retry["exports"], retry["sets"]), (1, 1))

    def test_timed_xlsx_preserves_repeated_strength_sets(self):
        sheet = self.source.with_suffix(".xlsx")
        lift = ROW.strip().split(",") + [""]
        hold = ["2024-04-01", "B", "Hold", "Standard Set", "", "", "", "", "15"]
        workbook(sheet, HEADER.strip().split(",") + ["Duration"], lift, hold, lift)
        result = publish(self.workspace, sheet, self.history)
        self.assertEqual((result["sets"], result["exportLatest"]), (2, "2024-03-30"))
        self.assertEqual(archives(self.workspace)[0].count, 3)

    def test_blank_reps_require_valid_set_measurement_and_a_completed_lift(self):
        header = HEADER.strip() + ",Workout Duration,Duration,Distance short (Yd)\n"
        lift = ROW.strip() + ",600,,\n"
        hold = "2024-04-01,B,Hold,Standard Set,,,,,600,"
        for measures in (",", "-5,", ",NaN", "bad,", "30,-2", ",Infinity"):
            with self.subTest(measures=measures), self.assertRaises(InvalidLog):
                self.source.write_text(header + lift + hold + measures + "\n")
                publish(self.workspace, self.source, self.history)
        for rows in (hold, lift + hold.replace("Hold", ""), lift + hold.replace("Standard Set", ""),
                     lift + hold.replace("2024", "2099"), lift + hold.replace(",,,,,", ",,-1,,,")):
            with self.subTest(rows=rows), self.assertRaises(InvalidLog):
                self.source.write_text(header + rows + "30,\n")
                publish(self.workspace, self.source, self.history)
        self.assertFalse(list((self.workspace / "manifests").iterdir()))
        self.assertFalse(list((self.workspace / "archive/macrofactor").iterdir()))

    def test_rejects_bad_inputs_before_publication(self):
        for content in ("", HEADER, HEADER + ROW + "bad,row\n",
                        HEADER + ROW + "2024-03-31,",
                        HEADER + ROW + "2024-03-31,B,Squat,Standard Set,100,5",
                        HEADER + ROW + "2024-03-31,B,Squat,Standard Set,100,,1,45\n",
                        HEADER + "2099-03-30,Day A,Squat,Standard Set,100,5,1,45\n",
                        HEADER + "2024-03-30,Day A,Squat,Standard Set,100,0,1,45\n",
                        HEADER.replace("Weight (lbs)", "Weight (kg)") + ROW):
            self.source.write_text(content)
            with self.assertRaises(InvalidLog):
                publish(self.workspace, self.source, self.history)
            self.assertEqual(list((self.workspace / "archive/macrofactor").iterdir()), [])
        self.source.unlink()
        self.source.symlink_to(self.home / "elsewhere.csv")
        with self.assertRaises(InvalidLog):
            publish(self.workspace, self.source, self.history)

    def test_collision_does_not_overwrite_existing_file(self):
        digest = sha256(self.source.read_bytes()).hexdigest()
        name = f"{datetime.now(timezone.utc).date()}--2024-03-30_to_2024-03-30--MacroFactor-Exercise-Log--{digest[:12]}.csv"
        occupant = self.workspace / "archive/macrofactor" / name
        occupant.write_text("do not replace")
        with self.assertRaises(PublishError):
            publish(self.workspace, self.source, self.history)
        self.assertEqual(occupant.read_text(), "do not replace")

    def test_manifest_is_bridge_compatible(self):
        publish(self.workspace, self.source, self.history)
        manifest, = (self.workspace / "manifests").iterdir()
        item, = json.loads(manifest.read_text())["entries"]
        self.assertEqual(item["validation"], {"type": "macrofactor_export", "exercise_count": 1,
                                               "first_workout": "2024-03-30",
                                               "last_workout": "2024-03-30", "row_count": 1})
        self.assertIs(item["deduplicated"], False)
        self.assertEqual(item["sha256"], sha256(self.source.read_bytes()).hexdigest())
        self.assertEqual(archives(self.workspace)[0].digest, item["sha256"])
        if importlib.util.find_spec("macrofactor_bridge"):
            from macrofactor_bridge.local_workspace import verified_archives
            upstream, = verified_archives(self.workspace)
            self.assertEqual(upstream["sha256"], item["sha256"])

    def test_failed_manifest_publication_removes_new_copy(self):
        with self.assertRaises(PublishError):
            self.publish_with_manifest_error(OSError("simulated failure"))
        self.assertEqual(list((self.workspace / "archive/macrofactor").iterdir()), [])
        self.assertEqual(list((self.workspace / "manifests").iterdir()), [])

    def test_missing_source_and_unsafe_workspace(self):
        self.source.unlink()
        with self.assertRaises(InvalidLog):
            publish(self.workspace, self.source, self.history)
        self.source.write_text(HEADER + ROW)
        archive = self.workspace / "archive/macrofactor"
        archive.rmdir()
        archive.symlink_to(self.home / "elsewhere")
        with self.assertRaises(WorkspaceError):
            publish(self.workspace, self.source, self.history)

    def test_xlsx_and_invalid_number(self):
        sheet = self.source.with_suffix(".xlsx")
        workbook(sheet, HEADER.strip().split(","), ROW.strip().split(","))
        result = publish(self.workspace, sheet, self.history)
        self.assertEqual(result["exports"], 1)
        self.assertEqual(archives(self.workspace)[0].path.suffix, ".xlsx")
        invalid = self.source.with_name("invalid.csv")
        invalid.write_text(HEADER + ROW.replace(",100,", ",1e9999,"))
        with self.assertRaises(InvalidLog):
            publish(self.workspace, invalid, self.history)
        self.assertEqual(len(archives(self.workspace)), 1)

    def test_mixed_workbook_is_not_archived(self):
        sheet = self.source.with_suffix(".xlsx")
        workbook(sheet, HEADER.strip().split(","), ROW.strip().split(","))
        with ZipFile(sheet) as original:
            files = {name: original.read(name) for name in original.namelist()}
        files["xl/workbook.xml"] = files["xl/workbook.xml"].replace(
            b"</sheets>", b'<sheet name="Nutrition" sheetId="2" r:id="rId2"/></sheets>')
        rels = "xl/_rels/workbook.xml.rels"
        files[rels] = files[rels].replace(
            b"</Relationships>", b'<Relationship Id="rId2" Target="worksheets/sheet2.xml"/></Relationships>')
        files["xl/worksheets/sheet2.xml"] = b'<worksheet><sheetData/></worksheet>'
        with ZipFile(sheet, "w") as mixed:
            for name, content in files.items():
                mixed.writestr(name, content)
        with self.assertRaises(InvalidLog):
            publish(self.workspace, sheet, self.history)
        self.assertFalse(list((self.workspace / "archive/macrofactor").iterdir()))

    def test_rejects_history_overlap_before_writing(self):
        with self.assertRaises(WorkspaceError):
            publish(self.workspace, self.source, self.workspace / "cadence")
        self.assertEqual(list((self.workspace / "manifests").iterdir()), [])


if __name__ == "__main__":
    unittest.main()
