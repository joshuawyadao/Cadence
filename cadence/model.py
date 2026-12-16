"""Rows shared by the historical readers."""

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class Sample:
    metric: str
    source: str
    start: str
    end: str
    value: float
    unit: str
    raw_unit: str
    key: str = ""
    zone: str = ""
