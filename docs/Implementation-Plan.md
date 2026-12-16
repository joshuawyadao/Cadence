# Plan

Address Phase 2 review findings by validating summary coverage before display and matching rowing movements without confusing unrelated words.

## Scope
- In: Native summary consistency, exercise classification, regression cases and clearer target test diagnostics.
- Out: Changes to user records, workout logging, Bridge behavior, review policy and merging into main.

## Action items
- [x] Trace the summary producer, Swift loader, chart and strength consumers, existing checks and docs/Dashboard.md.
- [x] Reproduce inconsistent day counts and dates, one-week comparisons and false row matches using synthetic inputs.
- [x] Align accepted totals, dates and comparison eligibility with the exported weekly coverage, including one-week snapshots and odd ranges.
- [x] Correct rowing term detection and preserve common plural and hyphenated movements.
- [x] Extend tests/CheckDashboard.swift and tests/test_dashboard.py and identify failing input values in target checks.
- [x] Document the validation and matching behavior in docs/Dashboard.md.
- [x] Run the Swift harness, both Xcode builds, python3 -B -m tools.verify and git diff --check before pushing for fresh CI and review.

## Verification
The Swift harness accepted one-week and five-week histories and rejected all six inconsistent summaries. Both macOS Release and iOS Simulator Debug built successfully. The Mac signature check and all 26 Python tests passed, including the Bridge integration and whole-word rowing cases.

## Open questions
- None
