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

- [ ] Reproduce a matching archive followed by a conflicting archive in tests/test_bridge_sync.py. Preserve the manual date and allow Bridge to correct its own imports as documented in [History](History.md#workout-bridge-archives).
- [ ] Run the targeted sync tests and strict verifier. Recheck the Mac bundle and paired sync with synthetic inputs, then renew CI and review on the updated head.

## Verification and release checks

The integrated rehearsal passed 86 Python tests with the pinned parser. The macOS Release and iOS Simulator Debug builds, dashboard, health sync, Workout Bridge, export guards and paired sync checks passed on the same native inputs.

Use the pull request to track CI Verify and independent review for the current head. Before merge, complete the [Mac export checks](Dashboard.md#export-workouts-from-the-mac) and relevant [paired device checks](HealthSync.md). Synthetic data and navigation preview cannot establish live export accuracy or device delivery. Leave scheduled exports off unless explicitly enabled by the user.

## Open questions
- None.
