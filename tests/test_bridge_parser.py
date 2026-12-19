"""Synthetic parity checks for the read-only Bridge parser bundled by Cadence."""

from decimal import Decimal
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from xml.sax.saxutils import escape
from zipfile import ZipFile

from cadence._bridge.importers import ImportError as CadenceImportError
from cadence._bridge.importers import load_exercise_log_with_diagnostics


HEADER = "Date,Workout,Exercise,Set Type,Weight (lbs),Reps,RIR,Exercise Base Weight (lb)\n"
ROW = "2024-03-30,Day A,Squat,Standard Set,100,5,1,45\n"


def workbook(path: Path, headers: list[str], values: list[str], *extra_rows: list[str]) -> None:
    main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    relationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    package = "http://schemas.openxmlformats.org/package/2006/relationships"
    def cells(row, data):
        return "".join(f'<c r="{chr(65 + i)}{row}" t="inlineStr"><is><t>{escape(v)}</t></is></c>'
                       for i, v in enumerate(data))
    rows = "".join(f'<row r="{i}">{cells(i, row)}</row>'
                   for i, row in enumerate((values, *extra_rows), start=2))
    sheet = (f'<worksheet xmlns="{main}"><sheetData>'
             f'<row r="1">{cells(1, headers)}</row>'
             f'{rows}'
             f'</sheetData></worksheet>')
    with ZipFile(path, "w") as archive:
        archive.writestr("xl/workbook.xml", f'<workbook xmlns="{main}" xmlns:r="{relationships}">'
                         '<sheets><sheet name="Log" sheetId="1" r:id="rId1"/></sheets></workbook>')
        archive.writestr("xl/_rels/workbook.xml.rels",
                         f'<Relationships xmlns="{package}"><Relationship Id="rId1" '
                         'Target="worksheets/sheet1.xml"/></Relationships>')
        archive.writestr("xl/worksheets/sheet1.xml", sheet)


class BridgeParserTests(unittest.TestCase):
    @unittest.skipUnless(importlib.util.find_spec("macrofactor_bridge"), "Bridge parity needs upstream")
    def test_repeated_csv_sets_preserve_rows_and_upstream_fields(self):
        from macrofactor_bridge.importers import load_exercise_log_with_diagnostics as upstream
        with TemporaryDirectory() as temp:
            path = Path(temp) / "log.csv"
            path.write_text(HEADER + ROW * 2)
            actual = load_exercise_log_with_diagnostics(path)
            expected = upstream(path)
            self.assertEqual(actual.skipped_rows, expected.skipped_rows)
            self.assertEqual(len(actual.records), 2)
            self.assertEqual([r.source_row for r in actual.records], [2, 3])
            for record, original in zip(actual.records, expected.records, strict=True):
                self.assertEqual((record.workout_date, record.workout, record.exercise, record.set_type,
                                  record.weight, record.reps, record.rir),
                                 (original.workout_date, original.workout, original.exercise,
                                  original.set_type, original.weight, original.reps, original.rir))
                self.assertEqual(record.base_weight, Decimal(45))

    @unittest.skipUnless(importlib.util.find_spec("macrofactor_bridge"), "Bridge parity needs upstream")
    def test_xlsx_base_weight_and_upstream_parity(self):
        from macrofactor_bridge.importers import load_exercise_log_with_diagnostics as upstream
        with TemporaryDirectory() as temp:
            path = Path(temp) / "log.xlsx"
            headers = HEADER.strip().split(",")
            workbook(path, headers, ROW.strip().split(","))
            actual = load_exercise_log_with_diagnostics(path)
            expected = upstream(path)
            self.assertEqual(len(actual.records), 1)
            self.assertEqual(actual.records[0].source_row, expected.records[0].source_row)
            self.assertEqual(actual.records[0].weight, expected.records[0].weight)
            self.assertEqual(actual.records[0].base_weight, Decimal(45))

    def test_missing_base_is_unknown_and_bad_headers_fail(self):
        with TemporaryDirectory() as temp:
            path = Path(temp) / "log.csv"
            path.write_text(HEADER.replace(",Exercise Base Weight (lb)", "") + ROW.replace(",45", ""))
            self.assertIsNone(load_exercise_log_with_diagnostics(path).records[0].base_weight)
            for header in (HEADER.replace("Exercise Base Weight (lb)",
                                          "Exercise Base Weight (lb),Exercise Base Weight (lbs)"),
                           HEADER.replace("Exercise Base Weight (lb)", "Exercise Base Weight (kg)")):
                path.write_text(header + ROW)
                with self.assertRaises(CadenceImportError):
                    load_exercise_log_with_diagnostics(path)


if __name__ == "__main__":
    unittest.main()
