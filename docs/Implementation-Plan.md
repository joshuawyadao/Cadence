# Plan

Restore the Workout Bridge connection when old manifests lack modification times but newer entries already verify the same files.

## Scope
- In: Recognize verified duplicates across manifest versions, preserve archive integrity checks, explain connection failures and rebuild Cadence for Mac.
- Out: Editing Bridge files, guessing timestamps, changing personal history, requesting permissions or running a live export.

## Action items
- [x] Reproduce exit 12 with isolated output and confirm the failing timestamp read in cadence/bridge_workspace.py.
- [ ] Reproduce the failure in tests/test_bridge_workspace.py with synthetic version 1 and 2 manifests and cover order, missing replacement, corrupt content and current-format errors.
- [ ] Resolve undated version 1 entries only through independently verified copies of the same digest. Keep missing or damaged archives blocked.
- [ ] Distinguish an archive failure from choosing the wrong folder in Dashboard/WorkoutBridge.swift and tests/CheckWorkoutBridge.swift.
- [ ] Update docs/History.md and docs/Dashboard.md with compatibility and recovery guidance.
- [ ] Run targeted tests, tools.verify, the Mac sheet checks, the signed Release build and the original connection check with a temporary home.
- [ ] Check the diff and save the fix to the existing Workout Bridge branch.

## Open questions
- None
