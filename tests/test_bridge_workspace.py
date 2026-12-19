"""Synthetic Bridge workspace manifests and archive integrity."""

from datetime import datetime, timezone
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from cadence.bridge_workspace import archives, EmptyWorkspace, InvalidArchive, WorkspaceError


HEADER = "Date,Workout,Exercise,Set Type,Weight (lbs),Reps,RIR,Exercise Base Weight (lb)\n"
ROW = "2024-03-30,Day A,Squat,Standard Set,100,5,1,45\n"


class BridgeWorkspaceTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "local-data"
        for relative in ("inbox/macrofactor", "archive/macrofactor", "manifests"):
            (self.root / relative).mkdir(parents=True)

    def add(self, content=HEADER + ROW, *, source=None, name="2024-03-30--MacroFactor-Exercise-Log--demo.csv"):
        path = self.root / "archive/macrofactor" / name
        path.write_text(content)
        digest = sha256(content.encode()).hexdigest()
        item = {
            "kind": "macrofactor", "archive": source or str(path), "sha256": digest,
            "source_modified_at": "2024-03-31T12:00:00+00:00",
            "validation": {"first_workout": "2024-03-30", "last_workout": "2024-03-30",
                           "row_count": 1},
        }
        manifest = self.root / "manifests/2024-03-31--ingest.json"
        manifest.write_text(json.dumps({"schema_version": 2, "entries": [item], "errors": []}))
        return path, item, manifest

    def test_bridge_generated_manifest_without_coach_workbook(self):
        if importlib.util.find_spec("macrofactor_bridge"):
            from macrofactor_bridge.local_workspace import archive_inbox
            source = self.root / "inbox/macrofactor/workouts.csv"
            source.write_text(HEADER + ROW)
            archive_inbox(self.root)
            self.assertEqual(source.read_text(), HEADER + ROW)
        else:
            source, _, _ = self.add()
        result, = archives(self.root)
        self.assertEqual(result.first.isoformat(), "2024-03-30")
        self.assertEqual(result.count, 1)
        self.assertEqual(result.digest, sha256(source.read_bytes()).hexdigest())

    def test_relocated_manifest_and_duplicate_digest(self):
        path, item, manifest = self.add(source="/old/location/archive/macrofactor/2024-03-30--MacroFactor-Exercise-Log--demo.csv")
        payload = json.loads(manifest.read_text())
        payload["entries"].append(dict(item, archive=str(path)))
        manifest.write_text(json.dumps(payload))
        result, = archives(self.root)
        self.assertEqual(result.path, path)

    def test_legacy_duplicate_uses_verified_timestamp_regardless_of_manifest_order(self):
        path, item, manifest = self.add()
        expected = archives(self.root)
        legacy = dict(item)
        del legacy["source_modified_at"]
        for name in ("01--ingest.json", "99--ingest.json"):
            with self.subTest(name=name):
                older = manifest.with_name(name)
                older.write_text(json.dumps({"schema_version": 1, "entries": [legacy]}))
                self.assertEqual(archives(self.root), expected)
                older.unlink()
        self.assertEqual(expected[0].path, path)

    def test_missing_timestamp_requires_legacy_format_and_matching_digest(self):
        _, item, manifest = self.add()
        legacy = dict(item)
        del legacy["source_modified_at"]
        other = manifest.with_name("old--ingest.json")
        for version, entry in [(2, legacy), (1, dict(legacy, source_modified_at=None)),
                               (1, dict(legacy, source_modified_at="invalid"))]:
            with self.subTest(version=version, value=entry.get("source_modified_at")):
                other.write_text(json.dumps({"schema_version": version, "entries": [entry]}))
                with self.assertRaises(InvalidArchive):
                    archives(self.root)
        old_path = self.root / "archive/macrofactor/older.csv"
        old_path.write_text(HEADER + ROW.replace("100", "90"))
        legacy.update(archive=str(old_path), sha256=sha256(old_path.read_bytes()).hexdigest())
        other.write_text(json.dumps({"schema_version": 1, "entries": [legacy]}))
        with self.assertRaises(InvalidArchive):
            archives(self.root)
        # Even a matching declared digest cannot excuse a damaged legacy file.
        legacy["sha256"] = item["sha256"]
        other.write_text(json.dumps({"schema_version": 1, "entries": [legacy]}))
        with self.assertRaises(InvalidArchive):
            archives(self.root)

    def test_missing_corrupt_or_unsafe_archives_fail_closed(self):
        path, item, manifest = self.add()
        path.write_text(HEADER + ROW + ROW)
        with self.assertRaises(InvalidArchive):
            archives(self.root)
        path.write_text(HEADER + ROW)
        path.unlink()
        path.symlink_to(self.root / "inbox/macrofactor/untrusted.csv")
        with self.assertRaises(InvalidArchive):
            archives(self.root)
        path.unlink()
        path.write_text(HEADER + ROW)
        item["archive"] = "../archive/macrofactor/2024-03-30--MacroFactor-Exercise-Log--demo.csv"
        manifest.write_text(json.dumps({"entries": [item]}))
        with self.assertRaises(InvalidArchive):
            archives(self.root)

    def test_partial_manifest_and_missing_workspace(self):
        with self.assertRaises(EmptyWorkspace):
            archives(self.root)
        manifest = self.root / "manifests/2024-03-31--ingest.json"
        manifest.write_text('{"entries": [')
        with self.assertRaises(InvalidArchive):
            archives(self.root)
        with self.assertRaises(WorkspaceError):
            archives(self.root / "elsewhere")

    def test_source_error_and_bad_metadata(self):
        _, item, manifest = self.add()
        item["source_modified_at"] = "2024-03-31T12:00:00"
        manifest.write_text(json.dumps({"entries": [item]}))
        with self.assertRaises(InvalidArchive):
            archives(self.root)
        item["source_modified_at"] = datetime.now(timezone.utc).isoformat()
        item["validation"]["row_count"] = False
        manifest.write_text(json.dumps({"entries": [item]}))
        with self.assertRaises(InvalidArchive):
            archives(self.root)
        item["validation"]["row_count"] = 1
        manifest.write_text(json.dumps({"entries": [item], "errors": [{"kind": "macrofactor", "error": "unrelated earlier file"}]}))
        self.assertEqual(len(archives(self.root)), 1)


if __name__ == "__main__":
    unittest.main()
