# Plan

Show how current each source is in the Mac and iPhone dashboards, with clear steps to address delays while preserving offline reviews.

## Scope
- In: Apple Health, MacroFactor nutrition and workouts, optional version 1 summary metadata, device sync issues, synthetic checks and user guidance.
- Out: Changing schedules, permissions, workbook contents, pairing, personal data, notification delivery or the live export. The [Workout Bridge checks](Dashboard.md#export-workouts-from-the-mac) still need an unlocked Mac.

## Action items
- [x] Confirm import, record and device sync semantics against the [architecture](Architecture.md) and [history](History.md) guides.
- [x] Add privacy-limited source dates to the native review and refresh older cached summaries on the next exchange.
- [x] Test latest records, deletions, repeated syncs, older reviews and source isolation in the Python suite.
- [x] Add a shared, calendar-based status model for current, overdue, empty, unknown and failed sources.
- [x] Surface a compact dashboard summary and accessible per-source details with recovery actions and saved-review context.
- [x] Test native date boundaries, sync failure and recovery, and narrow and wide layouts with invented data.
- [x] Update the README, dashboard, sync, architecture, design and status guides with behavior and remaining device checks.
- [x] Run strict Python verification, dashboard, paired sync and Bridge checks, then build for Mac and iPhone Simulator in isolation.

The combined branch passed 99 strict Python tests, the dashboard and Bridge checks, paired and one-time sync tests, and MacroFactor navigation guards. The isolated Mac Release build passed signature verification and the iOS Simulator target built. The previews use invented data. Verify real source dates and recovery on paired devices and run the signed-in export on an unlocked Mac before relying on scheduled exports.

## Open questions
- None.
