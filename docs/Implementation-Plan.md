# Plan

Fix Test export on the Mac by matching the navigation, workout-only action and save controls exposed by MacroFactor Workouts.

## Scope
- In: Resume from the current Workouts screen, verify visible controls before acting, handle unavailable navigation safely, and retain private export staging.
- Out: Changing account or system permissions, enabling a schedule, writing personal history during diagnosis, changing coach files or sending data.

## Action items
- [x] Reproduce the More failure with the running app and compare the dashboard, More, Data Export and Granular Export accessibility elements.
- [x] Add synthetic regression cases in tests/CheckMacroFactorExport.swift for pressable text, tab labels, resume, hidden controls, ambiguity and workout-only selection.
- [x] Update Dashboard/MacroFactorExport.swift to navigate verified screens and use bounded scrolling while protecting foreground focus and the private save destination.
- [x] Check the local save workflow where authorized and keep the manual recovery route when a control cannot be verified.
- [x] Align the Mac setup and recovery text in Dashboard/WorkoutBridge.swift and docs/Dashboard.md with the observed Mac interface.
- [x] Run both Swift export and bridge checks, tools.verify, a signed Mac build and a read-only comparison with the open app. Check Git whitespace.
- [x] Record verification limits, review the diff and save the fix on the current branch.

## Verification
- On the same Granular Export screen the original selector stopped at More. The repaired selector found the selected tab, scrolled to the dedicated Export Workout Log action and handled Export ready and the native Save sheet.
- With permission, a local test of the Mac exporter used the current seven-day range. The reader verified completed sets with no skipped rows. Temporary exports were deleted. The test did not publish to the connected archive, change a schedule or exercise a live Saturday run.
- The Dashboard sidebar may expose no accessible More control. Open More manually if needed and leave Workouts on Granular Export for subsequent runs. Cadence does not guess a screen position or change the date range.
- Both Swift check scripts passed, including the updated tests/CheckMacroFactorExport.swift. All 77 tools.verify tests passed. The macOS Release build, signature verification, setup and scheduled layout checks, and Git whitespace check passed.

## Open questions
- None
