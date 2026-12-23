"""Build the native app's offline, versioned summary from reviewed data."""

from datetime import date, datetime
import re

from .calendar_reviews import calendar_reviews
from .render import label
from .review import all_weeks, review
from .strength import weekly_bests


# Order matters. Prefer specific patterns (e.g. wrist curls) over broader ones.
_GROUPS = (
    ("Forearms", ("wrist", "reverse curl", "forearm")),
    ("Hamstrings", ("hamstring", "leg curl", "romanian deadlift", "stiff leg deadlift")),
    ("Calves", ("calf", "calves")),
    ("Adductors", ("adduct",)),
    ("Abs", ("crunch", "sit up", "ab wheel", "leg raise", "plank")),
    ("Glutes", ("glute", "hip thrust", "hip abduction", "deadlift")),
    ("Quads", ("squat", "leg press", "leg extension", "lunge", "step up")),
    ("Triceps", ("tricep", "close grip bench", "pushdown", "skull crusher")),
    ("Biceps", ("bicep", "curl")),
    ("Shoulders", ("shoulder", "overhead press", "delt", "lateral raise", "face pull",
                   "front raise", "military press", "upright row", "reverse fly")),
    ("Back", ("pulldown", "pull up", "chin up", "pullup", "chinup", "shrug")),
    ("Chest", ("bench press", "chest press", "incline press", "incline dumbbell press",
               "pec deck", "chest fly", "cable fly", "push up")),
)


def muscle(exercise):
    text = " ".join(exercise.casefold().replace("-", " ").split())
    return next((group for group, names in _GROUPS
                 if any(n in text for n in names)
                 or (group == "Back" and re.search(r"\b(?:rows?|rowing)\b", text))), "Other")


def _metric(name, item, field):
    # Avoid embedding a phone owner's name or arbitrary device identifiers.
    source = item["source"]
    if item["family"] == "apple":
        if "iphone" in source.casefold() or "watch" in source.casefold():
            source = "iPhone" if "iphone" in source.casefold() else "Watch"
        source = ("Apple Health (HealthKit) · " if item["live"] else "Apple Health · ") + source
    return dict(title=label(name), source=source, unit=item["unit"], withheld=item["withheld"],
                prior=item["prior"], recent=item["recent"], compare=item["compare"],
                dates=item["dates"], **{field: item[field]})


def period(data, key, effort):
    metrics = {name: _metric(name, item, "weeks") for name, item in data["trends"].items()}
    return dict(id=key, start=data["start"].isoformat(), end=data["end"].isoformat(),
                training=data["training"], partial=data["end"] >= date.today(),
                effort=effort, metrics=metrics,
                lifts=[dict(row, group=muscle(row["name"])) for row in data["lifts"]])


def snapshot(db, default_review):
    end = default_review["end"]
    result = []
    for key, weeks in (("4", 4), ("12", 12), ("26", 26), ("all", all_weeks(db, end))):
        effort = key in ("4", "12")
        data = default_review if key == "12" else review(db, end, weeks, match_effort=effort)
        result.append(period(data, key, effort))
    archive = []
    for entry in calendar_reviews(db, end, partial_saturday=result[1]["partial"]):
        metrics = {name: _metric(name, item, "overall") for name, item in entry["metrics"].items()}
        lifts = [dict(row, group=muscle(row["name"])) for row in entry["lifts"]]
        archive.append(dict(entry, metrics=metrics, lifts=lifts))
    return {"version": 1, "periods": result, "calendar_reviews": archive,
            "sources": _source_dates(db, default_review["coverage"]),
            "weekly_bests": [] if result[1]["partial"] else weekly_bests(db, end)}


def _source_dates(db, coverage):
    # Coverage already includes every effective series, even beyond the review cutoff.
    latest = {
        family: max((row["last"] for row in coverage if row["family"] == family), default=None)
        for family in ("apple", "nutrition")
    }
    latest["workouts"] = db.execute("SELECT max(day) FROM sets WHERE reps>0").fetchone()[0]
    imported = {}
    for family, timestamp in db.execute("SELECT family, imported FROM files"):
        if family not in {"apple", "healthkit", "nutrition", "workouts"}:
            continue
        try:
            parsed = datetime.fromisoformat(timestamp)
            if parsed.tzinfo is None or parsed.utcoffset() is None:
                continue
            value = int(parsed.timestamp())
        except (ValueError, TypeError, OverflowError):
            continue
        if family == "healthkit":
            family = "apple"
        imported[family] = max(imported.get(family, value), value)
    return {family: {"latest": day, "imported_at": imported.get(family)}
            for family, day in latest.items()}
