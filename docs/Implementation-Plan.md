# Plan

Support MacroFactor’s all-time workbook and verify the private Saturday review against both historical exports.

## Scope
- In: Daily workbook sheets, Apple Health coverage, source selection, local refresh and independent checks.
- Out: Changes to Bridge, live sync, medical interpretation and publishing records or reports.

## Action items
- [x] Inspect the workbook layout, existing readers, docs/History.md and synthetic tests.
- [x] Read daily totals separately from individual food entries and skip ambiguous empty days.
- [x] Check source overlap, dates, partial periods and gaps before displaying trends.
- [x] Extend synthetic tests for the new layout, duplicate sources and missing values.
- [x] Update docs/History.md with format support, assumptions and limitations.
- [x] Run the full unittest suite, refresh private SQLite and HTML, compare source values and repeat the import.
- [x] Review git diff --check and publication scope before saving only code, docs and synthetic tests.

## Open questions
- None
