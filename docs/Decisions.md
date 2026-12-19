# Engineering decisions

Responsible role — project maintainers · Last reviewed — December 18, 2026

This page records durable choices and their review triggers. The [architecture](Architecture.md) shows the related code paths. The [design brief](Design.md) and behavior guides remain authoritative for user-facing details.

Each ID is stable. Dates show when each decision was documented. Earlier choices may predate their records.

## Local history and explicit evidence

**ID** — CAD-001 · **Status** — Active · **Recorded** — December 18, 2026.

**Decision** — Keep source exports unchanged, store normalized history on the Mac, and show coverage and source evidence with comparisons. Missing days remain unknown. A new complete manual export replaces its source family, while live HealthKit changes use their own precedence rules. See [History](History.md#what-happens-on-import).

**Why** — Repeated imports and corrections need predictable results without silently adding duplicate observations. A comparison needs visible provenance and gaps.

**Alternatives** — Adding all sources together or treating absent days as zero would make partial logging look complete. A hosted history would add an account and transfer boundary.

**Evidence** — [Review correction and coverage tests](../tests/test_review.py), [HealthKit precedence tests](../tests/test_healthkit.py), and [the source precedence rule](../cadence/store.py).

**Revisit when** — A new source supplies stable identity and correction semantics, or evidence shows the current coverage rule misrepresents a common record pattern.

## Separate workout workflow

**ID** — CAD-002 · **Status** — Updated by [CAD-005](#bundled-workout-log-parser) and [CAD-006](#mac-workout-export-controls) · **Recorded** — December 18, 2026.

**Decision** — Keep workout acquisition and coach workbook changes separate from the history importer. Initially the parser was loaded from an independent Bridge checkout. The Mac app now bundles the reader and can acquire a workout log in a separate step. See [Architecture](Architecture.md#data-flow) and the [design brief](Design.md#bridge-and-later-phases).

**Why** — Set comparisons require validated workout detail. Workbook writes require their own preview and explicit approval.

**Alternatives** — Parsing arbitrary CSV rows directly or writing workbooks during a health import would blur validation and approval boundaries.

**Evidence** — [Bridge correction and rollback test](../tests/test_workouts.py), [validated set adapter](../cadence/strength.py), and [read-only nutrition import](../cadence/nutrition.py).

**Revisit when** — A verified source can feed the existing workout interface with the same detail and safeguards.

## Counts-only verification result

**ID** — CAD-003 · **Status** — Active · **Recorded** — December 18, 2026.

**Decision** — Offer `python3 -B -m tools.verify --summary-json` as an optional version 1 result from the same synthetic suite and strict exit policy as the default command. The JSON contains only `version`, `outcome` with `passed`, `failed`, or `incomplete`, `tests_run`, `failures`, `errors`, and `skipped`. In version 1, `skipped` counts both skipped tests and expected failures, since neither establishes a passing assertion. Unexpected successes count as failures. It carries no test names, log text, paths, records, or platform metadata. A trusted runner supplies revision, timestamp, and exit status separately. See [the command and counts](../README.md#verification-summary).

**Why** — A small count result supports automated reporting without making test output or private data part of the machine-readable contract. The default human-readable check stays available.

**Alternatives** — Full unittest logs can expose fixture details and change format. Embedding revision or time in the verifier would mix runner evidence with suite results. A separate test run could disagree with the result being summarized.

**Evidence** — [Verifier implementation](../tools/verify.py), [isolated command tests](../tests/test_verify.py), [CI command](../.github/workflows/ci.yml), and [PR #4](https://github.com/joshuawyadao/Cadence/pull/4). The PR link identifies the proposed change. Hosted checks and review must be checked separately.

**Revisit when** — A consumer needs another field, the strict pass rule changes, or the suite gains output that requires a stronger privacy boundary. Change the version and document migration before extending the schema.

## Release-ready main

**ID** — CAD-004 · **Status** — Active · **Recorded** — December 18, 2026.

**Decision** — Route changes through a pull request. Keep the branch current with main, pass CI Verify, resolve review conversations and complete independent review of the final changes. The maintainer decides when to merge. Confirm required device behavior before merging affected changes.

**Why** — A contributor should be able to build from main while development continues on topic branches. Passing checks on an older base can miss integration problems.

**Enforcement** — GitHub requires the PR, current CI and resolved conversations, and blocks deletion and force pushes to main. Independent review and the maintainer’s decision are process requirements. The rule requires zero formal approving reviews so a sole maintainer can merge after those steps.

**Evidence** — [Main branch rules](https://github.com/joshuawyadao/Cadence/rules/29556364), [CI Verify](../.github/workflows/ci.yml) and [contributor checks](../CONTRIBUTING.md#reproduce-ci-verify).

**Revisit when** — The release process, maintainer team or required checks change.

## Bundled workout log parser

**ID** — CAD-005 · **Status** — Active · **Recorded** — December 18, 2026.

**Decision** — Ship the exercise log reader and read-only spreadsheet support with the Mac app. Compare the adapted code with a pinned upstream revision in CI. Keep the upstream license and provenance with the reader.

**Why** — The installed app needs to read verified history without relying on a developer checkout or an ambient Python path. This adds a maintenance obligation whenever the export format changes.

**Alternatives** — Requiring a separate working tree makes the app depend on local setup. Shipping the whole Bridge tool would bring unrelated workbook operations into the app.

**Evidence** — [Parser source and revision](../cadence/_bridge/PROVENANCE.md), [parity tests](../tests/test_bridge_parser.py), [archive checks](../tests/test_bridge_workspace.py) and [history recovery tests](../tests/test_bridge_sync.py).

**Revisit when** — The upstream parser changes, an export format changes or parity checks reveal a difference.

## Mac workout export controls

**ID** — CAD-006 · **Status** — Active · **Recorded** — December 18, 2026.

**Decision** — Offer history-only connection, navigation preview, explicit test export and an optional Saturday schedule. Keep preview free of export and scheduling side effects. Use the selected range. Verify the foreground app and the workout-only controls before acting. Only an explicit action may request screen access.

**Why** — Navigation can change with the installed app or permissions. A preview lets the user check the route and range. Requiring a successful test and explicit opt-in reduces unintended scheduled actions.

**Alternatives** — Manual archive import remains available for unsupported layouts. Blind clicks could trigger an unrelated export. Connecting a folder alone is insufficient permission to schedule an export.

**Evidence** — [UI guards](../tests/CheckMacroFactorExport.swift), [setup and scheduling](../tests/CheckWorkoutBridge.swift), [publication and retry](../tests/test_workout_export.py) and [paired review delivery](../tests/CheckPairedSync.swift).

**Revisit when** — Workouts changes its controls, a supported export API becomes available or scheduling conditions change. Verify the real flow with the [Mac checklist](Dashboard.md#export-workouts-from-the-mac) before relying on it.

## Workout ownership across versions

**ID** — CAD-007 · **Status** — Active · **Recorded** — December 18, 2026.

**Decision** — Allow Bridge to correct a conflicting date only while its source archive is present and the current workout snapshot matches the last verified Bridge snapshot. A refresh with unchanged inputs can establish that match for an older Bridge database.

**Why** — Older manual importers replace the workout file record and sets without clearing per-date sources. Reusing those sources could undo a manual correction after returning to a newer build.

**Alternatives** — Clearing sources on every launch would also block legitimate Bridge corrections. Guessing from identical sets would let a matching archive claim a manual date. When the previous source is uncertain, preserve conflicting rows for review.

**Evidence** — [Refresh transaction](../cadence/bridge_sync.py), [manual replacement](../cadence/store.py) and [rollback, migration and correction tests](../tests/test_bridge_sync.py).

**Revisit when** — The snapshot fingerprint changes or another writer can edit sets without replacing the workout file record.
