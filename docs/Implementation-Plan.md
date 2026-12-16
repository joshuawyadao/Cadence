# Plan

Refine the native Saturday check-in around recovery, a short evidence-backed weekly observation and personal context while keeping the strength overview and the historical reports intact.

## Scope
- In: Four customizable primary metrics, a full-width disclosure, consistent chart colors, an optional steps target, weekly evidence and locally stored week markers.
- Out: Changes to source records, Bridge, live sync, widgets, remote AI processing, opening the dashboard pull request and merging into main before review.

## Action items
- [x] Inspect the existing dashboard, summary schema, docs/Design.md, docs/Dashboard.md and native test harness.
- [x] Default to weight, steps, sleep and resting heart rate. Support pinning, ordering and resetting four cards on each device.
- [x] Make the activity row clickable throughout and put estimated expenditure first when unpinned.
- [x] Link a local weekly takeaway to the measurements behind it, handling partial and sparse weeks explicitly.
- [x] Add local training and nutrition markers to weekly charts and evidence, with editing and removal.
- [x] Preview estimated expenditure in the collapsed row when a comparison is available. Give the weekly takeaway a focused view of the weeks it cites.
- [x] Update README.md, docs/Design.md and docs/Dashboard.md with the revised controls and storage boundaries.
- [x] Exercise synthetic edge cases, run sh tests/check_dashboard.sh and python3 -m unittest discover, and build the Mac and simulator targets.
- [x] Verify the release app, review compact and wide previews, and check git diff --check and the public file list before pushing the branch.
- [x] Bring in the [CI Verify workflow from main](https://github.com/joshuawyadao/saturday/pull/1), preserve its pinned Bridge parser and contributor instructions, and run the full synthetic suite without skips.

## Verification

The native checks, including full-row clicks, and all 25 Python tests passed. The signed Mac release launched. The iOS simulator target compiled, but the installed simulator runtime was too old for live testing. The phone-width preview uses synthetic data rendered on Mac.

## Open questions
- None
