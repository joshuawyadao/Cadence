from __future__ import annotations

import csv
from collections.abc import Iterator
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from decimal import Decimal, InvalidOperation
from pathlib import Path
from .models import SetRecord
from .ooxml import WorkbookError, XlsxPackage, split_cell_reference

REQUIRED_HEADERS = {"Date", "Workout", "Exercise", "Set Type", "Weight (lbs)", "Reps"}
HEADER_ALIASES = {"Weight (lb)": "Weight (lbs)", "Exercise Base Weight (lbs)": "Exercise Base Weight (lb)"}
BASE_HEADER = "Exercise Base Weight (lb)"


@dataclass(frozen=True)
class ExerciseLogImport:
    records: tuple[SetRecord, ...]
    skipped_rows: tuple[dict[str, object], ...]


class ImportError(ValueError):
    """Raised when a MacroFactor export is missing required data."""


def _xlsx_rows(path: Path) -> Iterator[tuple[str, dict[int, dict[int, object]]]]:
    try:
        package = XlsxPackage(path)
    except WorkbookError as exc:
        raise ImportError(str(exc)) from exc
    for sheet in package.sheets:
        by_row: dict[int, dict[int, object]] = {}
        for reference, cell in package.sheet_snapshot(sheet).cells.items():
            row, column = split_cell_reference(reference)
            by_row.setdefault(row, {})[column] = cell.value
        yield sheet.name, by_row


def _canonical_header(value: object) -> str:
    header = str(value).strip()
    return HEADER_ALIASES.get(header, header)


def _canonicalize_mapping(row: dict[str, object]) -> dict[str, object]:
    return {_canonical_header(header): value for header, value in row.items()}


def _validate_log_headers(headers: list[object], source_label: str) -> None:
    canonical = [_canonical_header(header) for header in headers]
    duplicates = sorted(
        header for header in set(canonical) if canonical.count(header) > 1
    )
    if duplicates:
        raise ImportError(
            f"{source_label} contains duplicate logical columns: {', '.join(duplicates)}"
        )
    missing = REQUIRED_HEADERS - set(canonical)
    if missing:
        raise ImportError(
            f"{source_label} is missing required columns: {', '.join(sorted(missing))}"
        )
    if any("base weight" in str(h).casefold() and h != BASE_HEADER for h in canonical):
        raise ImportError(f"{source_label} has an unsupported exercise base weight unit")


def _parse_decimal(value: object) -> Decimal | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    try:
        return Decimal(text)
    except InvalidOperation as exc:
        raise ImportError(f"Invalid numeric value: {value!r}") from exc


def _parse_rir(value: object) -> Decimal | None:
    parsed = _parse_decimal(value)
    if parsed is None:
        return None
    if not parsed.is_finite() or not Decimal("0") <= parsed <= Decimal("10"):
        raise ImportError(f"RIR must be a finite value from 0 through 10: {value!r}")
    return parsed


def _parse_duration_seconds(value: object) -> Decimal | None:
    if value is None or not str(value).strip():
        return None
    text = str(value).strip()
    if ":" in text:
        pieces = text.split(":")
        if len(pieces) not in {2, 3}:
            raise ImportError(f"Unsupported workout duration: {value!r}")
        try:
            numbers = [Decimal(piece) for piece in pieces]
        except InvalidOperation as exc:
            raise ImportError(f"Unsupported workout duration: {value!r}") from exc
        if len(numbers) == 2:
            hours = Decimal("0")
            minutes, seconds = numbers
        else:
            hours, minutes, seconds = numbers
        parsed = hours * Decimal("3600") + minutes * Decimal("60") + seconds
    else:
        parsed = _parse_decimal(value)
        assert parsed is not None
    if not parsed.is_finite() or parsed < 0:
        raise ImportError(
            f"Workout duration must be a finite non-negative number of seconds: {value!r}"
        )
    return parsed


def _parse_date(value: object) -> date:
    if isinstance(value, (int, float)):
        return date(1899, 12, 30) + timedelta(days=float(value))
    text = str(value).strip()
    for pattern in ("%Y-%m-%d", "%m/%d/%Y", "%Y/%m/%d"):
        try:
            return datetime.strptime(text, pattern).date()
        except ValueError:
            pass
    raise ImportError(f"Unsupported workout date: {value!r}")


def _has_set_duration_or_distance(row: dict[str, object]) -> bool:
    # Workout Duration covers the whole session, even on incomplete sets.
    columns = ("Duration", "Distance short (Yd)", "Distance long (Mi)")
    try:
        values = [_parse_decimal(row.get(column)) for column in columns]
    except ImportError:
        return False
    measured = [value for value in values if value is not None]
    return bool(measured) and all(value.is_finite() and value >= 0 for value in measured)


def _record_from_mapping(row_number: int, row: dict[str, object]) -> SetRecord:
    base_weight = _parse_decimal(row.get(BASE_HEADER))
    if base_weight is not None and not base_weight.is_finite():
        raise ImportError("Exercise base weight must be finite")
    return SetRecord(
        source_row=row_number,
        workout_date=_parse_date(row.get("Date")),
        workout=str(row.get("Workout") or "").strip(),
        exercise=str(row.get("Exercise") or "").strip(),
        set_type=str(row.get("Set Type") or "").strip(),
        weight=_parse_decimal(row.get("Weight (lbs)")),
        reps=_parse_decimal(row.get("Reps")),
        rir=_parse_rir(row.get("RIR")),
        workout_duration_seconds=_parse_duration_seconds(
            row.get("Workout Duration")
        ),
        base_weight=base_weight,
        has_set_duration_or_distance=_has_set_duration_or_distance(row),
    )


def load_exercise_log_with_diagnostics(path: str | Path, *, require_base=False) -> ExerciseLogImport:
    source = Path(path)
    if source.suffix.lower() == ".csv":
        return _load_csv(source, require_base=require_base)
    if source.suffix.lower() == ".xlsx":
        return _load_xlsx(source)
    raise ImportError("MacroFactor export must be .csv or .xlsx")


def _load_csv(path: Path, *, require_base=False) -> ExerciseLogImport:
    try:
        with path.open("r", encoding="utf-8-sig", newline="") as handle:
            reader = csv.DictReader(handle)
            _validate_log_headers(list(reader.fieldnames or []), "CSV")
            if require_base and BASE_HEADER not in {_canonical_header(h) for h in reader.fieldnames}:
                raise ImportError("Expected an exercise base weight column in pounds.")
            return ExerciseLogImport(
                records=tuple(
                    _record_from_mapping(index, _canonicalize_mapping(row))
                    for index, row in enumerate(reader, start=2)
                ),
                skipped_rows=(),
            )
    except OSError as exc:
        raise ImportError(f"Could not read MacroFactor CSV {path}: {exc}") from exc


def _load_xlsx(path: Path) -> ExerciseLogImport:
    candidate_rows: list[tuple[str, int, dict[int, str], dict[int, dict[int, object]]]] = []
    for sheet_name, by_row in _xlsx_rows(path):
        for row_number, values in by_row.items():
            headers = {
                column: _canonical_header(value)
                for column, value in values.items()
                if isinstance(value, str) and str(value).strip()
            }
            if REQUIRED_HEADERS.issubset(set(headers.values())):
                _validate_log_headers(
                    list(headers.values()), f"XLSX table {sheet_name}!{row_number}"
                )
                candidate_rows.append(
                    (
                        sheet_name,
                        row_number,
                        headers,
                        by_row,
                    )
                )
    if not candidate_rows:
        raise ImportError("No worksheet contains the required MacroFactor exercise-log columns")
    if len(candidate_rows) > 1:
        locations = ", ".join(f"{sheet}!{row}" for sheet, row, _, _ in candidate_rows)
        raise ImportError(f"Multiple MacroFactor log tables were found: {locations}")
    _, header_row, header_by_column, context = candidate_rows[0]
    by_row = context
    column_by_header = {header: column for column, header in header_by_column.items()}
    records: list[SetRecord] = []
    skipped_rows: list[dict[str, object]] = []
    for row_number in sorted(row for row in by_row if row > header_row):
        values = by_row[row_number]
        row = {header: values.get(column) for header, column in column_by_header.items()}
        if not any(row.get(header) not in (None, "") for header in REQUIRED_HEADERS):
            continue
        if row.get("Date") in (None, ""):
            diagnostic: dict[str, object] = {
                "row": row_number,
                "reason": "missing date in non-empty XLSX workout row",
            }
            exercise = str(row.get("Exercise") or "").strip()
            if exercise:
                diagnostic["exercise"] = exercise
            skipped_rows.append(diagnostic)
            continue
        records.append(_record_from_mapping(row_number, row))
    return ExerciseLogImport(records=tuple(records), skipped_rows=tuple(skipped_rows))
