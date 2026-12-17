# Plan

Keep paired iPhone reviews tied to the active Mac history by checking cached summaries against a digest stored in that database.

## Scope
- In: Unchanged sync responses, review generation, automatic upgrades for existing databases, regression coverage and the history guide.
- Out: Changes to the phone protocol, pairing, HealthKit access, manual file viewing and personal histories.

## Action items
- [ ] Trace how an unchanged request reuses Cadence.json and reproduce a same-week summary swap with two synthetic histories.
- [ ] Add regression cases in tests/test_app_sync.py for a replaced summary and a database without a saved digest.
- [ ] Record a summary digest with the generated review and invalidate it when source data changes.
- [ ] On a mismatch, rebuild from the paired database and send the freshly generated result. Keep valid unchanged syncs free of report writes.
- [ ] Document automatic recovery and the stored digest in docs/History.md.
- [ ] Run targeted Python tests, tools.verify with Bridge, both Swift transfer checks, the Mac build and Git whitespace checks.
- [ ] Push the fix to PR #3 and verify fresh Codex review, CI Verify and mergeability.

## Open questions
- None
