#!/bin/sh
# Run from the repository root on a Mac with Xcode.
set -eu
output=$(mktemp -d "${TMPDIR:-/tmp}/CadenceCheck.XXXXXX")
python3 -B - "$output" <<'PY'
from copy import deepcopy
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import sys

from cadence.dashboard import period, snapshot
from cadence.review import review
from cadence.store import connect

db = connect(":memory:")
db.execute("INSERT INTO files VALUES('apple','test','now','{}')")
end = date(2024, 6, 29)
for i in range(84):
    day = (end - timedelta(days=83-i)).isoformat()
    for metric, value, unit in [
        ("steps", 4200 + 27*i + 250*(i//7 % 3) + (800 if i >= 77 else 0), "count"),
        ("weight", 164 + i % 3, "lb"), ("protein", 123 + i % 7, "g"),
        ("calories", 2100 + i % 3 * 60, "kcal"),
        ("sleep", 7 + (i % 11) / 12 + (i // 28) / 6, "h"),
        ("resting_hr", 64 - i // 14 + i % 5, "bpm"),
        ("expenditure", 2500 + i % 9 * 20, "kcal"),
    ]:
        if (metric == "weight" and i < 49) or (metric == "protein" and i < 79):
            continue
        start = finish = day
        if metric == "sleep":
            wake = datetime.fromisoformat(day + "T07:00:00")
            start, finish = (wake - timedelta(hours=value)).isoformat(), wake.isoformat()
        db.execute("""INSERT INTO samples(family,metric,source,start,end,day,value,unit,raw_unit,identity,zone)
                      VALUES('apple',?,'Sample',?,?,?,?,?,?,?,'')""",
                   (metric,start,finish,day,value,unit,unit,day))
    if i % 7 == 1:
        for j, (name, change) in enumerate([("Cable Row", 1), ("Bench Press", 1),
                                           ("Chest Fly", -1), ("Squat", 0), ("Biceps Curl", -1)]):
            db.execute("INSERT INTO sets VALUES(?,?, '', ?, 'Standard',0,?,8,2)",
                       (i*10+j, day, name, 80 + (10 * change if i > 41 else 0)))
folder = Path(sys.argv[1])
data = snapshot(db, review(db, end))
def write(name, review_data):
    (folder / (name + ".json")).write_text(json.dumps(review_data))

write("fixture", data)
legacy = deepcopy(data)
legacy.pop("sources")
legacy.pop("calendar_reviews")
write("legacy", legacy)

for case in ("boundary", "partial", "training", "duplicate", "count", "sparse", "lift",
             "negative", "inflated-half", "inflated-total",
             "effort", "shift", "duplicate-day", "withheld", "repeated-lift", "archive"):
    bad = deepcopy(data)
    archive = bad["calendar_reviews"]
    june, may = archive[:2]
    assert may["start"] == "2024-05-01" and not may["partial"]
    steps = may["metrics"]["steps"]
    if case == "boundary":
        may["start"] = "2024-04-30"
    elif case == "partial":
        june["partial"] = False
    elif case == "training":
        archive[-1]["training"].pop()
    elif case == "duplicate":
        archive.append(may)
    elif case == "count":
        steps["prior"]["days"] += 1
    elif case == "negative":
        steps["prior"]["average"] = -1
    elif case == "inflated-half":
        steps["recent"]["average"] *= 10
    elif case == "inflated-total":
        # Thirty-day April has no omitted middle day.
        archive[2]["metrics"]["steps"]["overall"]["average"] += 1
    elif case == "sparse":
        may["metrics"]["weight"]["compare"] = True
    elif case == "lift":
        may["lifts"][0]["recent_n"] = len(may["training"])
    elif case == "effort":
        may["lifts"][0]["rir"] = None
    elif case == "shift":
        steps["dates"][0] = "2024-04-30"
    elif case == "duplicate-day":
        steps["dates"][0] = steps["dates"][1]
    elif case == "withheld":
        steps["withheld"] = 1
    elif case == "repeated-lift":
        may["lifts"].append(may["lifts"][0])
    elif case == "archive":
        archive.pop()
    write("invalid-calendar-" + case, bad)

for weeks in (1, 5):
    edge = deepcopy(data)
    edge["periods"][-1] = period(review(db, end, weeks, match_effort=False), "all", False)
    write(f"valid-{weeks}", edge)
    if weeks == 1:
        steps = edge["periods"][-1]["metrics"]["steps"]
        steps["compare"] = True
        steps["prior"] = steps["recent"]
        write("invalid-one-week", edge)

for case in ("overcount", "missing-dates", "duplicate-date", "wrong-week", "sparse-comparison"):
    bad = deepcopy(data)
    metrics = bad["periods"][1]["metrics"]
    steps = metrics["steps"]
    if case == "overcount":
        steps["recent"]["days"] = 999
    elif case == "missing-dates":
        steps["dates"] = []
    elif case == "duplicate-date":
        steps["dates"][-1] = steps["dates"][0]
    elif case == "wrong-week":
        metrics["weight"]["dates"][0] = steps["dates"][0]
    else:
        # One logged week per side is too sparse to support a six-week comparison.
        steps["dates"] = steps["dates"][:7] + steps["dates"][-7:]
        steps["weeks"][1:-1] = [{"days": 0, "average": None}] * 10
        steps["prior"], steps["recent"] = steps["weeks"][0], steps["weeks"][-1]
    write("invalid-" + case, bad)
PY
case "${1:---offscreen}" in
    --offscreen) set -- -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker tests/Background.plist ;;
    --foreground) set -- -D FOREGROUND_CHECKS ;;
    *) echo "Use --offscreen or --foreground" >&2; exit 2 ;;
esac
swiftc "$@" Dashboard/History.swift Dashboard/SourceFreshness.swift Dashboard/SourceStatusView.swift \
    Dashboard/CadenceBrand.swift Dashboard/Anatomy.swift Dashboard/DashboardView.swift \
    Dashboard/WeeklyTakeaway.swift Dashboard/CalendarReviews.swift Dashboard/WeekMarkers.swift Dashboard/CardSettings.swift \
    Dashboard/MetricTarget.swift Dashboard/TrendCard.swift Dashboard/StrengthSection.swift tests/CheckDashboard.swift tests/CheckSourceFreshness.swift tests/CheckCalendarReviews.swift \
    -o "$output/check"
"$output/check" "$output/fixture.json" "$output"
echo "Synthetic layouts and check executable in $output"
