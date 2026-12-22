from __future__ import annotations

from dataclasses import dataclass
from datetime import date
from decimal import Decimal


@dataclass(frozen=True)
class SetRecord:
    source_row: int
    workout_date: date
    workout: str
    exercise: str
    set_type: str
    weight: Decimal | None
    reps: Decimal | None
    rir: Decimal | None = None
    workout_duration_seconds: Decimal | None = None
    source_file: str = ""
    base_weight: Decimal | None = None
    has_set_duration_or_distance: bool = False


@dataclass(frozen=True)
class CellData:
    reference: str
    value: str | float | int | None
    formula: str | None
    style: str | None
    cell_type: str | None

    @property
    def is_empty(self) -> bool:
        return self.formula is None and self.value is None


@dataclass(frozen=True)
class SheetRef:
    name: str
    path: str
