# Plan

Keep Cadence verification accurate when tests are missing or incomplete and make its decisions easy to trace.

## Scope
- In: The synthetic verifier, tests, decision log, contributor guidance and main branch safeguards.
- Out: Health data, private tools, changes to the active feature branch, releases and merging.

## Action items
- [ ] Check the open pull request, branch tips, CI identity and branch settings.
- [ ] Exercise incomplete and failing suites through both output modes without exposing test details.
- [ ] Tighten the verifier while keeping the version one summary compatible.
- [ ] Record each decision with status, date, stable identifier and evidence. Document the actual main branch requirements.
- [ ] Run the full synthetic suite with pinned dependencies and check compatibility in a disposable combined tree.
- [ ] Review the public diff, update the pull request, verify hosted checks and retain maintainer control of merging.

## Open questions
- None.
