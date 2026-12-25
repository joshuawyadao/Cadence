# Project status

Responsible role — project maintainers · Last reviewed — December 25, 2026

The [README roadmap](../README.md#roadmap) is the source for phase boundaries. This page describes the current public implementation and its verification limits. Review the linked guides and current code before treating an item as complete in a later release.

## Maintenance

Feature work is paused after [Phase 5](../README.md#roadmap). Keep the weekly check-in working, including existing local sync, Saturday exports, trends and offline reviews. Prioritize reproducible bugs, data accuracy, privacy, compatibility and recovery. Preserve the existing [release checks](Decisions.md#release-ready-main) for fixes.

Automatic nutrition imports and configurable schedules are deferred. Revisit features only when repeated use reveals a specific manual task, a decision the review cannot support or a gap in accuracy or reliability.

## Available in this revision

- Local historical imports, a private SQLite history, and offline JSON and HTML reviews. The [history guide](History.md) explains supported fields and where coverage can be incomplete.
- Mac and iPhone dashboards with health cards, targets, week markers and a strength map and list. Each device remembers the selected range and expanded dashboard sections. The [weekly recap](Dashboard.md#weekly-recap) shows a four-pin snapshot, related changes, training streaks and new logged bests when the evidence supports them. The [dashboard guide](Dashboard.md) explains comparisons and native builds.
- [Calendar reviews](Dashboard.md#calendar-reviews) for months, quarters, half-years and years on Mac and iPhone and in the offline HTML report. The archive includes logged-day averages, training dates and matched lifts. Older summaries still open without it.
- One-time pairing for local HealthKit changes and an offline iPhone review. The [pairing guide](HealthSync.md) explains awake Mac requirements, retries, recovery, and physical device verification.
- On Mac, [connect verified Workout Bridge archives](Dashboard.md#connect-workout-bridge), preview the export screen, run a test export and optionally enable Saturday exports with [automatic catch-up](Dashboard.md#automatic-catch-up) after unlocking or reopening Cadence. The next successful paired sync can deliver the new weekly review to the iPhone.
- [Source dates and sync warnings](Dashboard.md#data-sources) in the Mac and iPhone dashboard, including offline record ages, the result of a paired Health update and device-specific recovery guidance.
- Synthetic Python and Swift checks. [CI Verify](../CONTRIBUTING.md#reproduce-ci-verify) runs the strict Python suite with a pinned public workout parser on pushes and pull requests. [Native recap](../CONTRIBUTING.md#work-with-synthetic-data) checks the Mac dashboard, paired cache and isolated iPhone simulator on pull requests and pushes to main.

## Reliability checks

The December 23 check of [Phase 5](https://github.com/joshuawyadao/Cadence/commit/c8bd37bf668e833e7363e04a80a0ab6405c43a54) passed all 119 Python tests with the pinned parser. The Swift checks passed for paired sync, one-time transfer, Workout Bridge, export guards, the offscreen Mac dashboard and the isolated iPhone simulator. See [Contributing](../CONTRIBUTING.md#work-with-synthetic-data) to repeat them.

The December 25 check of the weekly snapshot, paired sync results and saved dashboard settings passed all 119 Python tests, the offscreen Mac dashboard, isolated iPhone relaunch, paired sync, one-time transfer and Workout Bridge checks. Release builds passed for Mac and iOS Simulator. These checks used synthetic data.

The following live checks remain open.

- **HealthKit background delivery.** Confirm the Mac receives a new change while Cadence stays in the background on a physical iPhone. Follow the [background check](HealthSync.md#verify-background-delivery). [Phase 5 offline verification](https://github.com/joshuawyadao/Cadence/pull/7) used a synthetic update.
- **Saturday export.** Leave the Mac locked across Saturday at 8 AM local time. Confirm one export after unlock, then check the paired review. Follow the [Saturday check](Dashboard.md#verify-a-saturday-export). The [earlier live check](https://github.com/joshuawyadao/Cadence/pull/5) used a simulated Saturday clock.

Report only the outcome and any limits. Keep records, logs and device details private. Real coverage varies by source and day. Use the [history checks](History.md#check-the-result) before interpreting a review.

Main is ready for a release decision only after the intended changes have passed CI Verify, received review, and had relevant device and privacy checks recorded. A roadmap entry or a passing automated check alone does not make that claim.
