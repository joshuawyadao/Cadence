# Plan

Automate More → Data Export → Granular Export from the Mac Workouts dashboard for setup, test exports and Saturday runs.

## Scope
- In: Prefer labeled Accessibility controls, use optional local sidebar recognition for an unlabeled More, verify navigation and offer a navigation-only setup action.
- Out: Changing permissions automatically, keeping images, selecting a new range or unit, modifying the connected history or schedule during testing, or running a live export.

## Action items
- [ ] Confirm the Dashboard failure, alternate Accessibility labels, menu actions and the visibility of the sidebar text.
- [ ] Cover the navigation decision, sidebar matching, unsupported layouts, stale windows and safe stopping in tests/CheckMacroFactorExport.swift.
- [ ] Add an in-memory, window-specific sidebar reader and a single verified More action, keeping existing workout-only and foreground checks.
- [ ] Share navigation across setup, manual and scheduled export. Surface optional permission, retry guidance and a preview that cannot export in the Mac sheet.
- [ ] Update the Xcode target, Mac check scripts, synthetic bridge checks, README.md, CONTRIBUTING.md, docs/Dashboard.md and docs/Design.md.
- [ ] Verify Dashboard through Granular Export in the running app without pressing Export, then check resume, missing access and failure cases.
- [ ] Run the Mac setup and export checks, tools.verify, signed Release build and Git whitespace checks. Record remaining limitations.

## Open questions
- None
