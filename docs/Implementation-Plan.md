# Plan

Automate the remaining Phase 4 recap checks on [PR #6](https://github.com/joshuawyadao/Cadence/pull/6) with synthetic history, an offscreen Mac harness and an isolated iPhone simulator.

## Scope
- In: Reusable recap, accessibility, layout and offline delivery checks, focused fixes for reproduced failures, and verification guidance.
- Out: Personal data, signed-in exports, foreground interaction, shared simulators, live devices, changing merge rules and merging the PR.

## Action items
- [x] Map the [dashboard](Dashboard.md#verification) and [sync](HealthSync.md#verify) checklists to the existing synthetic tests.
- [ ] Share deterministic summaries between native checks and preserve older files, invalid dates and duplicate best regressions.
- [ ] Exercise the paired phone cache with weekly evidence and verify that an invalid update preserves the last good review.
- [ ] Exercise saved pin changes, markers, dated evidence, streak disclosure and bests across ranges using the production views.
- [ ] Check native accessibility output and larger text on an isolated simulator and run Mac checks without activating a window.
- [ ] Run strict Python verification, the applicable native suites and both builds. Record what still needs a real device.
- [ ] Update the dashboard, pairing and contribution guides with reproducible commands and check the diff before pushing.

## Open questions
- None.
