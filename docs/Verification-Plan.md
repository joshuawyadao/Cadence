# Plan

Give contributors an optional counts-only JSON result from the same synthetic suite that powers CI Verify.

## Scope

- In: the verifier, CLI regression tests and public developer documentation.
- Out: changes to the apps, data, sync, parser, deployment or live repository settings.

## Action items

- [x] Record the default command’s behavior on the base and check compatibility with ongoing workout work in an isolated copy.
- [x] Add a failing CLI test, then cover passing, skipped, empty, failing and error results, including noisy output.
- [x] Implement `python3 -B -m tools.verify --summary-json` with one run and the existing strict exit policy.
- [x] Link the README to contributor and agent guidance, architecture, status, design and the decision about output privacy.
- [x] Run focused unittest cases, compilation and the full synthetic suite per CONTRIBUTING.md with the pinned parser.
- [x] Verify links and public content, archive this plan separately to preserve concurrent planning, and check the combined changes before publishing.

## Open questions

- None.

## December 18 follow-up

- [x] Check the open pull request, branch tips, CI identity and branch settings.
- [x] Exercise incomplete and failing suites through both output modes without exposing test details.
- [x] Tighten the verifier while keeping the version one summary compatible.
- [x] Record each decision with status, date, stable identifier and evidence. Document the actual main branch requirements.
- [x] Run the full synthetic suite with pinned dependencies and check compatibility in a disposable combined tree.
- [ ] Recheck the hosted checks and independent review on the final revision before the maintainer considers merging.

The [pull request](https://github.com/joshuawyadao/Cadence/pull/4) records the current review and CI results.
