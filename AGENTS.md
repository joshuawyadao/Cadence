# Working on Cadence

Responsible role — repository maintainers · Last reviewed — December 18, 2026

Start with the [README](README.md) for the product and roadmap, [contribution guide](CONTRIBUTING.md) for setup and checks, [architecture](docs/Architecture.md) for code paths, [status](docs/Status.md) for the current boundary, and [decisions](docs/Decisions.md) for durable tradeoffs. The [design brief](docs/Design.md) describes intended behavior. The [history](docs/History.md), [dashboard](docs/Dashboard.md), and [pairing](docs/HealthSync.md) guides give the detailed contracts.

## Make a change

1. Check the intended base and head revisions, branch and local changes before editing. Work on a topic branch. Identify the behavior in the relevant guide and its source and test files. Check the [status](docs/Status.md) before treating a roadmap item as implemented.
2. Use invented inputs and keep exports, databases, reports, device screenshots, credentials, and pairing codes outside the checkout. Follow [Contributing](CONTRIBUTING.md#work-with-synthetic-data) and [Security](SECURITY.md) for reports.
3. Preserve the local history format, prior Saturday upgrade path, and paired device identifiers when changing compatibility. Keep the independent workout parser and workbook approval boundary described in the [design brief](docs/Design.md#bridge-and-later-phases).
4. Add focused synthetic coverage for changed behavior. Run the relevant Python or Swift checks, then reproduce [CI Verify](CONTRIBUTING.md#reproduce-ci-verify) when dependencies are available. Report checks that could not run.
5. Update the closest canonical guide when behavior, data rules, security, or verification changes. Explain behavior, evidence, and limits in the pull request. Inspect staged files and every commit for private material before sharing.

## Before merge

Follow the [release-ready main policy](docs/Decisions.md#release-ready-main). Keep your pull request up to date with main, resolve review conversations and leave the merge to the maintainer. CI Verify runs on pushes and pull requests. Require a passing check, independent review of the current changes and any device checks needed for stability. Resolve blockers and repeat affected checks after fixes. Record any remaining limits. A passing suite alone cannot establish physical device delivery or real export coverage.
