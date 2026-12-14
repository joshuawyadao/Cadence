"""Read the health and nutrition portions of a MacroFactor spreadsheet.

The reader only opens the Quick Export and Food Log sheets. It leaves workout
sheets and the source file untouched. Food Log entries are summed by date so a
day's intake is represented once, even when it contains many foods.
"""

from __future__ import annotations

from collections import Counter, defaultdict
from datetime import date, datetime
from math import isfinite
from pathlib import Path
import re
from typing import Iterator

from .model import Sample


_QUICK_COLUMNS = {
    "weight": ("scaleweight", "bodyweight", "weighin", "weight"),
    "steps": ("steps", "stepcount"),
    "expenditure": ("expenditure", "energyexpenditure", "estimatedexpenditure", "tdee"),
}
_FOOD_COLUMNS = {
    "calories": ("calories", "calorie", "energy", "kcal"),
    "protein": ("protein",),
    "carbs": ("carbs", "carbohydrates", "carbohydrate"),
    "fat": ("fat", "totalfat"),
    "fiber": ("fiber", "fibre", "dietaryfiber", "dietaryfibre"),
}
_CANONICAL = {
    "weight": "lb",
    "steps": "count",
    "expenditure": "kcal",
    "calories": "kcal",
    "protein": "g",
    "carbs": "g",
    "fat": "g",
    "fiber": "g",
}


def _normal(value: object) -> str:
    return re.sub(r"[^a-z0-9]", "", str(value or "").lower())


def _date(value: object) -> str | None:
    if isinstance(value, datetime):
        return value.date().isoformat()
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, str):
        raw = value.strip()
        if not raw:
            return None
        try:
            return date.fromisoformat(raw[:10]).isoformat()
        except ValueError:
            pass
        for fmt in ("%m/%d/%Y", "%m/%d/%y", "%Y/%m/%d", "%b %d, %Y"):
            try:
                return datetime.strptime(raw, fmt).date().isoformat()
            except ValueError:
                pass
    return None


def _metric(header: object, aliases: dict[str, tuple[str, ...]]) -> str | None:
    name = _normal(header)
    if any(word in name for word in ("target", "goal", "remaining", "trend", "average")):
        return None
    for metric, names in aliases.items():
        if name in names or any(name.startswith(alias) and name[len(alias):] in
                                {"lb", "lbs", "kg", "g", "mg", "kcal", "cal", "kj", "count"}
                                for alias in names):
            return metric
    return None


def _unit(metric: str, header: object) -> str | None:
    name = str(header).lower()
    normalized = _normal(header)
    if metric == "steps":
        return "count"
    if metric == "weight":
        if "kg" in normalized or "kilogram" in normalized:
            return "kg"
        if any(unit in normalized for unit in ("lb", "pound")):
            return "lb"
        return None
    if metric in ("calories", "expenditure"):
        if "kj" in normalized or "kilojoule" in normalized:
            return "kJ"
        if "kcal" in normalized or "calorie" in normalized:
            return "kcal"
        if re.search(r"\benergy\b", name):
            return None
        return None
    if "mg" in normalized or "milligram" in normalized:
        return "mg"
    if "g" in normalized or "gram" in normalized:
        return "g"
    # MacroFactor's bare macro names are reported in grams.
    if normalized in {"protein", "carbs", "carbohydrates", "carbohydrate", "fat", "totalfat", "fiber", "fibre", "dietaryfiber", "dietaryfibre"}:
        return "g"
    return None


def _convert(metric: str, raw: object, unit: str | None) -> float | None:
    if isinstance(raw, bool) or raw is None or unit is None:
        return None
    try:
        value = float(raw)
    except (TypeError, ValueError):
        return None
    if not isfinite(value) or value < 0:
        return None
    if unit == "kg":
        return value * 2.2046226218
    if unit == "kJ":
        return value / 4.184
    if unit == "mg":
        return value / 1000
    return value


def _header(rows: Iterator[tuple], aliases: dict[str, tuple[str, ...]]) -> tuple[list[object], Iterator[tuple]] | None:
    for _ in range(25):
        row = next(rows, None)
        if row is None:
            break
        names = [_normal(value) for value in row]
        if any(name in {"date", "day", "loggeddate"} for name in names) and any(
            _metric(value, aliases) for value in row
        ):
            return list(row), rows
    return None


def _sheet_samples(sheet, aliases: dict[str, tuple[str, ...]], skipped: Counter, *, food: bool) -> Iterator[Sample]:
    rows = iter(sheet.iter_rows(values_only=True))
    found = _header(rows, aliases)
    if found is None:
        skipped["missing_header"] += 1
        return
    headers, rows = found
    date_column = next(i for i, name in enumerate(headers) if _normal(name) in {"date", "day", "loggeddate"})
    columns = [(i, metric, _unit(metric, name)) for i, name in enumerate(headers)
               if (metric := _metric(name, aliases))]
    grouped: dict[tuple[str, str], float] = defaultdict(float)
    present: dict[tuple[str, str], str] = {}
    for row in rows:
        day = _date(row[date_column] if date_column < len(row) else None)
        if not day:
            if any(value is not None for value in row):
                skipped["invalid_date"] += 1
            continue
        for index, metric, raw_unit in columns:
            raw = row[index] if index < len(row) else None
            if raw is None or raw == "":
                continue
            value = _convert(metric, raw, raw_unit)
            if value is None:
                skipped["invalid_value_or_unit"] += 1
                continue
            key = (day, metric)
            if food:
                grouped[key] += value
            else:
                if key in grouped:
                    skipped["duplicate_quick_day"] += 1
                grouped[key] = value
            present[key] = raw_unit or ""
    source = "MacroFactor Food Log" if food else "MacroFactor Quick Export"
    for (day, metric), value in sorted(grouped.items()):
        yield Sample(metric, source, day, day, value, _CANONICAL[metric], present[(day, metric)],
                     f"{day}:{metric}")


def read_nutrition(path: Path, skipped: Counter) -> Iterator[Sample]:
    """Yield selected daily measures from a MacroFactor XLSX.

    Missing cells create no samples. Only Food Log provides intake, avoiding
    duplicate nutrition when the Quick Export also includes calorie columns.
    """
    try:
        from openpyxl import load_workbook
    except ImportError as exc:
        raise RuntimeError("MacroFactor XLSX support requires openpyxl") from exc
    workbook = load_workbook(path, read_only=True, data_only=True)
    try:
        sheets = {_normal(name): name for name in workbook.sheetnames}
        for key, aliases, is_food in (
            ("quickexport", _QUICK_COLUMNS, False),
            ("foodlog", _FOOD_COLUMNS, True),
        ):
            if key not in sheets:
                skipped[f"missing_{key}_sheet"] += 1
                continue
            yield from _sheet_samples(workbook[sheets[key]], aliases, skipped, food=is_food)
    finally:
        workbook.close()
