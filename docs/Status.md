# Project status

Responsible role — project maintainers · Last reviewed — December 18, 2026

The [README roadmap](../README.md#roadmap) is the source for phase boundaries. This page describes the current public implementation and its verification limits. Review the linked guides and current code before treating an item as complete in a later release.

## Available in this revision

- Local historical imports, a private SQLite history, and offline JSON and HTML reviews. The [history guide](History.md) explains supported fields and where coverage can be incomplete.
- Mac and iPhone dashboards with selectable ranges, health cards, targets, week markers and a strength map and list. The [weekly recap](Dashboard.md#weekly-recap) shows related changes, training streaks and new logged bests when the evidence supports them. The [dashboard guide](Dashboard.md) explains comparisons and native builds.
- One-time pairing for local HealthKit changes and an offline iPhone review. The [pairing guide](HealthSync.md) explains awake Mac requirements, retries, recovery, and physical device verification.
- Synthetic Python and Swift checks. [CI Verify](../CONTRIBUTING.md#reproduce-ci-verify) runs the strict Python suite with a pinned public workout parser on pushes and pull requests.

## Still to validate or build

- Stale-data warnings, broader insights and longer reviews remain roadmap work. For workout automation and scheduling, check the Phase 3 row for this revision. See the [README](../README.md#roadmap) and [design brief](Design.md#bridge-and-later-phases).
- Real export coverage varies by source and day. A passing synthetic suite cannot prove personal history completeness. Use the checks in the [history guide](History.md#check-the-result) before interpreting a review.
- Background HealthKit delivery and native interactions need checks on the target devices. The [dashboard](Dashboard.md#verification) and [pairing](HealthSync.md#verify) guides list those checks.
- The optional counts-only verifier result is developer tooling. See [decisions](Decisions.md#counts-only-verification-result) and the [contribution guide](../CONTRIBUTING.md#reproduce-ci-verify). It does not establish release readiness.

Main is ready for a release decision only after the intended changes have passed CI Verify, received review, and had relevant device and privacy checks recorded. A roadmap entry or a passing automated check alone does not make that claim.
