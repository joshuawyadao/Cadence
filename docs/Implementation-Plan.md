# Plan

Verify the Workout Bridge feature against the reviewed Cadence tooling and document the new ingestion, scheduling and privacy boundaries.

## Scope
- In: Compatibility with the verification PR, architecture, status, decisions, synthetic regression checks, native builds and independent review.
- Out: Live exports, personal records, changing schedules or permissions, deployment and merging this feature.

## Action items
- [x] Confirm the Workout Bridge branch and base, preserve the earlier navigation record and check for overlapping changes.
- [ ] Integrate the reviewed verification tooling and preserve the current README, feature changes and test intent.
- [ ] Align docs/Architecture.md, docs/Status.md and docs/Decisions.md with the bundled parser, export controls, pairing and recovery.
- [ ] Verify the CLI, parser parity and synthetic import tests against the pinned parser. Cover retry after a manifest was published but the review refresh failed.
- [ ] Run relevant native checks and Mac and simulator builds in isolation. Separate manual checks from synthetic results.
- [ ] Check links, privacy and the complete diff. Publish for code review, verify CI and record outstanding release checks.

## Open questions
- None.
