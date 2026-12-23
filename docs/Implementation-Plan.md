# Plan

Remove dedicated VoiceOver development and testing from Cadence’s scope while keeping native controls and existing keyboard checks.

## Scope
- In: Product expectations in the design brief and verification steps in the dashboard guide.
- Out: Changing SwiftUI labels, simulator coverage, Mac keyboard behavior or Workouts automation.

## Action items
- [ ] Check the dashboard, tests and release guidance for dedicated VoiceOver dependencies.
- [ ] Record the product decision in `docs/Design.md`.
- [ ] Remove the reading-order walkthrough from `docs/Dashboard.md`.
- [ ] Confirm physical offline checks and Mac keyboard traversal remain in the guide.
- [ ] Check local Markdown links and run `git diff --check`.
- [ ] Run `python3 -B -m tools.verify` with the pinned parser. No test changes are needed because the app and its test controls are unchanged.

## Open questions
- None.
