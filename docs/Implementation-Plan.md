# Plan

Keep paired iPhone reviews tied to the active Mac history by checking cached summaries against a digest stored in that database.

## Scope
- In: Unchanged sync responses, review generation, automatic upgrades for existing databases, regression coverage and the history guide.
- Out: Changes to the phone protocol, pairing, HealthKit access, manual file viewing and personal histories.

## Action items
- [x] Trace how an unchanged request reuses Cadence.json and reproduce a same-week summary swap with two synthetic histories.
- [x] Add regression cases in tests/test_app_sync.py for a replaced summary and a database without a saved digest.
- [x] Record a summary digest with the generated review and invalidate it when source data changes.
- [x] On a mismatch, rebuild from the paired database and send the freshly generated result. Keep valid unchanged syncs free of report writes.
- [x] Document automatic recovery and the stored digest in docs/History.md.
- [x] Run targeted Python tests, tools.verify with Bridge, both Swift transfer checks, the Mac build and Git whitespace checks.
- [x] Prepare the tested changes for PR #3. Track the post-push Codex review, CI Verify and mergeability on [the PR](https://github.com/joshuawyadao/Cadence/pull/3).

## Verification
- Before the fix, the same-week swap sent 900 synthetic steps in place of 120. The upgrade case also forwarded an added field. Both cases now recover from the paired database. A separate test covers an interrupted manual import.
- All 47 Python tests passed with Bridge, along with the paired and one-time Swift transfers. The Mac Release build, signature, 11 bundled resources and Git whitespace checks passed.
- This change affects only the Mac history engine. No personal history or physical devices were used.

## Open questions
- None
