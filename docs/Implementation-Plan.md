# Plan

Connect the Mac app to a chosen MacroFactor Workout Bridge workspace so verified training history reaches Cadence and the paired iPhone without repeated imports.

## Scope
- In: Read-only access to Bridge workout manifests and archived pound CSV and XLSX logs, safe consolidation, automatic Mac refresh, status, retry, disconnect and the existing weekly review.
- Out: Downloading exports from MacroFactor, nutrition automation, coach workbooks, writes to Bridge, cloud services and configurable schedules.

## Action items
- [x] Check Bridge’s manifest and consolidation rules, Cadence’s existing workout imports and the paired review path.
- [x] Include the pinned Bridge reader and license in Cadence’s isolated Mac bundle and verify it against synthetic Bridge exports.
- [x] Read only validated archives, check hashes and coverage, reconcile overlapping dates and preserve repeated sets, equipment variants and older workouts.
- [x] Refresh the private history and reports together, preserve HealthKit progress and test unchanged, missing, conflicting and invalid data.
- [x] Add a Mac connection sheet, remembered workspace, automatic checks, manual refresh and disconnect. Serialize history updates and keep manually opened reviews visible.
- [x] Exercise the bundled workflow, Mac controls and paired delivery with temporary workspaces. Run tools.verify with Bridge, Swift checks, both Xcode builds and Git whitespace checks.
- [x] Update README.md, CONTRIBUTING.md and the Dashboard, Design, HealthSync and History guides with setup, behavior, limitations and recovery.
- [x] Review the diff and save the tested implementation on the Phase 3C.1 branch.

## Verification
- All 65 Python tests passed with the CI-pinned Bridge checkout. Synthetic exports matched the upstream CSV and XLSX reader and consolidated history. Tests covered overlap, corrections, repeated sets, archive changes, missing files and rollback.
- Swift dashboard, one-time transfer, paired sync and Workout Bridge checks passed. A verified workout reached the paired offline cache without advancing HealthKit progress. Launch, two-minute retry, restore and disconnect used isolated preferences.
- The macOS Release and iOS Simulator Debug builds passed. Both signatures, all 18 bundled Mac history resources, simulator entitlements, the setup and connected sheet layouts, documentation links and Git whitespace were checked.
- No personal history, active Bridge workspace or physical device was used. Choose a workspace in the updated Mac app to enable the connection.

## Open questions
- None
