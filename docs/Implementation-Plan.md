# Plan

Protect the Phase 4 recap from conflicting workout evidence by validating weekly bests together when opening a summary.

## Scope
- In: Native summary validation, synthetic dashboard fixtures and the dashboard verification guide for [PR #6](https://github.com/joshuawyadao/Cadence/pull/6).
- Out: Workout collection, pairing, history format changes, live exports and merging into main.

## Action items
- [x] Compare the Python match key in `cadence/strength.py` with the native reader and reproduce duplicate bests and impossible prior dates.
- [ ] Exercise conflicting summaries and valid shared sessions in the dashboard checks, preserving legacy file coverage.
- [ ] Reject repeated match keys and more distinct best dates than the training count allows in any week.
- [ ] Update [dashboard verification](Dashboard.md#verification) to describe these checks.
- [ ] Verify the reader with synthetic summaries, the offscreen dashboard harness, paired sync and Mac and iOS Simulator builds.
- [ ] Check the diff, push the topic branch and recheck CI Verify and review on the new revision.

## Open questions
- None.
