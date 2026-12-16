# Plan

Run Saturday’s synthetic import and dashboard checks on GitHub so broken changes are visible before merge.

## Scope
- In: Read-only push and pull request CI, Python 3.11, workbook support, pinned public Bridge parser source and contributor instructions.
- Out: Private data, real integrations, deployments, changes to Bridge and changes to repository rules.

## Action items
- [x] Review docs/Design.md, docs/History.md, CONTRIBUTING.md and the synthetic tests.
- [x] Pin GitHub actions, public Bridge source and the workbook reader used in CI.
- [x] Run discovery with temporary storage outside Git and fail on an empty or skipped suite.
- [x] Exercise the existing synthetic cases and verify missing Bridge support fails CI. Reuse the application tests because only CI behavior changes.
- [x] Document the local equivalent and privacy limits in CONTRIBUTING.md.
- [x] Verify the diff, push the branch and check the exact hosted run before recommending enforcement.

## Open questions
- None
