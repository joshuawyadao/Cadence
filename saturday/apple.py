"""Selective, streaming reader for an Apple Health XML export or its ZIP container."""

from __future__ import annotations

from collections import Counter
from contextlib import contextmanager
from datetime import datetime
import math
from pathlib import Path
from typing import Iterator
import xml.etree.ElementTree as ET
from zipfile import ZipFile

from .model import Sample


# Each mapping is (Saturday metric, canonical unit, accepted source units and factors).
_QUANTITIES = {
    "HKQuantityTypeIdentifierBodyMass": ("weight", "lb", {"lb": 1.0, "kg": 2.20462262185}),
    "HKQuantityTypeIdentifierBodyFatPercentage": ("body_fat", "%", {"%": 1.0}),
    "HKQuantityTypeIdentifierWaistCircumference": ("waist", "in", {"in": 1.0, "cm": 1 / 2.54}),
    "HKQuantityTypeIdentifierStepCount": ("steps", "count", {"count": 1.0}),
    "HKQuantityTypeIdentifierDietaryEnergyConsumed": ("calories", "kcal", {"kcal": 1.0, "Cal": 1.0, "kJ": 1 / 4.184}),
    "HKQuantityTypeIdentifierDietaryProtein": ("protein", "g", {"g": 1.0}),
    "HKQuantityTypeIdentifierDietaryCarbohydrates": ("carbs", "g", {"g": 1.0}),
    "HKQuantityTypeIdentifierDietaryFatTotal": ("fat", "g", {"g": 1.0}),
    "HKQuantityTypeIdentifierDietaryFiber": ("fiber", "g", {"g": 1.0}),
    "HKQuantityTypeIdentifierActiveEnergyBurned": ("active_energy", "kcal", {"kcal": 1.0, "Cal": 1.0, "kJ": 1 / 4.184}),
    "HKQuantityTypeIdentifierBasalEnergyBurned": ("basal_energy", "kcal", {"kcal": 1.0, "Cal": 1.0, "kJ": 1 / 4.184}),
    "HKQuantityTypeIdentifierDistanceWalkingRunning": ("distance", "mi", {"mi": 1.0, "km": 0.621371192237, "m": 1 / 1609.344}),
    "HKQuantityTypeIdentifierRestingHeartRate": ("resting_hr", "bpm", {"count/min": 1.0, "bpm": 1.0}),
    "HKQuantityTypeIdentifierHeartRateVariabilitySDNN": ("hrv", "ms", {"ms": 1.0, "s": 1000.0}),
    "HKQuantityTypeIdentifierVO2Max": ("vo2_max", "mL/min/kg", {"mL/min·kg": 1.0, "mL/min/kg": 1.0}),
}
_DURATION = {"s": 1 / 3600, "sec": 1 / 3600, "min": 1 / 60, "hr": 1.0, "h": 1.0}
_ASLEEP = {
    "HKCategoryValueSleepAnalysisAsleep", "HKCategoryValueSleepAnalysisAsleepUnspecified",
    "HKCategoryValueSleepAnalysisAsleepCore", "HKCategoryValueSleepAnalysisAsleepDeep",
    "HKCategoryValueSleepAnalysisAsleepREM",
}
_WORKOUTS = {
    "HKWorkoutActivityTypeRunning": "run_duration",
    "HKWorkoutActivityTypeSoccer": "soccer_duration",
}
_DISTANCE_UNITS = {"mi": 1.0, "km": 0.621371192237, "m": 1 / 1609.344}


def _date(value: str) -> datetime:
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None or parsed.utcoffset() is None:
        raise ValueError("timestamp has no UTC offset")
    return parsed


def _metadata(element: ET.Element, key: str) -> str:
    for child in element:
        if child.tag == "MetadataEntry" and child.get("key") == key:
            return child.get("value") or ""
    return ""


def _sample(element: ET.Element, skipped: Counter[str]) -> Sample | None:
    kind = element.get("type", "")
    is_sleep = element.tag == "Record" and kind == "HKCategoryTypeIdentifierSleepAnalysis"
    is_workout = element.tag == "Workout"
    if not (is_sleep or is_workout or kind in _QUANTITIES):
        return None
    start, end = element.get("startDate", ""), element.get("endDate", "")
    try:
        begin, finish = _date(start), _date(end)
        if finish < begin:
            raise ValueError("end precedes start")
    except ValueError:
        skipped["invalid_timestamp"] += 1
        return None

    if is_sleep:
        if element.get("value") not in _ASLEEP:
            return None
        metric, unit, raw_unit = "sleep", "h", "interval"
        value = (finish - begin).total_seconds() / 3600
    elif is_workout:
        metric = _WORKOUTS.get(element.get("workoutActivityType", ""))
        if metric is None:
            return None
        raw_unit = element.get("durationUnit", "")
        if raw_unit and raw_unit not in _DURATION:
            skipped["unsupported_unit"] += 1
            return None
        try:
            value = float(element.get("duration", "")) * _DURATION[raw_unit] if raw_unit else (finish - begin).total_seconds() / 3600
        except ValueError:
            skipped["invalid_value"] += 1
            return None
        unit = "h"
        raw_unit = raw_unit or "interval"
    else:
        metric, unit, units = _QUANTITIES[kind]
        raw_unit = element.get("unit", "")
        if raw_unit not in units:
            skipped["unsupported_unit"] += 1
            return None
        try:
            value = float(element.get("value", "")) * units[raw_unit]
        except ValueError:
            skipped["invalid_value"] += 1
            return None
        # Health XML uses fractions with the % unit. Daily scale spreadsheets
        # already express the same measurement in percentage points.
        if metric == "body_fat" and 0 <= value <= 1:
            value *= 100
    if not math.isfinite(value) or value < 0 or (metric == "body_fat" and value > 100):
        skipped["invalid_value"] += 1
        return None
    source = element.get("sourceName") or "Unknown source"
    key = _metadata(element, "HKMetadataKeySyncIdentifier") or element.get("uuid", "")
    zone = _metadata(element, "HKMetadataKeyTimeZone")
    return Sample(metric, source, start, end, value, unit, raw_unit, key, zone)


def _run_distance(element: ET.Element, workout: Sample, skipped: Counter[str]) -> Sample | None:
    if workout.metric != "run_duration" or not element.get("totalDistance"):
        return None
    raw_unit = element.get("totalDistanceUnit", "")
    if raw_unit not in _DISTANCE_UNITS:
        skipped["unsupported_unit"] += 1
        return None
    try:
        value = float(element.get("totalDistance", "")) * _DISTANCE_UNITS[raw_unit]
    except ValueError:
        skipped["invalid_value"] += 1
        return None
    if not math.isfinite(value) or value < 0:
        skipped["invalid_value"] += 1
        return None
    return Sample("run_distance", workout.source, workout.start, workout.end, value, "mi", raw_unit, workout.key, workout.zone)


@contextmanager
def _xml_stream(path: Path) -> Iterator[object]:
    if path.suffix.lower() != ".zip":
        with path.open("rb") as stream:
            yield stream
        return
    with ZipFile(path) as archive:
        names = [info for info in archive.infolist() if info.filename.rsplit("/", 1)[-1] == "export.xml" and not info.is_dir()]
        if len(names) != 1:
            raise ValueError("Apple Health ZIP must contain one export.xml")
        with archive.open(names[0]) as stream:
            yield stream


def read_apple(path: Path, skipped: Counter[str]) -> Iterator[Sample]:
    """Yield project metrics while retaining original offset timestamps and provenance.

    This reads source files without extracting archives or modifying files. Other Health
    record categories are deliberately ignored. Only top-level elements are cleared,
    after their metadata children have been processed.
    """
    with _xml_stream(path) as stream:
        context = ET.iterparse(stream, events=("start", "end"))
        _, root = next(context)
        if root.tag != "HealthData":
            raise ValueError("Expected Apple HealthData XML root")
        depth = 1
        for event, element in context:
            if event == "start":
                depth += 1
                continue
            if depth == 2:
                if element.tag in {"Record", "Workout"}:
                    sample = _sample(element, skipped)
                    if sample is not None:
                        yield sample
                        if element.tag == "Workout":
                            distance = _run_distance(element, sample, skipped)
                            if distance is not None:
                                yield distance
                root.clear()
            depth -= 1
