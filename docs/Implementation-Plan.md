# Plan

Let Cadence on the Mac export a MacroFactor workout log on demand or on Saturday mornings and refresh the weekly review through the connected Workout Bridge workspace.

## Scope
- In: Opt-in Mac automation using the Workout Sync approach, private staging, verified workout-only archival, existing paired review delivery, setup checks, failure recovery and manual refresh.
- Out: Account credentials, nutrition exports, coach workbooks, configurable schedules, changes to the separate Workout Sync installation and automatic permission grants.

## Action items
- [x] Check the existing Workout Sync source, Bridge archive format, Mac setup, Cadence history engine and paired review flow.
- [x] Adapt the Mac export controls and add synthetic Swift tests for ambiguous screens, safe saves and incomplete files.
- [x] Validate and publish only complete pound logs to the selected Bridge workspace, test compatible archives, duplicate exports, collisions and failures in tests/test_workout_export.py.
- [ ] Bundle the local importer and serialize it with other history operations. Test private staging, cleanup, lock contention and delivery to the paired review.
- [ ] Add setup, Test export, Export now and opt-in Saturday checks to Workout Bridge. Test timing, persistence, failure recovery, overlapping requests and disconnect.
- [ ] Update README.md, CONTRIBUTING.md and the Dashboard, Design, HealthSync and History guides with setup, data boundaries, limitations and recovery.
- [ ] Run tools.verify with the pinned Bridge, Swift checks, both Xcode builds, signature checks and git diff --check. Record live app limitations.
- [ ] Review and save Phase 3C.2 on the existing Workout Bridge branch.

## Open questions
- None
