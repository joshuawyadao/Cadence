# Plan

Integrate Phase 5 calendar reviews with the weekly recap shipped in Phase 4 and verify the combined dashboard before opening the pull request.

## Scope
- In: Mac, iPhone and offline calendar reviews, compatible version 1 summaries, shared dashboard fixtures and tests, and documentation.
- Out: Changing weekly evidence rules, pairing identifiers, SQLite, workbook approval, scheduling, live account access or merging the Phase 5 pull request.

## Action items
- [x] Confirm the published branch, the merge of PR #6 into main and the release checks in Decisions and Contributing.
- [x] Merge main into Phase 5 and retain both sets of summary fields, cache refresh rules and native review controls.
- [x] Combine the synthetic fixtures, verify old and malformed summaries and exercise both reviews on an isolated iPhone simulator after an offline restart.
- [x] Align the README, Dashboard, Design, History, HealthSync, Architecture and Status guides with the integrated behavior and verification limits.
- [x] Run focused tests, strict CI Verify, offscreen dashboard and paired sync checks, then build and verify the Mac and iOS Simulator apps.
- [x] Inspect the scoped changes and commits for private data and prepare the pull request checklist for independent review and CI.

The combined branch passed 119 strict Python tests. Offscreen Mac and isolated iPhone checks exercised both reviews, including a second iPhone launch from the offline cache at maximum Dynamic Type. Paired sync, one-time sync, Workout Bridge and both ad hoc Release builds passed. Keep physical offline delivery, VoiceOver reading order and Mac keyboard focus on the pull request checklist.

## Open questions
- None.
