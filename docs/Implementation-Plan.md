# Plan

Protect the Phase 4 recap from conflicting workout evidence by validating weekly bests together when opening a summary.

## Scope
- In: Native summary validation, synthetic dashboard fixtures and the dashboard verification guide for [PR #6](https://github.com/joshuawyadao/Cadence/pull/6).
- Out: Workout collection, pairing, history format changes, live exports and merging into main.

## Action items
- [x] Compare the Python match key in `cadence/strength.py` with the native reader and reproduce duplicate bests and impossible prior dates.
- [x] Exercise conflicting summaries and valid shared sessions in the dashboard checks, preserving legacy file coverage.
- [x] Reject repeated match keys and more distinct best dates than the training count allows in any week.
- [x] Update [dashboard verification](Dashboard.md#verification) to describe these checks.
- [x] Verify the reader with synthetic summaries, the offscreen dashboard harness, paired sync and Mac and iOS Simulator builds.
- [x] Check the diff and preserve the [device verification](Dashboard.md#verification) limits in the PR.

The original reader accepted both the duplicate and conflicting prior dates. The updated reader rejected all 16 invalid fixtures and accepted five separate matches from a shared session. Check CI Verify and fresh review on the pushed revision in the PR.

## Open questions
- None.
