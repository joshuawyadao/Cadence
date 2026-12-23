"""Write synthetic dashboard summaries to a test runner’s private temporary folder."""

from contextlib import closing
from copy import deepcopy
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import sys

from cadence.dashboard import period, snapshot
from cadence.review import review
from cadence.store import connect


def generate(folder, db):
    db.execute("INSERT INTO files VALUES('apple','test','now','{}')")
    end = date(2024, 6, 29)
    for i in range(84):
        day = (end - timedelta(days=83-i)).isoformat()
        for metric, value, unit in [
            ("steps", 4200 + 27*i + 250*(i//7 % 3) + (800 if i >= 77 else 0), "count"),
            ("weight", 164 + i % 3, "lb"), ("protein", 123 + i % 7, "g"),
            ("calories", 2100 + i % 3 * 60 + (200 if i >= 77 else 0), "kcal"),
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
                           (i*10+j, day, name, 95 if i == 78 and j == 0 else 80 + (10 * change if i > 41 else 0)))
        if i >= 49 and i % 7 in (2, 3, 4):
            db.execute("INSERT INTO sets VALUES(?,?, '', 'Bodyweight', 'Standard',0,0,8,2)", (i*10, day))

    data = snapshot(db, review(db, end))

    def write(name, review_data):
        (folder / (name + ".json")).write_text(json.dumps(review_data))

    write("fixture", data)
    legacy = deepcopy(data)
    legacy.pop("sources")
    legacy.pop("calendar_reviews")
    legacy.pop("weekly_bests")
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
        edge.pop("weekly_bests")  # Older summaries predate weekly bests.
        edge["periods"][-1] = period(review(db, end, weeks, match_effort=False), "all", False)
        write(f"valid-{weeks}", edge)
        if weeks == 1:
            steps = edge["periods"][-1]["metrics"]["steps"]
            steps["compare"] = True
            steps["prior"] = steps["recent"]
            write("invalid-one-week", edge)

    for key, value in [("recent_day", "2024-06-22"), ("prior_day", "2024-06-23"),
                       ("prior_n", 999), ("recent", 90), ("rir", -1)]:
        bad = deepcopy(data)
        bad["weekly_bests"][0][key] = value
        write("invalid-" + key, bad)
    bad = deepcopy(data)
    for entry in bad["periods"]:
        entry["partial"] = True
    write("invalid-partial-best", bad)
    bad = deepcopy(data)
    bad["periods"][0]["training"][-1] = 0
    write("invalid-training-overlap", bad)

    # Multiple matches may share a training day. Each match has only one weekly high.
    best, = data["weekly_bests"]
    shared = [best, dict(best, name="Bench Press"), dict(best, base=None),
              dict(best, reps=9), dict(best, rir=1)]
    write("valid-shared-session", dict(data, weekly_bests=shared))
    write("invalid-duplicate-best", dict(data, weekly_bests=[best, dict(best, recent=100)]))
    # The prior high was on Monday in a week with just one logged training day.
    tuesday = date.fromisoformat(best["prior_day"]) + timedelta(days=1)
    other = dict(best, name="Bench Press", prior_day=tuesday.isoformat())
    write("invalid-prior-dates", dict(data, weekly_bests=[best, other]))
    distinct = [dict(item, recent_day=(end - timedelta(days=i)).isoformat())
                for i, item in enumerate(shared)]
    write("invalid-recent-dates", dict(data, weekly_bests=distinct))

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

    # Python keeps these two spellings distinct even though they display alike.
    with closing(connect(":memory:")) as exercises:
        for day in ("2024-05-02", "2024-05-29"):
            for name in ("Caf\u00e9 press", "Cafe\u0301 press"):
                exercises.execute("INSERT INTO sets VALUES(NULL,?, '', ?, 'Standard',0,50,8,2)",
                                  (day, name))
        write("valid-calendar-spellings", snapshot(exercises, review(exercises, end)))


if __name__ == "__main__":
    with closing(connect(":memory:")) as database:
        generate(Path(sys.argv[1]), database)
