# Plan

Automate the remaining Phase 4 recap checks on [PR #6](https://github.com/joshuawyadao/Cadence/pull/6) with synthetic history, an offscreen Mac harness and an isolated iPhone simulator.

## Scope
- In: Reusable recap, accessibility, layout and offline delivery checks, focused fixes for reproduced failures, and verification guidance.
- Out: Personal data, signed-in exports, foreground interaction, shared simulators, live devices, changing merge rules and merging the PR.

## Action items
- [x] Map the [dashboard](Dashboard.md#verification) and [sync](HealthSync.md#verify) checklists to the existing synthetic tests.
- [x] Share deterministic summaries between native checks and preserve older files, invalid dates and duplicate best regressions.
- [x] Cover Saturday completion and corrected workout evidence on an unchanged phone revision with the Python CI suite.
- [x] Exercise the paired phone cache with weekly evidence and verify that an invalid update preserves the last good review.
- [x] Exercise saved pin changes, markers, dated evidence, streak disclosure and bests across ranges using the production views.
- [x] Check native accessibility output and larger text on an isolated simulator and run Mac checks without activating a window.
- [x] Run strict Python verification, the applicable native suites and both builds. Record what still needs a real device.
- [x] Configure the Mac, simulator and paired recap tests on pull requests and main with a standard GitHub-hosted macOS runner. Keep CI Verify and merge rules unchanged.
- [x] Update the dashboard, pairing, status and contribution guides with reproducible commands and check the diff before pushing.

Local verification covered 108 strict Python tests, Mac dashboard and workout checks, both sync paths, the isolated simulator with offline relaunch, the Mac Release signature and an iOS Simulator build. See [dashboard verification](Dashboard.md#verification) for the physical checks and the PR for hosted results.

## Open questions
- None.
