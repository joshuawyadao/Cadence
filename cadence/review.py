"""Cadence summaries. Never sum two sources for the same metric."""

import json
from datetime import date, datetime, timedelta
from itertools import groupby
from math import ceil
from statistics import fmean

from .strength import matched_lifts

TOTALS = {"steps", "calories", "protein", "carbs", "fat", "fiber", "active_energy",
          "basal_energy", "distance", "run_distance", "run_duration", "soccer_duration"}


def saturday(today):
    return today - timedelta(days=(today.weekday() - 5) % 7)


def daily(metric, rows):
    if any(row["conflict"] for row in rows):
        return None
    if metric == "sleep":
        # Union overlapping stage and summary intervals from the same source.
        hours = 0
        latest = None
        for start, end in sorted((datetime.fromisoformat(r["start"]),
                                  datetime.fromisoformat(r["end"])) for r in rows):
            if latest is None or end > latest:
                hours += (end - max(start, latest or start)).total_seconds() / 3600
                latest = end
        return hours
    if metric in TOTALS:
        if len(rows) > 1 and metric in {"steps", "active_energy", "basal_energy", "distance",
                                       "run_distance", "run_duration", "soccer_duration"}:
            spans = sorted((datetime.fromisoformat(r["start"]),
                            datetime.fromisoformat(r["end"])) for r in rows)
            if any(b[0] < a[1] for a, b in zip(spans, spans[1:])):
                return None  # overlapping cumulative samples are ambiguous
        return sum(r["value"] for r in rows)
    return fmean(r["value"] for r in rows)


def summarize(values):
    logged = [v for v in values if v is not None]
    return {"average": fmean(logged) if logged else None, "days": len(logged)}


def daily_observations(db, start, end):
    """Share effective source days, including withheld values, across review types."""
    rows = db.execute("""
        SELECT * FROM review_samples WHERE day BETWEEN ? AND ?
        ORDER BY day, family, metric, source
    """, (start.isoformat(), end.isoformat()))
    for (day, family, metric, source), group in groupby(
        rows, lambda r: (r["day"], r["family"], r["metric"], r["source"])
    ):
        records = list(group)
        yield (date.fromisoformat(day), family, metric, source, records[0]["unit"],
               daily(metric, records), any(row["live"] for row in records))


def health(db, start, end):
    weeks = ((end - start).days + 1) // 7
    half_weeks = weeks // 2
    half_days = half_weeks * 7
    recent_offset = (weeks - half_weeks) * 7 if half_weeks else 0
    period_days = weeks * 7
    series = {}
    for row in db.execute("""
        SELECT family, metric, source, unit, group_concat(DISTINCT raw_unit) AS original,
               min(day) AS first, max(day) AS last, count(DISTINCT day) AS logged,
               sum(duplicates) AS duplicates, sum(conflict) AS conflicts, count(*) AS records
        FROM review_samples GROUP BY family, metric, source, unit ORDER BY metric, source
    """):
        key = (row["family"], row["metric"], row["source"])
        series[key] = dict(row, days=[None] * period_days, withheld=0, live=False)

    for day, family, metric, source, _, value, live in daily_observations(db, start, end):
        item = series[family, metric, source]
        item["live"] |= live
        item["days"][(day - start).days] = value
        item["withheld"] += int(value is None)

    selected = {}
    for item in series.values():
        days = item.pop("days")
        item["weeks"] = [summarize(days[i:i+7]) for i in range(0, period_days, 7)]
        item["prior"], item["recent"] = (
            summarize(days[:half_days]),
            summarize(days[recent_offset:]),
        )
        item["dates"] = [(start + timedelta(days=i)).isoformat()
                         for i, v in enumerate(days) if v is not None]
        # Compare only when at least half of each half's weeks have observations.
        counts = [
            sum(week["days"] > 0 for week in item["weeks"][:half_weeks]),
            sum(week["days"] > 0 for week in item["weeks"][-half_weeks:]),
        ] if half_weeks else [0, 0]
        item["compare"] = bool(half_weeks and min(counts) >= ceil(half_weeks / 2))
        usable_days = len(item["dates"])
        item["gaps"] = period_days - usable_days
        rank = (item["compare"], min(counts), usable_days, item["family"] == "apple", item["live"])
        metric = item["metric"]
        if usable_days and (metric not in selected or rank > selected[metric][0]):
            selected[metric] = rank, item
    return list(series.values()), {k: v[1] for k, v in selected.items()}


def all_weeks(db, end):
    """Number of calendar weeks from the first workout through the end date."""
    earliest = db.execute("SELECT min(day) FROM sets WHERE day<=?",
                          (end.isoformat(),)).fetchone()[0]
    if earliest is None:
        earliest = db.execute("SELECT min(day) FROM review_samples WHERE day<=?",
                              (end.isoformat(),)).fetchone()[0]
    if earliest is None:
        return 1
    first_day = date.fromisoformat(earliest)
    first_sunday = first_day - timedelta(days=(first_day.weekday() + 1) % 7)
    return max(1, (end - first_sunday).days // 7 + 1)


def review(db, end, weeks=12, *, match_effort=None):
    if end.weekday() != 5:
        raise ValueError("Choose a Saturday as the ending date.")
    if not isinstance(weeks, int) or isinstance(weeks, bool) or weeks < 1:
        raise ValueError("Weeks must be a positive integer.")
    start = end - timedelta(days=weeks * 7 - 1)
    coverage, trends = health(db, start, end)
    if match_effort is None:
        match_effort = weeks in (4, 12)
    lifts = matched_lifts(db, start, end, match_effort=match_effort)
    workouts = dict(db.execute("""
        SELECT min(day) AS first, max(day) AS last, count(*) AS records,
               count(DISTINCT day) AS logged FROM sets
    """).fetchone())
    training = [0] * weeks
    for row in db.execute("SELECT DISTINCT day FROM sets WHERE day BETWEEN ? AND ?",
                          (start.isoformat(), end.isoformat())):
        training[(date.fromisoformat(row[0]) - start).days // 7] += 1
    return dict(start=start, end=end, coverage=coverage, trends=trends,
                lifts=lifts, training=training, workouts=workouts,
                files={r["family"]: json.loads(r["skipped"])
                       for r in db.execute("SELECT * FROM files")})
