# Plan

Restore the Workout Bridge connection when old manifests lack modification times but newer entries already verify the same files.

## Scope
- In: Recognize verified duplicates across manifest versions, preserve archive integrity checks, explain connection failures and rebuild Cadence for Mac.
- Out: Editing Bridge files, guessing timestamps, changing personal history, requesting permissions or running a live export.

## Action items
- [x] Reproduce exit 12 with isolated output and confirm the failing timestamp read in cadence/bridge_workspace.py.
- [x] Reproduce the failure in tests/test_bridge_workspace.py with synthetic version 1 and 2 manifests and cover order, missing replacement, corrupt content and current-format errors.
- [x] Resolve undated version 1 entries only through independently verified copies of the same digest. Keep missing or damaged archives blocked.
- [x] Distinguish an archive failure from choosing the wrong folder in Dashboard/WorkoutBridge.swift and tests/CheckWorkoutBridge.swift.
- [x] Update docs/History.md and docs/Dashboard.md with compatibility and recovery guidance.
- [x] Run targeted tests, tools.verify, the Mac sheet checks, the signed Release build and the original connection check with a temporary home.
- [x] Check the diff and save the fix to the existing Workout Bridge branch.

## Verification
- The isolated bundled connection returned exit 12 twice before the fix and exit 0 twice after the signed Mac rebuild. The live Bridge workspace was read only. The checks used temporary output and printed no workout content.
- The synthetic version 1 duplicate failed in both manifest orders before the fix. All 77 Python tests and the Swift Workout Bridge checks passed after the fix. Tests cover changed bytes, unmatched old entries, invalid modern timestamps and the connection warning.
- The Mac signature, bundled reader and Git whitespace checks passed. The interactive folder selection and MacroFactor export remain with the user.

## Open questions
- None
