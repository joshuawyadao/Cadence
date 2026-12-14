![A golden sunrise over layers of blue mountains](docs/sunrise.svg)

# Saturday

**Am I getting stronger, leaner, fitter and recovering better?**

Saturday is a planned local-first dashboard for Mac and iPhone. It brings twelve weeks of training, nutrition, activity and recovery into one weekly check-in. The goal is to see what changed, how much evidence supports it and what to discuss with a coach.

**Phase 1** · The [local history tool](docs/History.md) reads Apple Health and MacroFactor exports into SQLite and creates a private offline HTML review. Native apps and live HealthKit collection are planned.

## The weekly review

Start with weight, steps, calorie intake and protein. Compare the most recent six weeks with the previous six, then inspect the dates and logging gaps behind each average. The strength section compares loads at matched reps and effort.

The [design brief](docs/Design.md) covers the comparison rules, accessible muscle map and how Saturday will work alongside the independent MacroFactor Workout Bridge.

## Roadmap

| Phase | What it will deliver |
| --- | --- |
| 1 · Historical data | Read local Apple Health and MacroFactor exports on Mac, identify gaps and duplicates, and verify a 12-week comparison. |
| 2 · Dashboard | Explore trends and matched lifts in light and dark layouts on Mac and iPhone. |
| 3 · Automation | Add permissioned health updates, sync checks and retries while keeping manual imports and coach review available. |
| 4 · Insights | Put weekly changes in context with training milestones and related trends. |
| 5 · Reviews | Look back over months, quarters, half-years and years. |

## Public project, private records

Keep personal exports, databases, reports, screenshots and coach workbooks on your own devices, outside this checkout. Use only synthetic examples in contributions, issues and pull requests.

[Contributing](CONTRIBUTING.md) · [Report a vulnerability privately](SECURITY.md)
