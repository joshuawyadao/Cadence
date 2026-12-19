# Plan

Verify the Workout Bridge feature against the reviewed Cadence tooling and document the new ingestion, scheduling and privacy boundaries.

## Scope
- In: Compatibility with the verification PR, architecture, status, decisions, synthetic regression checks, native builds and independent review.
- Out: Live exports, personal records, changing schedules or permissions, deployment and merging this feature.

## Action items
- [x] Confirm the Workout Bridge branch and base, preserve the earlier navigation record and check for overlapping changes.
- [x] Integrate the reviewed verification tooling and preserve the current README, feature changes and test intent.
- [x] Align docs/Architecture.md, docs/Status.md and docs/Decisions.md with the bundled parser, export controls, pairing and recovery.
- [x] Verify the CLI, parser parity and synthetic import tests against the pinned parser. Cover retry after a manifest was published but the review refresh failed.
- [x] Run relevant native checks and Mac and simulator builds in isolation. Separate manual checks from synthetic results.
- [x] Check links, privacy and the complete diff. Document the remaining release checks.
- [x] Reproduce a matching archive followed by a conflicting archive in tests/test_bridge_sync.py. Preserve the manual date and allow Bridge to correct its own imports as documented in [History](History.md#workout-bridge-archives).
- [x] Run the targeted sync tests and recheck the signed Mac bundle and paired sync with synthetic inputs.

## Verification and release checks

The integrated rehearsal passed 86 Python tests with the pinned parser. The macOS Release and iOS Simulator Debug builds, dashboard, health sync, Workout Bridge, export guards and paired sync checks passed. A subsequent regression test reproduced an overwrite of a manual date. The fix preserves that date through later conflicting imports. The Mac build and synthetic paired checks were repeated with the corrected importer.

Run the strict verifier with the new regression test and use the pull request to track CI Verify and independent review for the current head. Before merge, complete the [Mac export checks](Dashboard.md#export-workouts-from-the-mac) and relevant [paired device checks](HealthSync.md). Synthetic data and navigation preview cannot establish live export accuracy or device delivery. Leave scheduled exports off unless explicitly enabled by the user.

## More menu navigation follow-up

Fix the Mac sidebar transition when the More menu includes a Dashboard settings row. Keep navigation preview read-only and leave export, sync, permissions and scheduling behavior unchanged.

- [x] Reproduce the rejected settings menu in the export guard tests.
- [x] Recognize the complete settings menu and reject ambiguous labels, extra scroll areas and interruptions. Cover restored destinations and the next navigation step.
- [x] Check the native export guards and Workout Bridge paths, including preview side effects. Build and verify the signed Mac app.
- [x] Document the supported layout and manual fallback in the [dashboard guide](Dashboard.md#export-workouts-from-the-mac).

The original guard rejected the complete settings menu in a synthetic replay. Both native checks and the signed Mac Release build passed with the fix. The regression cases also cover hidden controls, dialogs and overlapping export actions.

Track the remaining release evidence on the pull request. Repeat CI and independent review on the pushed revision. With Workouts on Dashboard, choose **Open export screen** and verify that Cadence reaches the workout log without starting a download or changing the range.

## Recover interrupted workout archive publication

Close the gap between linking a validated Mac export and publishing its Bridge manifest. Keep both files write-once. Limit this change to the importer, synthetic tests and [archive guide](History.md#workout-bridge-archives).

- [x] Reproduce interruption between links and retry the same export in `tests/test_workout_export.py`.
- [x] Reuse only a regular file matching the validated size and full SHA-256 digest. Reject symlinks and conflicts. Keep an existing file intact if manifest publication fails again.
- [x] Verify a single readable manifest, history counts, subsequent retry and cleanup. Check the bundled Mac importer, related native paths, strict suite and documentation.
- [x] Document recovery and identify the checks to record on the pull request. Keep the live Dashboard preview and merge decision separate.

A forced exit after the archive link reproduced the interrupted state in the signed Mac bundle with synthetic CSV and XLSX inputs. Two retries reused the same file, published one manifest accepted by Bridge and counted the set once. Record the strict suite, hosted checks and fresh review against the pushed revision.

## Diagnose All Time workout exports

Identify what prevents a full workout log from passing validation. Keep the previous archive recovery work intact.

### Scope
- In: The Mac workout handoff, relevant synthetic tests and the [archive guide](History.md#workout-bridge-archives).
- Out: Changes to saved data, permissions, scheduling, the workbook and the independent Bridge parser.

### Action items
- [x] Reproduce the rejection privately with synthetic data and no access to personal storage. Report only diagnostic categories.
- [x] Isolate the cause in an invented fixture in `tests/test_workout_export.py` and reproduce the failure.
- [x] Correct the handoff while preserving unit, date, completeness, archive and duplicate checks.
- [x] Check neighboring failure cases and verify the review totals using synthetic inputs.
- [x] Update the archive guide and any affected [setup instructions](Dashboard.md#export-workouts-from-the-mac).
- [x] Run the focused Python tests, repository verification and Mac build. Check the bundled importer without publishing personal data.

The original Mac bundle rejected a synthetic two-row log with a timed hold and a completed lift. The updated bundle accepted the same log, preserved both rows and counted only the lift. Empty and malformed measurements still failed before publication. The strict suite passed 93 tests with no skips. The native export guards, Workout Bridge and synthetic paired sync passed. The Mac Release signature and bundled parser were verified.

A fresh All Time export from the signed-in app remains a manual check on an unlocked Mac. Confirm the latest completed workout before enabling weekly automation.

## Open questions
- None.
