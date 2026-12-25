# Plan

Make the existing Mac and iPhone weekly check-in quicker to read, clearer after a sync and easier to resume.

## Scope
- In: A four-pin weekly snapshot, paired Apple Health exchange results and device-local dashboard range and expansion preferences.
- Out: New data sources, schedule changes, coach workbooks, new screens, target changes and live installs. Keep the two physical checks in [Status](Status.md#reliability-checks) open.

## Action items
- [x] Confirm the current maintenance branch, app contracts and synthetic test paths.
- [ ] Add the weekly snapshot in WeeklyTakeaway and WeeklyRecapSheet with CheckWeeklyRecap coverage for ordered pins, units, missing readings, partial weeks and sparse comparisons.
- [ ] In parallel in this checkout, have the lead distinguish changed and unchanged successful paired exchanges on both devices, preserve failure and cache handling and test with CheckPairedSync and CheckSourceFreshness.
- [ ] Restore the selected range and both dashboard disclosures locally. Test defaults, invalid selections and relaunch with CheckDashboard and CheckRecapIOS.
- [ ] Update README, Dashboard, HealthSync, Design, Architecture and Status to explain the three changes, compatibility and evidence limits.
- [ ] Run the offscreen Mac dashboard, paired and one-time sync, isolated iPhone relaunch, both native builds and strict Python CI Verify using the pinned parser.
- [ ] Review links, privacy and the integrated diff before saving the branch.

## Open questions
- None.
