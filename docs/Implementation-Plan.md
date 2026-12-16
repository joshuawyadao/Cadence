# Plan

Keep chart colors tied to measures and show progress against optional personal targets beneath each native health chart.

## Scope
- In: Local minimum, maximum and range targets for overview and expanded cards, direct editing, accessible statuses and migration of the existing steps goal.
- Out: Suggested health goals, automated phase inference, changes to strength, imports, the HTML report or Bridge, and opening or merging a pull request.

## Action items
- [x] Review current settings, card layout, metric units, coverage rules, native tests and dashboard documentation.
- [ ] Define unit-aware targets, validate inputs and preserve pins and existing step goals.
- [ ] Add editable targets to Customize and a shortcut beneath each graph, including clear, cancel and save.
- [ ] Keep a distinct fixed color per measure and pair each status with readable text and a symbol. Keep missing, sparse and partial data neutral.
- [ ] Extend tests/CheckDashboard.swift and the synthetic harness for persistence, boundary cases, incomplete data, chart colors and layouts.
- [ ] Update README.md, docs/Design.md, docs/Dashboard.md and the in-app guide.
- [ ] Run sh tests/check_dashboard.sh, python3 -B -m tools.verify, Mac and iOS simulator builds and inspect synthetic previews.
- [ ] Verify the updated Mac window, check the public diff and push the feature branch, then check CI Verify.

## Open questions
- None
