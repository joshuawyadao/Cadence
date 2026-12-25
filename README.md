![Cadence — See the rhythm in your routine.](docs/sunrise.svg)

# Cadence

**See the rhythm in your routine.**

Cadence brings training, nutrition, activity and recovery into a private weekly check-in on Mac and iPhone. Follow your trends, see which days support a comparison and decide what to discuss with a coach.

[Pair your iPhone and Mac once](docs/HealthSync.md) to sync Apple Health automatically. Your iPhone reads weight, steps, sleep and resting heart rate. The Mac updates your history and sends the weekly review back to your phone. Keep Cadence running on an awake Mac on the same local network.

On Mac, open **MacroFactor** to [connect a MacroFactor Workout Bridge workspace](docs/Dashboard.md#connect-workout-bridge) and bring validated workout history into the same review. You can preview the export range, run a test and then opt in to Saturday exports at 8 AM. If your Mac is locked or asleep, Cadence [catches up once after you unlock it](docs/Dashboard.md#automatic-catch-up). Your paired iPhone receives the updated review on its next sync.

## Get started

- Open [Cadence.xcodeproj](Cadence.xcodeproj) and follow the [dashboard guide](docs/Dashboard.md) to build the apps.
- Use the [history guide](docs/History.md) to import files, read the offline HTML review or run `python3 -m cadence`.
- **Upgrading from Saturday?** Keep your signing identity and existing database. Cadence reads the previous summary and writes new `Cadence.json` and `Cadence.html` reports alongside the database.

## The weekly review

The app starts with weight, steps, sleep and resting heart rate. Choose **Customize** to pin different measures, change their order or set personal targets. Each chart keeps its color. Select the status below it to set a minimum, maximum or range for the displayed average.

Expand [**Data sources**](docs/Dashboard.md#data-sources) below the header to see the latest records, import times, sync warnings and whether the last paired sync received changes from Apple Health. The weekly charts still end on Saturday.

Open the [**Weekly recap**](docs/Dashboard.md#weekly-recap) to compare all four pinned averages with the week before. Check the logged days, related changes, training streaks and new bests in your imported workouts. The cards compare the most recent six weeks with the previous six by default.

Mark a cut or deload on the charts with **Week markers**. Expand **Activity, nutrition & recovery** for estimated expenditure, calories, protein and other available measures. The strength section compares loads at matched reps and effort.

Explore 4, 12 or 26 weeks, or the full training history. Each device remembers your range and which dashboard sections you left open. Choose a muscle on the front or back map, or from the equivalent list, to inspect matching sessions. The [design brief](docs/Design.md) explains how Cadence works alongside the independent MacroFactor Workout Bridge.

## Calendar reviews

Open [**Calendar reviews**](docs/Dashboard.md#calendar-reviews) below **Data sources** to revisit a month, quarter, half-year or year. Check which days support an average, compare the two halves of a finished period and review matched lifts. In-progress periods show a snapshot through the review Saturday. The same archive is available offline on a paired iPhone and at the end of `Cadence.html`.

## Roadmap

**Feature development is paused after Phase 5.** Weekly updates, trends and calendar reviews continue as configured. [Maintenance](docs/Status.md#maintenance) focuses on keeping those workflows reliable and private.

| Phase | Available today |
| --- | --- |
| 1 · Historical data | Read local Apple Health and MacroFactor exports on Mac, identify gaps and duplicates, and verify a 12-week comparison. |
| 2 · Dashboard | Explore trends and matched lifts in light and dark layouts on Mac and iPhone. |
| 3 · Automation | Paired HealthKit updates, offline iPhone reviews and validated Workout Bridge archives are available. The Mac can export workouts on demand or on an opt-in Saturday schedule with automatic catch-up. The dashboard flags old records and sync problems. Nutrition uses [manual workbook imports](docs/History.md#run-a-review). |
| 4 · Insights | Put weekly changes in context with training milestones and related trends. |
| 5 · Reviews | Browse calendar months, quarters, half-years and years on Mac, iPhone and in the offline report. |

## Public project, private records

Keep personal exports, databases, reports, screenshots and coach workbooks on your own devices, outside this checkout. Use only synthetic examples in contributions, issues and pull requests.

[Contributing](CONTRIBUTING.md) · [Report a vulnerability privately](SECURITY.md)

## Project docs

Start with [current capabilities and limits](docs/Status.md), then follow the [architecture](docs/Architecture.md), [design brief](docs/Design.md) and [engineering decisions](docs/Decisions.md). Contributors using coding agents can find the project workflow in [AGENTS.md](AGENTS.md).

## Verification summary

Follow [Reproduce CI Verify](CONTRIBUTING.md#reproduce-ci-verify) for Python 3.11, dependencies and the pinned parser. Keep the usual command for detailed diagnostics. To get only counts from a single run, use the same environment with this flag.

```sh
PYTHONPATH="../MacroFactor-Workout-Bridge/src" python3 -B -m tools.verify --summary-json
```

Version 1 reports `tests_run`, `failures` (including unexpected successes), `errors` and `skipped` (skipped tests plus expected failures). Expected failures are incomplete because they do not establish a passing assertion. The `outcome` is `failed` for any failure or error, then `incomplete` for skips, expected failures or zero tests, otherwise `passed`. Only a pass exits with zero. A setup error can precede the first test, and subtests can produce multiple findings per test. Treat missing output or a contradictory exit code as unverified. See the [privacy decision](docs/Decisions.md#counts-only-verification-result).
