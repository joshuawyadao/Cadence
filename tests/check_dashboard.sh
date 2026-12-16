#!/bin/sh
# Run from the repository root on a Mac with Xcode.
set -eu
output=$(mktemp -d "${TMPDIR:-/tmp}/SaturdayCheck.XXXXXX")
python3 - "$output" <<'PY'
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import sys

from saturday.dashboard import snapshot
from saturday.review import review
from saturday.store import connect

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
data = snapshot(db, review(db, end))
Path(sys.argv[1], "fixture.json").write_text(json.dumps(data))
PY
swiftc Dashboard/History.swift Dashboard/Anatomy.swift Dashboard/DashboardView.swift \
    Dashboard/WeeklyTakeaway.swift Dashboard/WeekMarkers.swift Dashboard/CardSettings.swift \
    Dashboard/MetricTarget.swift Dashboard/TrendCard.swift Dashboard/StrengthSection.swift tests/CheckDashboard.swift \
    -o "$output/check"
"$output/check" "$output/fixture.json" "$output"
echo "Synthetic layouts and check executable in $output"
