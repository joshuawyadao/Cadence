# Workout ownership across versions

Implementation plan · December 18, 2026 · See [CAD-007](Decisions.md#workout-ownership-across-versions) for the current rule.

Protect manual workout corrections made by older Cadence versions by checking that Bridge still owns the current workout snapshot before applying corrections.

## Scope
- In: Local workout ownership, upgrade compatibility, regression tests and history documentation.
- Out: Changes to exports, app navigation, schedules, cloud services, live data, merging or release.

## Action items
- Reproduce the older manual writer replacing the workout snapshot without clearing Bridge dates.
- Test changed and matching manual rows, later conflicting archives, valid Bridge corrections and failed refreshes.
- Bind ownership to a verified snapshot in SQLite. Preserve user rows when prior ownership cannot be verified.
- Document the behavior in History, Architecture and Decisions. Archive this plan beside the earlier plans.
- Check the previous release against the new importer with isolated histories, repeat large CSV and XLSX checks and run the strict suite with the pinned parser.
- Recheck bundled Mac behavior and paired sync. Verify CI and independent review on the published revision, keeping live export checks separate.

## Open questions
- None.
