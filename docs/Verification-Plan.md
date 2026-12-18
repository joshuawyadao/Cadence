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
