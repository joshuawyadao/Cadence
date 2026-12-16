# Plan

Keep chart colors tied to measures and show progress against optional personal targets beneath each native health chart.

## Scope
- In: Local minimum, maximum and range targets for overview and expanded cards, direct editing, accessible statuses and migration of the existing steps goal.
- Out: Suggested health goals, automated phase inference, changes to strength, imports, the HTML report or Bridge, and opening or merging a pull request.

## Action items
- [x] Review current settings, card layout, metric units, coverage rules, native tests and dashboard documentation.
- [x] Define unit-aware targets, validate inputs and preserve pins and existing step goals.
- [x] Add editable targets to Customize and a shortcut beneath each graph, including clear, cancel and save.
- [x] Keep a distinct fixed color per measure and pair each status with readable text and a symbol. Keep missing, sparse and partial data neutral.
- [x] Extend tests/CheckDashboard.swift and the synthetic harness for persistence, boundary cases, incomplete data, chart colors and layouts.
- [x] Update README.md, docs/Design.md, docs/Dashboard.md and the in-app guide.
- [x] Run sh tests/check_dashboard.sh, python3 -B -m tools.verify, Mac and iOS simulator builds and inspect synthetic previews.
- [x] Verify the updated Mac window and check the public diff before pushing the feature branch for CI Verify.

## Verification

The Mac release and iOS simulator target built successfully. The native harness passed the target and click checks, and all 25 Python tests passed. The Mac window opened the selected target, blocked an incomplete range, accepted a valid duration range and discarded the test values on Cancel. Compact and wide previews used synthetic records.

## Open questions
- None
