# Plan

Integrate Phase 5 calendar reviews with the weekly recap shipped in Phase 4 and verify the combined dashboard before opening the pull request.

## Scope
- In: Mac, iPhone and offline calendar reviews, compatible version 1 summaries, shared dashboard fixtures and tests, and documentation.
- Out: Changing weekly evidence rules, pairing identifiers, SQLite, workbook approval, scheduling, live account access or merging the Phase 5 pull request.

## Action items
- [x] Confirm the published branch, the merge of PR #6 into main and the release checks in Decisions and Contributing.
- [ ] Merge main into Phase 5 and retain both sets of summary fields, cache refresh rules and native review controls.
- [ ] Combine the synthetic fixtures, verify old and malformed summaries and exercise both reviews on an isolated iPhone simulator after an offline restart.
- [ ] Align the README, Dashboard, Design, History, HealthSync, Architecture and Status guides with the integrated behavior and verification limits.
- [ ] Run focused tests, strict CI Verify, offscreen dashboard and paired sync checks, then build and verify the Mac and iOS Simulator apps.
- [ ] Inspect the changes for private data, push the topic branch and open a pull request for independent review and CI.

## Open questions
- None.
