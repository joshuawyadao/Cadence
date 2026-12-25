# Architecture

Responsible role — application maintainers · Last reviewed — December 25, 2026

Cadence has a local Python history engine and a shared SwiftUI dashboard for Mac and iPhone. The [README](../README.md) gives the product view. The [design brief](Design.md) explains the user-facing rules.

## Data flow

```mermaid
flowchart LR
  Exports[Local exports] --> Import[Python readers and import]
  Workouts[Mac workout export] --> Archive[Bridge workout archive]
  Archive --> Verify[Verify manifests and parse sets]
  Verify --> Store
  Health[HealthKit on iPhone] --> Pair[Paired local transfer]
  Pair --> Store[Mac SQLite history]
  Import --> Store
  Store --> Engine[Mac history engine]
  Engine --> Summary[Cadence JSON]
  Engine --> Report[Offline HTML review]
  Summary --> Apps[Mac and iPhone dashboards]
```

The `cadence` package reads Apple Health XML, nutrition workbooks, and validated workout CSV data. `cadence/__main__.py` coordinates manual imports and report generation. `cadence/store.py` stores source snapshots and normalized observations in SQLite. `cadence/review.py` builds date ranges and evidence. `cadence/dashboard.py` produces the versioned summary that the apps read. `cadence/render.py` creates the offline HTML review. The [history guide](History.md#what-happens-on-import) is the contract for replacement imports, duplicate handling, source selection, missing days, and comparison thresholds.

### Calendar reviews

[Calendar aggregation](../cadence/calendar_reviews.py) groups effective daily observations and distinct positive-rep workout dates at four calendar scales through the selected Saturday. It shares source-day aggregation and lift matching with weekly reviews. The [calendar rules](History.md#calendar-periods) determine which evidence qualifies. The offline report renders the same archive built for the native summary.

Version 1 adds an optional `calendar_reviews` array alongside the unchanged weekly `periods`. Each entry carries its length in months, inclusive dates, partial flag, training dates, matched lifts and selected metrics. Each measure includes a source, unit, logged dates, withheld count, overall and half-period summaries and comparison eligibility. It contains no raw sample IDs, timestamps or set rows. Paired and Bridge refreshes rebuild an earlier verified summary once even if the HealthKit revision is unchanged. SQLite, pairing and the previous Saturday file paths are unchanged.

[History.swift](../Dashboard/History.swift) validates calendar boundaries, coverage and training dates before accepting a summary. Calendar lifts are unique by exact UTF-8 exercise name and base weight. This preserves distinct spellings from the Python exporter even when Swift displays them identically. The decoder also checks that the combined half-period totals agree with the full average. A logged middle day can add a nonnegative amount that the summary does not report separately. Parsed dates are reused within one decode. [CalendarReviews.swift](../Dashboard/CalendarReviews.swift) selects dates independently of the weekly range and applies local pin order and week markers. Older summaries omit the archive and keep their weekly views.

### Source freshness

The version 1 summary includes an optional `sources` object for `apple`, `nutrition` and `workouts`. Each entry carries a nullable `latest` calendar day and `imported_at` UTC Unix timestamp in seconds. The writer uses full effective sample coverage, completed workout dates and the latest changed import per family. The paired and Bridge refresh paths rebuild earlier verified caches once. Existing files still decode without this field.

[SourceFreshness.swift](../Dashboard/SourceFreshness.swift) compares record days against the viewer’s local date, independent of the chart range. [SourceStatusView.swift](../Dashboard/SourceStatusView.swift) renders the status and routes to existing setup sheets. Device failures, Bridge checks and schedule state remain local. The panel only reads status.

### Workout Bridge on the Mac

The [history store](../cadence/store.py) binds the per-date sources in `bridge_days` to one workout snapshot in `bridge_snapshot`. Before replacing a conflicting date, the importer checks that snapshot against the current workout entry in `files` and checks the source archive is still present. Snapshot, dates and sets change in the same SQLite transaction. See [CAD-007](Decisions.md#workout-ownership-across-versions).

[Connect history only](Dashboard.md#connect-workout-bridge) reads the selected workspace. The Mac suggests folders through [discovery](../Dashboard/WorkoutDiscovery.swift) and waits for confirmation. [Archive verification](../cadence/bridge_workspace.py) checks managed paths, hashes and intake metadata. [Refresh](../cadence/bridge_sync.py) verifies the inputs again before updating local history and preserves dates outside a narrower export. The [history guide](History.md#workout-bridge-archives) explains duplicates, conflicting days and recovery.

For a [Mac export](Dashboard.md#export-workouts-from-the-mac), the [controller](../Dashboard/WorkoutBridge.swift) separates navigation preview, test export and opt-in Saturday scheduling. [Export controls](../Dashboard/MacroFactorExport.swift) target the foreground Workouts window. The [sidebar reader](../Dashboard/WorkoutSidebar.swift) can recognize an unlabeled control in memory with permission. The [publisher](../cadence/workout_export.py) validates a staged workout log before publishing its archive and then its intake manifest. A retry can reuse a verified archive if the subsequent refresh failed. Cadence leaves coach workbooks untouched.

[ExportSchedule](../Dashboard/WorkoutExport.swift) stores the optional `weeklySince` timestamp with the workspace’s existing local preferences. Each launch and periodic check compares the most recent local Saturday at 8 AM with the start time and the last attempt and success. An attempt from the start of that Saturday onward covers the week. Only the latest Saturday can be pending. Older enabled schedules establish the start on their first check, preserving a Saturday morning already in progress. Disabling clears the start time.

The controller verifies the workspace, setup, companion schedule and desktop availability before recording an automatic attempt. A locked Mac leaves the attempt untouched. The controller saves the attempt before bringing Workouts forward, so a failed run or relaunch cannot repeatedly take focus. The waiting indicator is local to the Mac and is recomputed on each check.

The Mac app bundles [an adapted parser](../cadence/_bridge/PROVENANCE.md) through [the build script](../tools/bundle_history.sh). The history importer uses that copy. [CI Verify](../CONTRIBUTING.md#reproduce-ci-verify) supplies the pinned upstream parser via `PYTHONPATH` for comparisons. See [the integration decision](Decisions.md#bundled-workout-log-parser).

### Paired updates

The Mac can refresh the paired review after a workout import even when the HealthKit revision stays unchanged. [Pairing tests](../tests/CheckPairedSync.swift) cover the offline cache and rejection of remote file requests.

The iPhone reads supported HealthKit measures. `Dashboard/PhoneSync.swift` manages foreground and background retry, while `Dashboard/HealthSync.swift` prepares changes. The paired local transport crosses to `Dashboard/MacSync.swift` and `Dashboard/HistoryEngine.swift`, which invokes the bundled Python engine through `cadence/app_sync.py`. The Mac applies changes, regenerates its review, and sends a verified summary back to the phone for offline use. See the [pairing guide](HealthSync.md) for discovery, security, timing, and recovery behavior.

Each device compares the Health revision before a paired update with the revision in the Mac’s receipt. The phone publishes its result after verifying and saving the review. A probe alone never records a sync. The result stays in memory and requires no change to the exchange, cache or database formats.

`Dashboard/History.swift` decodes and validates summaries before `Dashboard/DashboardView.swift` displays them. The selected range, dashboard expansion states, card settings, targets and week markers are local preferences described in the [dashboard guide](Dashboard.md). A manually opened summary can be shown without replacing the paired review. The prior Saturday database and summary formats remain part of the upgrade path.

## Weekly insights

The Mac calculates [weekly workout bests](History.md#weekly-workout-bests) in `cadence/strength.py` once per summary. The optional version 1 `weekly_bests` array carries exercise, base, reps, effort, previous and new loads and dates, plus the number of earlier matching dates. It omits workout names, source rows and file paths.

Both Bridge refreshes and paired exchanges rebuild a verified cache once if it lacks `weekly_bests`, `calendar_reviews` or `sources`. A later workout can advance the source date while the recap still ends on Saturday. The [Bridge sync test](../tests/test_bridge_sync.py) checks this boundary and delivery to the phone with an unchanged HealthKit revision.

[History.swift](../Dashboard/History.swift) validates bests against the full history and checks that overlapping weeks in new summaries agree on training counts. [WeeklyTakeaway.swift](../Dashboard/WeeklyTakeaway.swift) builds the snapshot from the last two weekly summaries in pin order, selects the headline independently and counts streaks from All. [WeeklyRecapSheet.swift](../Dashboard/WeeklyRecapSheet.swift) presents the evidence with local week markers. No new database tables, network requests or synced preferences are needed.

## Trust boundaries

Source exports and generated history stay outside the repository. The Mac owns SQLite and report generation. The iPhone owns HealthKit access and its saved review. The paired transfer is local and encrypted. Review JSON contains personal data and must never become a test fixture or pull request artifact. Use synthetic fixtures and the checks in [Contributing](../CONTRIBUTING.md). See [decisions](Decisions.md) for the privacy rule governing the optional verifier summary.
