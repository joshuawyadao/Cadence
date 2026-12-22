"""Self-contained Cadence review. No network requests or executable content."""

from datetime import date, timedelta
from html import escape
from pathlib import Path

PRIMARY = ("weight", "steps", "calories", "protein")
LABELS = {"resting_hr": "Resting heart rate", "hrv": "HRV (SDNN)", "vo2_max": "VO₂ max",
          "distance": "Walking + running distance", "expenditure": "Estimated expenditure",
          "body_fat": "Body fat estimate", "sleep": "Sleep by interval end date",
          "soccer_duration": "Soccer per logged day", "run_duration": "Running per logged day"}


def label(metric):
    return LABELS.get(metric, metric.replace("_", " ").capitalize())


def number(value):
    return f"{value:,.2f}".rstrip("0").rstrip(".")


def source(item):
    name = escape(item["source"])
    if item["live"]:
        return f"Apple Health (HealthKit) · {name}"
    return f"Apple Health · {name}" if item["family"] == "apple" else name


def card(metric, item, start):
    heading = f'<h3>{label(metric)}</h3>'
    if not item:
        return f'<article>{heading}<strong>—</strong><p>No usable days in this period</p></article>'
    unit = "steps" if metric == "steps" else escape(item["unit"])
    def display(value):
        return f"{value:,.0f}" if metric in {"steps", "calories"} else number(value)

    prior, recent = item["prior"], item["recent"]
    weeks = item["weeks"]
    if item["compare"]:
        diff = recent["average"] - prior["average"]
        delta = f"{diff:+,.0f}" if metric in {"steps", "calories"} else f"{diff:+,.2f}"
        change_unit = "percentage points" if unit == "%" else unit
        summary = (f'<strong>{display(recent["average"])} <small>{unit}</small></strong>'
                   f'<p>{delta} {change_unit} from {display(prior["average"])} {unit}</p>'
                   f'<p>Logged days · {prior["days"]}/42 → {recent["days"]}/42</p>')
    else:
        index = max(i for i, w in enumerate(weeks) if w["days"])
        week = weeks[index]
        last = start + timedelta(days=index * 7 + 6)
        summary = (f'<strong>{display(week["average"])} <small>{unit}</small></strong>'
                   f'<p>Snapshot · week ending {last}</p>'
                   f'<p>{week["days"]}/7 days · {84-item["gaps"]}/84 overall</p>'
                   '<p>Too few weeks to compare</p>')
    maximum = max(w["average"] or 0 for w in weeks) or 1
    bars, evidence = [], []
    for i, w in enumerate(weeks):
        day = start + timedelta(days=i * 7)
        value = w["average"]
        height = 100 * (value or 0) / maximum
        bars.append(f'<i style="height:{max(2, height):.2f}%" class="{"gap" if value is None else ""}"></i>')
        text = "No data" if value is None else f"{display(value)} {unit}"
        evidence.append(f'<li>{day} · {text} · {w["days"]}/7 days</li>')
    return (f'<article>{heading}{summary}<div class="bars" aria-hidden="true">{"".join(bars)}</div>'
            f'<p>{source(item)}</p><details><summary>Weekly evidence</summary>'
            f'<ul>{"".join(evidence)}</ul><p>Usable dates · {", ".join(item["dates"])}</p>'
            '</details></article>')


def strength(data):
    rows = []
    counts = [0, 0, 0]
    for lift in data["lifts"]:
        a, b = lift["prior"], lift["recent"]
        direction = 0 if b > a else 1 if a == b else 2
        counts[direction] += 1
        before, after = lift["prior_n"], lift["recent_n"]
        base = "unreported" if lift["base"] is None else number(lift["base"]) + " lb"
        note = " · Limited evidence" if min(before, after) == 1 else ""
        rows.append(f"""<li><b>{escape(lift['name'])}</b>
            <span>{number(a)} → {number(b)} lb · {(b/a-1):+.1%}</span>
            <p>{number(lift['reps'])} reps · {number(lift['rir'])} RIR · Base {base}
            · {before} → {after} sessions{note}</p></li>""")
    heading = (f"{counts[0]} higher · {counts[1]} unchanged · {counts[2]} lower"
               if rows else "No matched lifts in this period")
    workout = data["workouts"]
    meta = ""
    if workout["records"]:
        days = sum(data["training"])
        weeks = []
        for index, count in enumerate(data["training"]):
            sunday = data["start"] + timedelta(weeks=index)
            saturday = sunday + timedelta(days=6)
            note = " · Partial" if saturday >= date.today() else ""
            result = f"{count} logged days" if count else "No logged days"
            weeks.append(f"<li>{sunday} – {saturday} · {result}{note}</li>")
        meta = (f'<p>MacroFactor · {workout["records"]:,} sets across {workout["logged"]} dates '
                f'from {workout["first"]} to {workout["last"]}. '
                f'{days} training days in this review. The export cannot confirm week completeness.</p>'
                f'<details><summary>Training dates by week</summary><ul>{"".join(weeks)}</ul></details>')
    return f"""<h2>Strength</h2><article><strong>{heading}</strong>
        <p>Median of each day’s heaviest comparable standard set. One session means one date.
        A single date in either half limits the comparison.</p>
        <ul class="lifts">{"".join(rows)}</ul>{meta}</article>"""


def inventory(data):
    rows = []
    for s in data["coverage"]:
        chosen = " · displayed" if data["trends"].get(s["metric"]) is s else ""
        halves = " → ".join(
            f'{number(half["average"])} ({half["days"]}d)' if half["days"] else "—"
            for half in (s["prior"], s["recent"])
        ) if s["compare"] else "Insufficient weeks"
        rows.append(f"""<tr><th scope="row">{label(s['metric'])} · {escape(s['unit'])}
            <p>{source(s)}{chosen}</p></th>
            <td>{s['first']} – {s['last']}<p>{s['logged']} days · {s['records']:,} records
            · {escape(s['original'])}</p></td>
            <td>{84-s['gaps']}/84 usable · {s['gaps']} gaps<p>{s['withheld']} withheld</p></td>
            <td>{halves}</td>
            <td>{s['duplicates']} repeated · {s['conflicts']} conflicting</td></tr>""")
    missing = [label(key) for key in ("weight", "steps", "calories", "protein", "body_fat",
               "waist", "sleep", "resting_hr", "hrv", "vo2_max", "run_duration", "soccer_duration")
               if key not in data["trends"]]
    gaps = f'<p>No usable data this period · {", ".join(missing)}</p>' if missing else ""
    warnings = [f"{escape(family)} · {escape(key.replace('_',' '))} · {count}"
                for family, skipped in data["files"].items() for key, count in skipped.items()]
    return f"""<h2>Coverage</h2><article>Loaded snapshots · {", ".join(sorted(data["files"]))}
        {gaps}<p>{"<br>".join(warnings)}</p>
        <p>Missing days stay unknown. Overlapping sources are kept separate. Partial weeks
        use logged days only. A comparison requires observations in at least three weeks
        of each half. Repeats and conflicts cover the entire export.</p>
        <div class="scroll"><table><thead><tr><th>Metric and source</th><th>Full history</th>
        <th>Review period</th><th>Six-week averages (days)</th><th>Identity checks</th></tr></thead>
        <tbody>{"".join(rows)}</tbody></table></div></article>""" if rows else (
        "<h2>Coverage</h2><article>No health records. Add Apple Health or MacroFactor nutrition "
        "to review health trends.</article>")


def calendar_review(review):
    """Display one already reviewed calendar period with its source evidence."""
    start, end = review["start"], review["end"]
    days = (date.fromisoformat(end) - date.fromisoformat(start)).days + 1
    half = days // 2
    metrics = []
    for key, item in sorted(review["metrics"].items()):
        overall = item["overall"]
        unit = "steps" if key == "steps" else escape(item["unit"])
        title = escape(item["title"])
        value = number(overall["average"]) if overall["average"] is not None else "—"
        comparison = "<p>Snapshot · Comparison unavailable</p>"
        if item["compare"]:
            prior, recent = item["prior"], item["recent"]
            delta = recent["average"] - prior["average"]
            change_unit = "percentage points" if item["unit"] == "%" else unit
            comparison = (f'<p>First half {number(prior["average"])} → last half '
                          f'{number(recent["average"])} {unit} · {delta:+.2f} '
                          f'{change_unit} · {prior["days"]}/{half} and '
                          f'{recent["days"]}/{half} logged days</p>')
        dates = ", ".join(escape(day) for day in item["dates"])
        metrics.append(f'<article><h4>{title}</h4><strong>{value} <small>{unit}</small></strong>'
                       f'<p>{overall["days"]}/{days} logged days · {days-overall["days"]} '
                       f'without usable records</p>{comparison}'
                       f'<details><summary>Source and dates for {title}</summary>'
                       f'<p>{escape(item["source"])} · {item["withheld"]} withheld</p>'
                       f'<p>{dates or "No usable dates"}</p></details></article>')
    training = review["training"]
    training_dates = ", ".join(escape(day) for day in training) or "No logged training dates"
    lifts = []
    for lift in review["lifts"]:
        base = "unreported" if lift["base"] is None else f'{number(lift["base"])} lb'
        effort = "unreported" if lift["rir"] is None else number(lift["rir"])
        note = " · Limited evidence" if min(lift["prior_n"], lift["recent_n"]) == 1 else ""
        lifts.append(f'<li><b>{escape(lift["name"])}</b> · '
                     f'{number(lift["prior"])} → {number(lift["recent"])} lb · '
                     f'{number(lift["reps"])} reps · {effort} RIR · Base {base} · '
                     f'{lift["prior_n"]} → {lift["recent_n"]} dates{note}</li>')
    lift_note = (f'<details><summary>Matched lifts · {len(lifts)}</summary>'
                 '<p>Median daily heaviest standard sets at matching reps, base weight and reported effort.</p>'
                 f'<ul class="lifts">{"".join(lifts)}</ul></details>' if lifts else '')
    status = " · In progress through selected Saturday" if review["partial"] else ""
    first = date.fromisoformat(start)
    name = {1: first.strftime("%B"), 3: f"Q{1 + (first.month - 1) // 3}",
            6: "Jan–Jun" if first.month == 1 else "Jul–Dec", 12: "Year"}[review["months"]]
    return (f'<details class="calendar-period"><summary>{name} {first.year} · {escape(start)} – {escape(end)}'
            f'{status}</summary><p>Calendar days · {days}. Averages use logged days only. '
            f'An odd middle day is excluded from the two halves.</p>'
            f'<section>{"".join(metrics)}</section>'
            f'<details><summary>Logged training dates · {len(training)}</summary>'
            f'<p>{training_dates}</p></details>{lift_note}</details>')


def calendar_archive(reviews):
    if not reviews:
        return ""
    names = {1: "Months", 3: "Quarters", 6: "Half-years", 12: "Years"}
    groups = []
    for months, name in names.items():
        entries = [calendar_review(item) for item in reviews if item["months"] == months]
        if entries:
            groups.append(f'<details class="calendar-group"><summary>{name} · '
                          f'{len(entries)}</summary>{"".join(entries)}</details>')
    return ('<h2>Calendar reviews</h2><p>Comparisons require a completed period and records '
            'on at least half the days in each half. Missing dates remain unknown.</p>'
            + "".join(groups))


def render(data, calendar_reviews=()):
    root = Path(__file__).resolve().parent
    banner = (root.parent / "docs/sunrise.svg").read_text()
    css = (root / "review.css").read_text()
    start, end = data["start"], data["end"]
    warning = " · Partial week" if end >= date.today() else ""
    trends = data["trends"]
    primary = "".join(card(m, trends.get(m), start) for m in PRIMARY)
    extra = "".join(card(m, trends[m], start) for m in sorted(trends.keys() - set(PRIMARY)))
    return f"""<!doctype html><html lang="en"><meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
    <title>Cadence · Weekly review</title><style>{css}</style>
    <main><div class="masthead">{banner}</div><header>{start} – {end}{warning}</header>
    <h1>Weekly review</h1><p>First six weeks through {start+timedelta(days=41)}
    → last six from {start+timedelta(days=42)} · Sunday to Saturday</p>
    <h2>Health &amp; nutrition</h2><section>{primary}</section>
    {f'<details><summary>Activity, nutrition &amp; recovery</summary><section>{extra}</section></details>' if extra else ''}
    {strength(data)}{inventory(data)}{calendar_archive(calendar_reviews)}
    <footer>Private local review · Coach weeks run Monday to Sunday.</footer></main></html>"""
