# Architecture

Responsible role — application maintainers · Last reviewed — December 18, 2026

Cadence has a local Python history engine and a shared SwiftUI dashboard for Mac and iPhone. The [README](../README.md) gives the product view. The [design brief](Design.md) explains the user-facing rules.

## Data flow

```mermaid
flowchart LR
  Exports[Local exports] --> Import[Python readers and import]
  Health[HealthKit on iPhone] --> Pair[Paired local transfer]
  Pair --> Store[Mac SQLite history]
  Import --> Store
  Store --> Engine[Mac history engine]
  Engine --> Summary[Cadence JSON]
  Engine --> Report[Offline HTML review]
  Summary --> Apps[Mac and iPhone dashboards]
```

The `cadence` package reads Apple Health XML, nutrition workbooks, and validated workout CSV data. `cadence/__main__.py` coordinates manual imports and report generation. `cadence/store.py` stores source snapshots and normalized observations in SQLite. `cadence/review.py` builds date ranges and evidence. `cadence/dashboard.py` produces the versioned summary that the apps read. `cadence/render.py` creates the offline HTML review. The [history guide](History.md#what-happens-on-import) is the contract for replacement imports, duplicate handling, source selection, missing days, and comparison thresholds.

The workout path uses the independent Bridge parser via a trusted `PYTHONPATH`. `cadence/strength.py` joins the original CSV base weight to validated sets and compares matched lifts. The parser is pinned for [CI Verify](../CONTRIBUTING.md#reproduce-ci-verify). Cadence does not write a coach workbook. The [design brief](Design.md#bridge-and-later-phases) describes the longer workout automation boundary.

The iPhone reads supported HealthKit measures. `Dashboard/PhoneSync.swift` manages foreground and background retry, while `Dashboard/HealthSync.swift` prepares changes. The paired local transport crosses to `Dashboard/MacSync.swift` and `Dashboard/HistoryEngine.swift`, which invokes the bundled Python engine through `cadence/app_sync.py`. The Mac applies changes, regenerates its review, and sends a verified summary back to the phone for offline use. See the [pairing guide](HealthSync.md) for discovery, security, timing, and recovery behavior.

`Dashboard/History.swift` decodes and validates summaries before `Dashboard/DashboardView.swift` displays them. Native card settings, targets, and week markers are local preferences described in the [dashboard guide](Dashboard.md). A manually opened summary can be shown without replacing the paired review. The prior Saturday database and summary formats remain part of the upgrade path.

## Weekly insights

The Mac calculates [weekly workout bests](History.md#weekly-workout-bests) in `cadence/strength.py` once per summary. The optional version 1 `weekly_bests` array carries exercise, base, reps, effort, previous and new loads and dates, plus the number of earlier matching dates. It omits workout names, source rows and file paths. An unchanged paired exchange regenerates a verified cache that predates this array.

[History.swift](../Dashboard/History.swift) validates bests against the full history and checks that overlapping weeks in new summaries agree on training counts. [WeeklyTakeaway.swift](../Dashboard/WeeklyTakeaway.swift) selects changes from the selected period and counts streaks from All. [WeeklyRecapSheet.swift](../Dashboard/WeeklyRecapSheet.swift) presents the evidence with local week markers. No new database tables, network requests or synced preferences are needed.

## Trust boundaries

Source exports and generated history stay outside the repository. The Mac owns SQLite and report generation. The iPhone owns HealthKit access and its saved review. The paired transfer is local and encrypted. Review JSON contains personal data and must never become a test fixture or pull request artifact. Use synthetic fixtures and the checks in [Contributing](../CONTRIBUTING.md). See [decisions](Decisions.md) for the privacy rule governing the optional verifier summary.
