# Plan

Simplify MacroFactor setup in Phase 3C.2.1 with a suggested Workout Bridge folder and one Mac sheet for connecting, testing and choosing Saturday exports.

## Scope
- In: Local workspace discovery, permission status, a guided test, history-only connections, recovery and the current connection and schedule.
- Out: Changing Bridge or iPhone code, scanning the Mac, changing permissions or schedules automatically, running a live account export or modifying personal history during development.

## Action items
- [x] Confirm Cadence and Bridge preference precedence, archive validation, scheduling guards and existing Mac entry points.
- [x] Suggest a single managed Bridge workspace from its saved setting or known installation locations. Stop on missing saved paths, unsafe layouts or multiple matches.
- [x] Keep suggestions separate from the connection until explicit approval. Reuse verification for both Connect & Test Sync and history-only connections, and preserve existing schedules.
- [x] Combine the setup checklist, manual choice, actionable recovery, latest workout, verified history and optional Saturday exports in one Mac sheet.
- [x] Exercise discovery, relaunch, no implicit imports, permissions, failed and empty archives, retry, disconnect and schedule isolation in synthetic Swift tests.
- [x] Update README.md, CONTRIBUTING.md and docs/Dashboard.md, docs/Design.md and docs/History.md for discovery, opt-in actions and troubleshooting.
- [x] Run sh tests/check_workout_bridge.sh and sh tests/check_macrofactor_export.sh, inspect layouts, run tools.verify, build and verify the signed Mac app and check the Git diff.

## Verification
- The Mac lookup matched the existing workspace through a moved parent directory. Discovery checked directory markers only. No live export, permission change, history import or schedule change was made.
- The Swift setup, export guard and paired sync checks passed with synthetic data. Inspected the first-run, missing permission, manual choice, retry, archive warning and scheduled layouts. All 77 Python tests passed with the pinned Bridge parser.
- The signed macOS Release build, bundled archive reader comparison and Git whitespace checks passed. Workouts still requires a manual More selection when its sidebar does not expose a label.

## Open questions
- None
