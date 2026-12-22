# Plan

Integrate the Phase 4 weekly recap with the merged Phase 3 workout automation and source status on the Phase 4 feature branch.

## Scope
- In: Mac and iPhone weekly insights, logged training streaks and bests, related changes with dated evidence, compatible summaries, synthetic checks and guidance.
- Out: Live exports, scheduling, pairing changes, personal data, coach workbooks, health advice, longer-period reviews and merging into main.

## Action items
- [x] Check the roadmap, design, status, history and dashboard contracts against main and identify overlap with [Phase 3](https://github.com/joshuawyadao/Cadence/pull/5).
- [x] Summarize new weekly bests against earlier imported standard sets matched by exercise, base, reps and reported effort. Test gaps, ties, corrections, dates, partial weeks and cached reviews.
- [x] Decode optional bests safely and count consecutive four-day weeks from the full history, keeping older reviews readable.
- [x] Reuse pinned takeaway rules for the lead observation and select related changes with sufficient shared coverage. Test missing evidence, markers, unit mismatches, short histories and training alone.
- [x] Present a compact recap and inspectable evidence on Mac and iPhone. Keep the existing card comparison separate and avoid causal claims.
- [x] Update the README, status, dashboard, history, design and architecture guides with behavior, privacy boundaries and verification limits.
- [x] Run targeted Python tests, strict Python 3.11 verification with the pinned parser, dashboard and sync checks, Mac and iOS Simulator builds and Git checks.
- [x] Preview overlap with Phase 3 from the common main revision without changing either branch.
- [x] Confirm [PR #5](https://github.com/joshuawyadao/Cadence/pull/5) merged into main at `b51ed8a` and verify the clean Phase 4 head at `4b532f2`.
- [ ] Merge main into Phase 4, keeping the Bridge parser, workout ownership and catch-up rules, both native test suites and the combined dashboard and design guides.
- [ ] Verify that `sources` and `weekly_bests` survive Bridge refresh, cache upgrades and paired delivery in synthetic integration tests.
- [ ] Run strict Python verification, background Swift checks, isolated Mac and iOS Simulator builds and diff checks, then push only Phase 4 and verify CI.

Local verification passed 61 strict Python tests, synthetic dashboard layouts, both Swift transfer checks, the Mac Release build and signature check, and the iOS Simulator build. Live export, physical device and accessibility checks remain separate.

## Open questions
- None.
