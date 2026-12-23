# Plan

Keep calendar reviews readable when an export uses two Unicode spellings of an exercise name by preserving the same identity rule as weekly bests.

## Scope
- In: Exact exercise name and base matching for calendar validation, synthetic summary fixtures and the architecture guide.
- Out: Changing imported names, lift ranking, weekly comparisons, the database, pairing or the version 1 format.

## Action items
- [x] Compare the Python lift key with the weekly and calendar validators on the integrated Phase 5 branch.
- [x] Reproduce rejection of a generated summary with composed and decomposed accents. Confirm the same weekly summary opens without the archive.
- [ ] Add a generated valid fixture to the offscreen dashboard check and retain the malformed duplicate case.
- [ ] Match exact UTF-8 name bytes and base in the calendar validator and document the reason.
- [ ] Run the focused decoder check, Mac and iPhone dashboard checks, paired and one-time sync checks and both Release builds.
- [ ] Inspect the scoped diff and record remaining device checks for PR #7.

## Open questions
- None.
