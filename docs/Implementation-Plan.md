# Plan

Add calendar reviews on Mac, iPhone and in the offline report so readers can revisit months, quarters, half-years and years without changing the weekly dashboard.

## Scope
- In: Calendar periods with recorded history through the selected Saturday, logged-day averages, equal-half comparisons, matched lifts, training dates, local markers, and compatible summary refresh.
- Out: Merging Phase 4, changing weekly ranges or scheduling, migrating SQLite or pairing, live accounts, coach workbook writes and device release sign-off.

## Action items
- [x] Check the README roadmap, Design, History and Dashboard contracts, test harnesses and open Phase 4 PR against main.
- [x] Build calendar summaries from effective daily observations and positive-rep dates. Handle leap years, middle days, sparse coverage, partial periods and source selection.
- [x] Include optional calendar evidence in version 1 summaries, refresh old caches once and bundle the engine with the Mac app.
- [x] Render the same periods with accessible disclosures in the self-contained HTML report.
- [x] Validate calendar boundaries and evidence on Apple platforms and expose a separate, browsable review with pinned measures and week markers.
- [x] Cover dates, source corrections, training, escaped HTML, old and malformed files, offline delivery and compact layouts with synthetic tests.
- [x] Check that the full average is consistent with the two halves and any omitted middle day. Exercise calendar controls with synthetic data on an isolated iPhone simulator.
- [x] Update README, Design, History, Architecture, Dashboard, HealthSync and Status with the calendar rules, access paths, privacy and verification limits.
- [x] Run focused unittest checks, strict Python 3.11 CI Verify with the pinned parser, offscreen dashboard and paired checks, and isolated Mac and iOS Simulator builds.
- [x] Inspect scoped changes and commits for private material and push the independent Phase 5 branch.

The strict Python 3.11 suite passed 110 synthetic tests with the pinned Bridge parser. The offscreen Mac checks exercised the sheet and rejected 16 invalid calendar summaries. Paired and one-time sync checks covered the bundled history and offline cache. An isolated simulator test opened and dismissed the sheet and exercised the same scroll content separately, including all four lengths, navigation, markers, matched lifts and source evidence after an offline restart. The simulator harness and generated previews stayed outside the repository. Mac and iOS Simulator Release builds passed local ad hoc signature checks.

Verify real paired delivery, VoiceOver and keyboard focus on devices before release. Reconcile the shared dashboard, summary and test changes if the separate Phase 4 branch lands first.

## Open questions
- None.
