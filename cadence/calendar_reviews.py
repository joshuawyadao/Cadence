"""Calendar-aligned reviews, independent of the weekly chart ranges."""

from calendar import monthrange
from collections import defaultdict
from datetime import date

from .review import daily_observations, summarize
from .strength import compare_lifts


def _periods(day):
    for months in (1, 3, 6, 12):
        first = 1 + (day.month - 1) // months * months
        yield months, date(day.year, first, 1)


def _metrics(series, start, end, partial):
    half = ((end - start).days + 1) // 2
    selected = {}
    for (family, metric, source, unit), records in series.items():
        values = [(day, value) for day, value, _ in records if value is not None]
        if not values:
            continue
        prior = summarize(value for day, value in values if (day - start).days < half)
        recent = summarize(value for day, value in values if (end - day).days < half)
        thinner = min(prior["days"], recent["days"])
        compare = not partial and thinner * 2 >= half
        live = any(live for _, _, live in records)
        # Prefer comparable coverage. For snapshots, prefer the most usable days.
        rank = (compare, thinner if compare else 0, len(values), family == "apple", live)
        if metric not in selected or rank > selected[metric][0]:
            selected[metric] = rank, dict(
                family=family, source=source, live=live, unit=unit,
                overall=summarize(value for _, value in values),
                prior=prior, recent=recent, compare=compare,
                dates=[day.isoformat() for day, _ in values], withheld=len(records) - len(values),
            )
    return {name: item for name, (_, item) in selected.items()}


def calendar_reviews(db, cutoff, *, partial_saturday):
    # Read daily evidence once, including health history before the first workout.
    series = defaultdict(lambda: defaultdict(list))
    training = defaultdict(list)
    for day, family, metric, source, unit, value, live in daily_observations(db, date.min, cutoff):
        observation = day, value, live
        for key in _periods(day):
            series[key][family, metric, source, unit].append(observation)
    for (stamp,) in db.execute(
        "SELECT DISTINCT day FROM sets WHERE reps > 0 AND day <= ? ORDER BY day",
        (cutoff.isoformat(),),
    ):
        for key in _periods(date.fromisoformat(stamp)):
            training[key].append(stamp)

    keys = series.keys() | training.keys()
    for key in sorted(keys, key=lambda k: (k[0], -k[1].toordinal())):
        months, start = key
        last_month = start.month + months - 1
        last = date(start.year, last_month, monthrange(start.year, last_month)[1])
        end = min(last, cutoff)
        partial = end < last or (end == cutoff and partial_saturday)
        metrics = _metrics(series[key], start, end, partial)
        days = training[key]
        if not metrics and not days:
            continue
        lifts = []
        if not partial and len(days) >= 2:
            lifts = compare_lifts(db, start, end, ((end - start).days + 1) // 2)
        yield dict(months=months, start=start.isoformat(), end=end.isoformat(), partial=partial,
                   training=days, metrics=metrics, lifts=lifts)
