from __future__ import annotations

import posixpath
import re
import zipfile
from dataclasses import dataclass
from pathlib import Path
from xml.etree import ElementTree as ET
from .models import CellData, SheetRef

MAIN_NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
REL_NS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
PACKAGE_REL_NS = "http://schemas.openxmlformats.org/package/2006/relationships"


@dataclass(frozen=True)
class SheetSnapshot:
    cells: dict[str, CellData]
    merges: tuple[str, ...]
    xml: bytes


class WorkbookError(ValueError):
    """Raised when an XLSX workbook cannot be safely understood or updated."""


def qn(namespace: str, tag: str) -> str:
    return f"{{{namespace}}}{tag}"


def column_to_number(column: str) -> int:
    result = 0
    for char in column.upper():
        if not "A" <= char <= "Z":
            raise WorkbookError(f"Invalid column: {column!r}")
        result = result * 26 + ord(char) - ord("A") + 1
    return result


def split_cell_reference(reference: str) -> tuple[int, int]:
    match = re.fullmatch(r"\$?([A-Za-z]+)\$?(\d+)", reference)
    if not match:
        raise WorkbookError(f"Invalid cell reference: {reference!r}")
    return int(match.group(2)), column_to_number(match.group(1))


class XlsxPackage:
    def __init__(self, path: str | Path):
        self.path = Path(path)
        if self.path.suffix.lower() != ".xlsx":
            raise WorkbookError("Only .xlsx workbooks are supported")
        if not self.path.is_file():
            raise WorkbookError(f"Workbook does not exist: {self.path}")
        try:
            with zipfile.ZipFile(self.path) as archive:
                self._names = set(archive.namelist())
                self._shared_strings = self._read_shared_strings(archive)
                self._sheets = self._read_sheet_refs(archive)
        except (zipfile.BadZipFile, KeyError, ET.ParseError) as exc:
            raise WorkbookError(f"Invalid or unsupported XLSX workbook {self.path}: {exc}") from exc

    @property
    def sheets(self) -> tuple[SheetRef, ...]:
        return self._sheets

    @staticmethod
    def _read_shared_strings(archive: zipfile.ZipFile) -> tuple[str, ...]:
        if "xl/sharedStrings.xml" not in archive.namelist():
            return ()
        root = ET.fromstring(archive.read("xl/sharedStrings.xml"))
        values: list[str] = []
        for item in root.findall(qn(MAIN_NS, "si")):
            values.append("".join(node.text or "" for node in item.iter(qn(MAIN_NS, "t"))))
        return tuple(values)

    @staticmethod
    def _read_sheet_refs(archive: zipfile.ZipFile) -> tuple[SheetRef, ...]:
        workbook_root = ET.fromstring(archive.read("xl/workbook.xml"))
        rels_root = ET.fromstring(archive.read("xl/_rels/workbook.xml.rels"))
        relationships = {
            rel.attrib["Id"]: rel.attrib["Target"]
            for rel in rels_root.findall(qn(PACKAGE_REL_NS, "Relationship"))
        }
        sheets: list[SheetRef] = []
        sheets_node = workbook_root.find(qn(MAIN_NS, "sheets"))
        if sheets_node is None:
            raise WorkbookError("Workbook has no sheets collection")
        for sheet in sheets_node.findall(qn(MAIN_NS, "sheet")):
            rel_id = sheet.attrib.get(qn(REL_NS, "id"))
            if not rel_id or rel_id not in relationships:
                raise WorkbookError(f"Worksheet relationship is missing for {sheet.attrib.get('name')!r}")
            target = relationships[rel_id].lstrip("/")
            path = target if target.startswith("xl/") else posixpath.normpath(posixpath.join("xl", target))
            sheets.append(SheetRef(name=sheet.attrib["name"], path=path))
        return tuple(sheets)

    def sheet_by_name(self, name: str) -> SheetRef:
        matches = [sheet for sheet in self.sheets if sheet.name == name]
        if not matches:
            raise WorkbookError(f"Worksheet not found: {name!r}")
        return matches[0]

    def sheet_snapshot(self, sheet: SheetRef | str) -> SheetSnapshot:
        selected = self.sheet_by_name(sheet) if isinstance(sheet, str) else sheet
        with zipfile.ZipFile(self.path) as archive:
            xml = archive.read(selected.path)
        root = ET.fromstring(xml)
        cells: dict[str, CellData] = {}
        for element in root.iter(qn(MAIN_NS, "c")):
            reference = element.attrib.get("r")
            if not reference:
                continue
            cell_type = element.attrib.get("t")
            formula_node = element.find(qn(MAIN_NS, "f"))
            # An empty <f/> still denotes a formula (for example, a shared-formula follower).
            formula = (formula_node.text or "") if formula_node is not None else None
            value: str | float | int | None = None
            if cell_type == "inlineStr":
                inline = element.find(qn(MAIN_NS, "is"))
                if inline is not None:
                    value = "".join(node.text or "" for node in inline.iter(qn(MAIN_NS, "t")))
            else:
                value_node = element.find(qn(MAIN_NS, "v"))
                if value_node is not None and value_node.text is not None:
                    raw = value_node.text
                    if cell_type == "s":
                        try:
                            value = self._shared_strings[int(raw)]
                        except (ValueError, IndexError) as exc:
                            raise WorkbookError(f"Invalid shared string index in {reference}") from exc
                    elif cell_type in {"str", "e"}:
                        value = raw
                    elif cell_type == "b":
                        value = 1 if raw == "1" else 0
                    else:
                        try:
                            numeric = float(raw)
                            value = int(numeric) if numeric.is_integer() else numeric
                        except ValueError:
                            value = raw
            cells[reference] = CellData(
                reference=reference,
                value=value,
                formula=formula,
                style=element.attrib.get("s"),
                cell_type=cell_type,
            )
        merge_node = root.find(qn(MAIN_NS, "mergeCells"))
        merges = tuple(
            node.attrib["ref"]
            for node in merge_node.findall(qn(MAIN_NS, "mergeCell"))
        ) if merge_node is not None else ()
        return SheetSnapshot(cells=cells, merges=merges, xml=xml)
