# Plan

Address Phase 2 review findings by validating summary coverage before display and matching rowing movements without confusing unrelated words.

## Scope
- In: Native summary consistency, exercise classification, regression cases and clearer target test diagnostics.
- Out: Changes to user records, workout logging, Bridge behavior, review policy and merging into main.

## Action items
- [x] Trace the summary producer, Swift loader, chart and strength consumers, existing checks and docs/Dashboard.md.
- [x] Reproduce inconsistent day counts and dates, one-week comparisons and false row matches using synthetic inputs.
- [ ] Align accepted totals, dates and comparison eligibility with the exported weekly coverage, including one-week snapshots and odd ranges.
- [ ] Correct rowing term detection and preserve common plural and hyphenated movements.
- [ ] Extend tests/CheckDashboard.swift and tests/test_dashboard.py and identify failing input values in target checks.
- [ ] Document the validation and matching behavior in docs/Dashboard.md.
- [ ] Run the Swift harness, both Xcode builds, python3 -B -m tools.verify and git diff --check before pushing for fresh CI and review.

## Open questions
- None
