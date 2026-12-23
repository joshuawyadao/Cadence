# Plan

Check Phase 5 sync and export reliability, record the evidence and pause feature development while weekly reviews continue.

## Scope
- In: Existing background HealthKit delivery, Saturday workout catch-up, paired reviews and maintenance guidance.
- Out: New features, schedule changes, health data in the repository and changes to coach workbooks.

## Action items
- [x] Confirm the merged Phase 5 base, installed build and schedule prerequisites without exposing private records.
- [ ] Run the paired and one-time sync checks, Workout Bridge checks and export guards with synthetic inputs.
- [ ] Run the offscreen dashboard, isolated iPhone simulator and strict Python suite with the pinned parser per CONTRIBUTING.md. Reuse existing tests because the maintenance decision changes no executable behavior.
- [ ] Verify the Phase 5 Mac build and install it with a recoverable copy of the prior app, preserving existing preferences and pairing.
- [ ] Verify a new HealthKit change reaches the Mac while Cadence stays in the background on a physical iPhone. Exclude foreground refreshes.
- [ ] Observe the installed app across a real Saturday at 8 AM, including unlock, one successful export, no repeat and delivery of the updated review to the phone.
- [ ] Update README.md, docs/Design.md and docs/Status.md for maintenance. Keep outstanding checks explicit and separate from release readiness.
- [ ] Clarify live evidence in docs/HealthSync.md and docs/Dashboard.md. Check links, whitespace and the branch diff for private material before sharing.

## Open questions
- None.
