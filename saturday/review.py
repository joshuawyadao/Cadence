"""Twelve-week summaries. Never sum two sources for the same metric."""

import json
from datetime import date, datetime, timedelta
from itertools import groupby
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


def health(db, start, end):
    series = {}
    for row in db.execute("""
        SELECT family, metric, source, unit, group_concat(DISTINCT raw_unit) AS original,
               min(day) AS first, max(day) AS last, count(DISTINCT day) AS logged,
               sum(duplicates) AS duplicates, sum(conflict) AS conflicts, count(*) AS records
        FROM samples GROUP BY family, metric, source, unit ORDER BY metric, source
    """):
        key = (row["family"], row["metric"], row["source"])
        series[key] = dict(row, days=[None] * 84, withheld=0)

    rows = db.execute("""
        SELECT * FROM samples WHERE day BETWEEN ? AND ?
        ORDER BY day, family, metric, source
    """, (start.isoformat(), end.isoformat()))
    for (day, family, metric, source), group in groupby(
        rows, lambda r: (r["day"], r["family"], r["metric"], r["source"])
    ):
        item = series[family, metric, source]
        value = daily(metric, list(group))
        item["days"][(date.fromisoformat(day) - start).days] = value
        item["withheld"] += int(value is None)

    selected = {}
    for item in series.values():
        days = item.pop("days")
        item["weeks"] = [summarize(days[i:i+7]) for i in range(0, 84, 7)]
        item["prior"], item["recent"] = summarize(days[:42]), summarize(days[42:])
        prior, recent = item["prior"]["days"], item["recent"]["days"]
        item["gaps"] = 84 - prior - recent
        item["dates"] = [(start + timedelta(days=i)).isoformat()
                         for i, v in enumerate(days) if v is not None]
        # Compare only when at least half of each half's weeks have observations.
        counts = [sum(w["days"] > 0 for w in item["weeks"][i:i+6]) for i in (0, 6)]
        item["compare"] = min(counts) >= 3
        rank = (item["compare"], min(counts), prior + recent, item["family"] == "apple")
        metric = item["metric"]
        if prior + recent and (metric not in selected or rank > selected[metric][0]):
            selected[metric] = rank, item
    return list(series.values()), {k: v[1] for k, v in selected.items()}


def review(db, end):
    if end.weekday() != 5:
        raise ValueError("Choose a Saturday as the ending date.")
    start = end - timedelta(days=83)
    coverage, trends = health(db, start, end)
    lifts = matched_lifts(db, start, end)
    workouts = dict(db.execute("""
        SELECT min(day) AS first, max(day) AS last, count(*) AS records,
               count(DISTINCT day) AS logged FROM sets
    """).fetchone())
    training = [0] * 12
    for row in db.execute("SELECT DISTINCT day FROM sets WHERE day BETWEEN ? AND ?",
                          (start.isoformat(), end.isoformat())):
        training[(date.fromisoformat(row[0]) - start).days // 7] += 1
    return dict(start=start, end=end, coverage=coverage, trends=trends,
                lifts=lifts, training=training, workouts=workouts,
                files={r["family"]: json.loads(r["skipped"])
                       for r in db.execute("SELECT * FROM files")})
