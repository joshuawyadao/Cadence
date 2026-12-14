from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile

from saturday.apple import read_apple


XML = b'''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE HealthData [<!ATTLIST HealthData locale CDATA #IMPLIED>]>
<HealthData locale="en_US">
<Record type="HKQuantityTypeIdentifierBodyMass" sourceName="Scale" unit="kg" value="80" startDate="2026-01-02 06:00:00 -0800" endDate="2026-01-02 06:00:00 -0800"><MetadataEntry key="HKMetadataKeySyncIdentifier" value="stable-1"/><MetadataEntry key="HKMetadataKeyTimeZone" value="America/Los_Angeles"/></Record>
<Record type="HKQuantityTypeIdentifierStepCount" sourceName="Watch" unit="count" value="600" startDate="2026-01-02 09:00:00 -0800" endDate="2026-01-02 09:10:00 -0800"/>
<Record type="HKQuantityTypeIdentifierDietaryEnergyConsumed" unit="kJ" value="418.4" startDate="2026-01-02 10:00:00 -0800" endDate="2026-01-02 10:00:00 -0800"/>
<Record type="HKCategoryTypeIdentifierSleepAnalysis" sourceName="Watch" value="HKCategoryValueSleepAnalysisAsleepCore" startDate="2026-01-01 23:00:00 -0800" endDate="2026-01-02 01:00:00 -0800"/>
<Record type="HKCategoryTypeIdentifierSleepAnalysis" value="HKCategoryValueSleepAnalysisInBed" startDate="2026-01-01 22:00:00 -0800" endDate="2026-01-02 02:00:00 -0800"/>
<Workout workoutActivityType="HKWorkoutActivityTypeSoccer" sourceName="Watch" duration="90" durationUnit="min" startDate="2026-01-02 13:00:00 -0800" endDate="2026-01-02 14:30:00 -0800"/>
<Workout workoutActivityType="HKWorkoutActivityTypeRunning" sourceName="Watch" duration="30" durationUnit="min" totalDistance="5" totalDistanceUnit="km" startDate="2026-01-03 13:00:00 -0800" endDate="2026-01-03 13:30:00 -0800"/>
<Record type="HKQuantityTypeIdentifierBodyMass" unit="stones" value="11" startDate="2026-01-02 07:00:00 -0800" endDate="2026-01-02 07:00:00 -0800"/>
<Record type="HKQuantityTypeIdentifierStepCount" unit="count" value="NaN" startDate="2026-01-02 09:00:00 -0800" endDate="2026-01-02 09:10:00 -0800"/>
<Record type="HKQuantityTypeIdentifierHeight" unit="cm" value="175" startDate="2026-01-02 07:00:00 -0800" endDate="2026-01-02 07:00:00 -0800"/>
</HealthData>'''


class AppleImportTests(unittest.TestCase):
    def test_percentage_points_and_nested_food_records(self):
        timestamp = 'startDate="2024-01-01 12:00:00 +0000" endDate="2024-01-01 12:01:00 +0000"'
        food = (f'<Record type="HKQuantityTypeIdentifierDietaryEnergyConsumed" '
                f'unit="Cal" value="240" {timestamp}/>')
        body = (f'<Record type="HKQuantityTypeIdentifierBodyFatPercentage" '
                f'unit="%" value="0.24" {timestamp}/>')
        with TemporaryDirectory() as temp:
            path = Path(temp) / "export.xml"
            path.write_text(f'<HealthData>{food}<Correlation>{food}</Correlation>{body}</HealthData>')
            samples = list(read_apple(path, Counter()))
        self.assertEqual([(r.metric, r.value, r.unit) for r in samples],
                         [("calories", 240, "kcal"), ("body_fat", 24, "%")])

    def test_xml_selects_and_converts_without_changing_source(self):
        with TemporaryDirectory() as temp:
            path = Path(temp) / "export.xml"
            path.write_bytes(XML)
            skipped = Counter()
            samples = list(read_apple(path, skipped))
            self.assertEqual(path.read_bytes(), XML)
        self.assertEqual([s.metric for s in samples], ["weight", "steps", "calories", "sleep", "soccer_duration", "run_duration", "run_distance"])
        self.assertAlmostEqual(samples[0].value, 176.369809748, places=5)
        self.assertEqual(samples[0].key, "stable-1")
        self.assertEqual(samples[0].zone, "America/Los_Angeles")
        self.assertEqual(samples[0].start, "2026-01-02 06:00:00 -0800")
        self.assertAlmostEqual(samples[2].value, 100)
        self.assertEqual(samples[3].value, 2)
        self.assertEqual(samples[4].value, 1.5)
        self.assertAlmostEqual(samples[6].value, 3.106855961185)
        self.assertEqual(skipped, Counter({"unsupported_unit": 1, "invalid_value": 1}))

    def test_zip_reads_nested_export_without_extracting(self):
        with TemporaryDirectory() as temp:
            path = Path(temp) / "health.zip"
            with ZipFile(path, "w") as archive:
                archive.writestr("apple_health_export/export.xml", XML)
                archive.writestr("apple_health_export/export_cda.xml", "unused")
            before = path.read_bytes()
            samples = list(read_apple(path, Counter()))
            self.assertEqual(before, path.read_bytes())
            self.assertEqual(list(Path(temp).iterdir()), [path])
            self.assertEqual(len(samples), 7)

    def test_invalid_dates_and_zip_structure(self):
        with TemporaryDirectory() as temp:
            path = Path(temp) / "export.xml"
            path.write_text('<HealthData><Record type="HKQuantityTypeIdentifierStepCount" unit="count" value="1" startDate="2026-01-02" endDate="2026-01-02"/></HealthData>')
            skipped = Counter()
            self.assertEqual(list(read_apple(path, skipped)), [])
            self.assertEqual(skipped, Counter({"invalid_timestamp": 1}))
            zip_path = Path(temp) / "health.zip"
            with ZipFile(zip_path, "w") as archive:
                archive.writestr("other.xml", "<HealthData/>")
            with self.assertRaisesRegex(ValueError, "one export.xml"):
                list(read_apple(zip_path, Counter()))


if __name__ == "__main__":
    unittest.main()
