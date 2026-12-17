# Plan

Fix Test export on the Mac by matching the navigation, workout-only action and save controls exposed by MacroFactor Workouts.

## Scope
- In: Resume from the current Workouts screen, verify visible controls before acting, handle unavailable navigation safely, and retain private export staging.
- Out: Changing account or system permissions, enabling a schedule, writing personal history during diagnosis, changing coach files or sending data.

## Action items
- [x] Reproduce the More failure with the running app and compare the dashboard, More, Data Export and Granular Export accessibility elements.
- [ ] Add synthetic regression cases in tests/CheckMacroFactorExport.swift for pressable text, tab labels, resume, hidden controls, ambiguity and workout-only selection.
- [ ] Update Dashboard/MacroFactorExport.swift to navigate verified screens and use bounded scrolling while protecting foreground focus and the private save destination.
- [ ] Check the local save workflow where authorized and keep the manual recovery route when a control cannot be verified.
- [ ] Align the Mac setup and recovery text in Dashboard/WorkoutBridge.swift and docs/Dashboard.md with the observed Mac interface.
- [ ] Run both Swift export and bridge checks, tools.verify, a signed Mac build and a read-only comparison with the open app. Check Git whitespace.
- [ ] Record verification limits, review the diff and save the fix on the current branch.

## Open questions
- None
