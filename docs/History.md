# Local history on Mac

Cadence reads historical files and builds a private offline HTML review and a [native dashboard summary](Dashboard.md). File imports run offline. With [automatic HealthKit sync](HealthSync.md), the Mac app receives changes from a paired iPhone and updates the same database and reports. Neither path runs Workout Sync or writes coach workbooks.

## Run a review

Use Python 3.11 or newer from this checkout. Keep exports outside Git. Use a trusted copy of each export, ideally covering all available history. Only the workbook reader needs openpyxl.

```sh
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -r requirements.txt
python3 -m cadence --apple "$HOME/Downloads/export.zip"
```

Each input is optional after the first import. To add nutrition or workouts, use the actual filenames on your Mac. For workouts, point Python at the trusted MacroFactor Workout Bridge source directory that provides `load_exercise_log_with_diagnostics`.

```sh
python3 -m cadence --nutrition "$HOME/Downloads/nutrition.xlsx"
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="../MacroFactor Workout Bridge/src" \
  python3 -m cadence --workouts "$HOME/Downloads/workouts.csv"
python3 -m cadence
```

## Where reviews live

- New installations use `~/Library/Application Support/Cadence`. Open `Cadence.html` locally or use `Cadence.json` in the native app.
- If `~/Library/Application Support/Saturday/history.sqlite` exists and there is no Cadence database, Cadence reuses the original folder and writes both new reports there. The old `Saturday.html` and `Saturday.json` stay untouched. The earlier `python3 -m saturday` command still works.
- If both databases exist, Cadence uses `~/Library/Application Support/Cadence/history.sqlite`. The histories stay separate.

The database and reports contain personal records. Account permissions protect these files without application-level encryption. Keep the folder private and outside cloud sync.

## Review dates

The default window ends on the most recent Saturday, including today if Saturday. Pass `--ending YYYY-MM-DD` with an earlier Saturday to inspect a specific period. Cadence refreshes both reports each time.

An unchanged sync keeps the current revision. Before sending a cached summary to your iPhone, Cadence checks its SHA-256 digest against the one saved in the active database. If the summary was edited or replaced, or an older database has no digest yet, Cadence rebuilds the review from that database. Missing, outdated or earlier reports also trigger a rebuild through the latest Saturday.

Save any past review you want to keep in a separate private location. Quit Cadence on the Mac before making a backup or running a manual import to avoid overlapping updates. Reopen it afterward to resume sync.

## Export checklist

| File | What Cadence uses |
| --- | --- |
| [Apple Health export](https://support.apple.com/guide/iphone/iph5ede58c3d/ios) | In Health on iPhone, choose Summary → profile → Export All Health Data. Transfer the ZIP to the Mac. The reader streams the single `export.xml` without extracting the archive. Raw XML also works. |
| MacroFactor nutrition XLSX | Use the all-time workbook with separate daily sheets, or Quick Export plus Food Log. Cadence ignores workouts in the workbook and uses the separate validated CSV for sets. |
| MacroFactor Workouts granular CSV | Export all time in pounds. Keep exercise base weight, reps, set type and reps in reserve (RIR). Bridge validates the CSV. Cadence joins base weight by row and preserves repeated sets. |

Apple Health coverage includes supported weight, body fat, waist, food energy and macros, walking and running distance, steps, active and basal energy, resting heart rate, SDNN heart rate variability, VO₂ max, asleep intervals, running and soccer duration, and running distance when recorded as a workout total. Distance for walking and running combined cannot establish running pace. Values depend on what contributing apps actually shared. Review units, sources and gaps before interpreting a change.

### Reading the all-time workbook

Cadence reads daily totals from Calories & Macros, Scale Weight, Steps and Expenditure. It also reads fiber from Micronutrients and waist from Body Metrics. The bare Expenditure column on the dedicated sheet is treated as estimated kcal per day. Scale body fat is an estimate in percentage points. Apple Health fractions tagged with the percent unit are converted to percentage points.

Calories & Macros selects the daily layout even when older sheets are present. Otherwise Quick Export or Food Log selects the older layout. A workbook with only supported daily sheets also works. Cadence never adds the two layouts together. In daily sheets it keeps the first valid value per date and metric and counts repeated cells. Entirely blank or all-zero macro totals are ambiguous and excluded. A zero alongside other positive macros is retained.

### Reading the coverage table

The displayed source supplies the entire card. Compare the other rows to see where devices disagree. A day with a record can still have incomplete wear time or food logging. A gap means the source had no usable observation on that date. For activities like soccer, the averages describe participating days only. Step totals from a single device or app can differ from another app’s combined totals.

Apple Health can include a food record on its own and again inside a correlation. Only top-level records are read. The repeat count describes duplicate identities among those records, not nested entries or cross-source overlap. Reports created with an earlier reader can be rebuilt from all original files in a fresh local database if needed.

## What happens on import

- Each manual input family has one current snapshot. A matching SHA-256 digest leaves it unchanged. A changed file replaces that family's entire snapshot, including corrections and deletions. **A shorter export removes older observations from that snapshot.** Omitted families stay in place. Keep the originals to rebuild. A failed parse or empty import rolls back the supplied batch.
- HealthKit changes are separate from full imports. For each metric, source name and day with live samples, the live records take precedence over XML. A day remains covered even after deletion of its final live sample. Matching UUIDs also suppress stale XML rows after a move or deletion. Other XML days stay available. Keep the original exports for older dates and additional metrics.
- SQLite stores the file hash and import time, source names, original units, normalized values and available record identifiers. Apple XML timestamps retain their original offsets and named time zone when available. HealthKit uses sample time zone metadata or the phone’s current zone. Workbook totals and workouts use source calendar dates without an inferred time zone.
- Within an Apple source and metric, repeated sync IDs or UUIDs count once. Without an ID the reader compares start, end, normalized value and unit. Conflicting values under one ID withhold the affected day. Without identifiers, identical events cannot be distinguished from duplicates. Different apps are never added together. The source name may represent multiple devices.
- For each source, sum daily intake and activity, average repeated measurements, and merge overlapping intervals of sleep ending on the same date. This is sleep by interval end date, not a reconstruction of whole nights. Other samples use the start date. Withhold ambiguous overlapping movement, energy and workout intervals. Distinct Food Log rows count as individual items. For repeated Quick Export cells on a date, the last valid entry wins. Check the report for skipped records and unsupported units.
- The report selects one source per metric. Prefer a comparable series, then more weeks in the less-covered half, then more usable days, then Apple Health and finally a series with live data in this period. Missing days remain unknown. A weekly average or half-period average gives each logged day equal weight. The provisional minimum for comparison is data in three of six weeks in each half. Below that threshold show the latest logged week as a snapshot. Inspect day counts even when this threshold is met.

## Weekly workout bests

The native summary includes new highs for the final completed Sunday through Saturday. For each exercise, base weight, rep count and reported reps in reserve, Cadence compares the heaviest qualifying set that week with the heaviest one on **any earlier imported day before Sunday**. It uses standard sets with positive load and reps and nonnegative reported effort. Missing base weights match only each other. Missing effort cannot support a best, even in All.

A first observation, a tie at two decimal places in pounds or a record after the report date cannot produce a best. Repeated sets on one day contribute one date. Equal highs use the first date that load appeared on each side. Correcting or replacing an export can change these results. This comparison applies only to the history available on the Mac.

Earlier summaries open without bests. Regenerate the report or let the next paired update refresh it to add this evidence. The HTML review keeps its existing format.

## Check the result

1. Run `python3 -m unittest discover -v` with the trusted Bridge source path on `PYTHONPATH` for full synthetic coverage.
2. Compare a few source dates, units and values to the weekly evidence. Check date ranges and withheld days in Coverage. Repeat the same import and verify totals stay fixed.
3. For strength, compare the first and last 42 days of the Sunday–Saturday window. Match exercise, logged base weight, reps and RIR. Use standard sets with positive logged load and reps. Missing base weights match only other missing bases. Choose the combination with the most dates on the thinner side, then most total dates, higher reps and lower RIR. Compare medians of the daily heaviest matching loads. Flag single-date evidence. Multiple sessions on one date count once.
4. Coach weeks remain Monday–Sunday. Neither a Saturday export nor an empty date proves attendance. The [design brief](Design.md) describes later dashboard work.
