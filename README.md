![A golden sunrise over layers of blue mountains](docs/sunrise.svg)

# Saturday

**Am I getting stronger, leaner, fitter and recovering better?**

Saturday is a local-first dashboard for Mac and iPhone. It brings training, nutrition, activity and recovery into one weekly check-in. The goal is to see what changed, how much evidence supports it and what to discuss with a coach.

**Phase 3A and 3B** · [Pair your iPhone and Mac once](docs/HealthSync.md) to sync Apple Health automatically. Your iPhone reads weight, steps, sleep and resting heart rate. The Mac updates your history and sends the weekly review back to your phone. Keep Saturday running on an awake Mac on the same local network. The [SwiftUI dashboard](docs/Dashboard.md), [manual imports](docs/History.md) and offline HTML review also work independently of sync.

## The weekly review

The app starts with weight, steps, sleep and resting heart rate. Choose **Customize** to pin different measures, change their order or set personal targets. Each chart keeps its color. Select the status below it to set a minimum, maximum or range for the displayed average.

Open the weekly takeaway to inspect its dates and source. The cards compare the most recent six weeks with the previous six by default.

Mark a cut or deload on the charts with **Week markers**. Expand **Activity, nutrition & recovery** for estimated expenditure, calories, protein and other available measures. The strength section compares loads at matched reps and effort.

Explore 4, 12 or 26 weeks, or the full training history. Choose a muscle on the front or back map, or from the equivalent list, to inspect matching sessions. The [design brief](docs/Design.md) explains how Saturday works alongside the independent MacroFactor Workout Bridge.

## Roadmap

| Phase | What it will deliver |
| --- | --- |
| 1 · Historical data | Read local Apple Health and MacroFactor exports on Mac, identify gaps and duplicates, and verify a 12-week comparison. |
| 2 · Dashboard | Explore trends and matched lifts in light and dark layouts on Mac and iPhone. |
| 3 · Automation | Paired HealthKit updates, foreground retries and offline iPhone reviews are available. Workout automation, scheduling and stale-data warnings are planned. |
| 4 · Insights | Put weekly changes in context with training milestones and related trends. |
| 5 · Reviews | Look back over months, quarters, half-years and years. |

## Public project, private records

Keep personal exports, databases, reports, screenshots and coach workbooks on your own devices, outside this checkout. Use only synthetic examples in contributions, issues and pull requests.

[Contributing](CONTRIBUTING.md) · [Report a vulnerability privately](SECURITY.md)
