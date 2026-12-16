"""Read the Bridge's validated sets and compare like-for-like loads."""

import csv
from datetime import date, timedelta
import math
from collections import defaultdict
from statistics import median


def read_sets(path):
    try:
        from macrofactor_bridge.importers import load_exercise_log_with_diagnostics
    except ModuleNotFoundError as exc:
        raise ValueError("Add the trusted Bridge src directory to PYTHONPATH for workouts.") from exc
    if path.suffix.lower() != ".csv":
        raise ValueError("Use the all-time granular workout CSV in pounds.")
    log = load_exercise_log_with_diagnostics(path)
    # Bridge intentionally omits the equipment base weight. Join the same CSV
    # by logical record number so even identical working sets survive.
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        headers = {h.strip(): h for h in reader.fieldnames or []}
        base = next((headers[h] for h in ("Exercise Base Weight (lb)", "Exercise Base Weight (lbs)")
                     if h in headers), None)
        if not base:
            raise ValueError("Expected an exercise base weight column in pounds.")
        for n, (raw, record) in enumerate(zip(reader, log.records, strict=True), 2):
            if record.source_row != n or not record.exercise:
                raise ValueError("Workout rows do not match the validated export.")
            values = [float(x) if x is not None and str(x).strip() else None
                      for x in (raw[base], record.weight, record.reps, record.rir)]
            if any(x is not None and not math.isfinite(x) for x in values):
                raise ValueError("Invalid workout number.")
            yield (n, record.workout_date.isoformat(), record.workout, record.exercise,
                   record.set_type, *values)


def matched_lifts(db, start, end, *, match_effort=True):
    """Compare equal outer halves by daily heaviest standard set.

    A middle week is omitted when the selected period has an odd number of
    weeks. Older periods may include sets whose effort was never reported.
    """
    days = (end - start).days + 1
    if days < 14 or days % 7:
        return []
    half_days = (days // 14) * 7
    recent_start = end - timedelta(days=half_days - 1)
    series = defaultdict(lambda: ({}, {}))
    for day, lift, base, load, reps, rir in db.execute("""
        SELECT day, exercise, base, load, reps, rir FROM sets
        WHERE day BETWEEN ? AND ? AND lower(kind) IN ('standard','standard set')
          AND load > 0 AND reps > 0
    """, (start.isoformat(), end.isoformat())):
        when = date.fromisoformat(day)
        if when < start + timedelta(days=half_days):
            half = 0
        elif when >= recent_start:
            half = 1
        else:
            continue
        if match_effort and rir is None:
            continue
        effective_rir = rir if match_effort else None
        by_date = series[lift, base, reps, effective_rir][half]
        by_date[day] = max(load, by_date.get(day, load))

    best = {}
    for (name, base, reps, rir), (first, last) in series.items():
        if not first or not last:
            continue
        a, b = len(first), len(last)
        rank = (min(a, b), a + b, reps, -(rir or 0))
        key = (name, base)
        if key not in best or rank > best[key][0]:
            best[key] = rank, dict(name=name, base=base, reps=reps, rir=rir,
                                   prior=median(first.values()), recent=median(last.values()),
                                   prior_n=a, recent_n=b)
    return [item for _, item in sorted(best.values(), key=lambda pair: pair[1]["name"])]
