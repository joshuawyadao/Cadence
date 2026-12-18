# Engineering decisions

Responsible role — project maintainers · Last reviewed — December 18, 2026

This page records durable choices and their review triggers. The [architecture](Architecture.md) shows the related code paths. The [design brief](Design.md) and behavior guides remain authoritative for user-facing details.

## Local history and explicit evidence

**Decision** — Keep source exports unchanged, store normalized history on the Mac, and show coverage and source evidence with comparisons. Missing days remain unknown. A new complete manual export replaces its source family, while live HealthKit changes use their own precedence rules. See [History](History.md#what-happens-on-import).

**Why** — Repeated imports and corrections need predictable results without silently adding duplicate observations. A comparison needs visible provenance and gaps.

**Alternatives** — Adding all sources together or treating absent days as zero would make partial logging look complete. A hosted history would add an account and transfer boundary.

**Revisit when** — A new source supplies stable identity and correction semantics, or evidence shows the current coverage rule misrepresents a common record pattern.

## Separate workout workflow

**Decision** — Use the public Bridge parser for set validation while keeping workout acquisition and coach workbook changes outside the history import. See [Architecture](Architecture.md#data-flow) and the [design brief](Design.md#bridge-and-later-phases).

**Why** — Set comparisons require validated workout detail. Workbook writes require their own preview and explicit approval.

**Alternatives** — Parsing arbitrary CSV rows directly or writing workbooks during a health import would blur validation and approval boundaries.

**Revisit when** — A verified source can feed the existing workout interface with the same detail and safeguards.

## Counts-only verification result

**Decision** — Offer `python3 -B -m tools.verify --summary-json` as an optional version 1 result from the same synthetic suite and strict exit policy as the default command. The JSON contains only `version`, `outcome` with `passed`, `failed`, or `incomplete`, `tests_run`, `failures`, `errors`, and `skipped`. It carries no test names, log text, paths, records, or platform metadata. A trusted runner supplies revision, timestamp, and exit status separately. See [the command and counts](../README.md#verification-summary).

**Why** — A small count result supports automated reporting without making test output or private data part of the machine-readable contract. The default human-readable check stays available.

**Alternatives** — Full unittest logs can expose fixture details and change format. Embedding revision or time in the verifier would mix runner evidence with suite results. A separate test run could disagree with the result being summarized.

**Revisit when** — A consumer needs another field, the strict pass rule changes, or the suite gains output that requires a stronger privacy boundary. Change the version and document migration before extending the schema.
