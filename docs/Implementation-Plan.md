# Plan

Build Saturday’s first local historical import and validate a twelve-week Saturday review without modifying source files or Bridge.

## Scope
- In: A Mac command-line tool, SQLite snapshots, Apple Health ZIP/XML, MacroFactor nutrition and workout files, coverage, comparisons and an offline review.
- Out: Live HealthKit collection, cloud sync, coach workbook writes, schedule changes and a full native dashboard.

## Action items
- [x] Inspect the design brief, private preview structure, available exports, independent Bridge interface and empty test surface.
- [x] Build streaming Apple Health and selective MacroFactor readers with synthetic tests.
- [x] Add a private SQLite snapshot with source identity, units, timestamp preservation, repeat imports and correction handling.
- [x] Calculate per-source coverage, gaps, duplicates, weekly health summaries and effort-matched strength changes across equal halves.
- [x] Render a local Saturday review with evidence, sparse coverage and partial-period disclosures.
- [x] Update README.md, CONTRIBUTING.md and docs/History.md with setup, supported records, verification and limitations.
- [x] Run python3 -m unittest discover, exercise failure paths, then check available real inputs read-only against independent counts and the private reference.
- [x] Review git diff --check and the complete public file list before pushing source and synthetic tests only.

## Open questions
- None

## Validation status

Synthetic tests cover all three formats. Real workout history was checked locally. Verification of the Apple Health and nutrition formats against personal exports remains pending. No personal records or review outputs belong in Git.
