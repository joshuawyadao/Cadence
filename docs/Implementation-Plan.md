# Plan

Automate More → Data Export → Granular Export from the Mac Workouts dashboard for setup, test exports and Saturday runs.

## Scope
- In: Prefer labeled Accessibility controls, use optional local sidebar recognition for an unlabeled More, verify navigation and offer a navigation-only setup action.
- Out: Changing permissions automatically, keeping images, selecting a new range or unit, modifying the connected history or schedule during testing, or running a live export.

## Action items
- [x] Confirm the Dashboard failure, alternate Accessibility labels, menu actions and the visibility of the sidebar text.
- [x] Cover the navigation decision, sidebar matching, unsupported layouts, stale windows and safe stopping in tests/CheckMacroFactorExport.swift.
- [x] Add an in-memory, window-specific sidebar reader and a single verified More action, keeping existing workout-only and foreground checks.
- [x] Share navigation across setup, manual and scheduled export. Surface optional permission, retry guidance and a preview that cannot export in the Mac sheet.
- [x] Update the Xcode target, Mac check scripts, synthetic bridge checks, README.md, CONTRIBUTING.md, docs/Dashboard.md and docs/Design.md.
- [x] Verify Dashboard through Granular Export in the running app without pressing Export, then check resume, missing access and failure cases.
- [x] Run the Mac setup and export checks, tools.verify, signed Release build and Git whitespace checks. Record remaining limitations.

## Verification
- The original selector repeatedly waited on Dashboard. Workouts exposed the sidebar as a single unnamed element and provided no matching menu action. The new Dashboard fixture failed before the fix and passed afterward.
- Navigation-only runs on a signed-in Mac reached the visible workout log controls from Dashboard through More, from Dashboard with a restored export page, and from Granular Export. No live file export or scheduled run was performed. The selected range and personal history were left unchanged.
- The optional sidebar reader requires screen access when Accessibility cannot identify More. It checks four labels and the current window before one click. Unsupported or obscured layouts require a manual More selection.
- Both Swift check scripts passed, including permission recovery, schedule isolation, stale-window and preview cases. The 77 Python tests, signed Mac Release build, bundled reader comparison and Git whitespace check passed.

## Open questions
- None
