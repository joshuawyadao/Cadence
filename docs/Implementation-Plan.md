# Plan

Build Saturday’s first native SwiftUI dashboard on Mac and iPhone using private summaries from the existing historical import.

## Scope
- In: Local summary generation, adjustable comparisons, health evidence, an accessible muscle map and list, testing and launch instructions.
- Out: Live HealthKit collection, network sync, Bridge changes, public health fixtures and app distribution.

## Action items
- [x] Review docs/Design.md, docs/History.md, the local design reference and Phase 1 tests.
- [x] Generalize week ranges and strength matching with synthetic tests for odd periods, effort and sparse data.
- [x] Export only the private summary needed for the app and keep HTML output and validated imports intact.
- [x] Implement responsive SwiftUI screens with the sunrise, four primary trends, evidence and extra metrics.
- [x] Add interactive front and back muscle views, an equivalent list and lift details with limits.
- [x] Document setup, local storage, manual transfer, range rules and verification in README.md and docs/Dashboard.md.
- [x] Run Python tests, native builds, synthetic layout checks and a private comparison against the existing review.
- [x] Check the public diff for private material before pushing the feature branch.

## Open questions
- None

## Validation limits

The Mac release and iOS simulator target build. The native harness validates summary decoding and synthetic layouts. Live window interaction, VoiceOver and physical-device checks remain open.
