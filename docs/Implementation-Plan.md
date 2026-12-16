# Plan

Add incremental HealthKit updates to Saturday’s private history and return a refreshed review to iPhone during a user-started local transfer.

## Scope
- In: Phase 3A transactional updates, corrections, deletions and replay protection alongside full imports, plus Phase 3B read-only HealthKit access for weight, steps, sleep and resting heart rate and a one-use Mac connection.
- Out: Scheduled sync, hosted storage, HealthKit writes, MacroFactor automation, coach workflow changes and personal data in tests.

## Action items
- [x] Inspect the dashboard, SQLite and import contracts, existing verification and Apple’s HealthKit authorization, query and local networking guidance.
- [x] Add a versioned change batch, atomic SQLite history and revision updates, and explicit rules for overlap with historical Apple exports.
- [x] Test retries, corrections, deletions, partial access, invalid batches, source selection and unchanged manual imports using synthetic records.
- [x] Connect iPhone read authorization and anchored queries to the dashboard, protecting per-type progress until the Mac accepts an update.
- [x] Add a single-use local Mac receiver with a fresh certificate, a pairing secret and a validated review response. Keep manual review loading available.
- [x] Exercise the Swift and Python contract, lost acknowledgments, invalid pairing and a real encrypted loopback transfer with synthetic data.
- [ ] Update README.md, docs/Design.md, docs/History.md, docs/Dashboard.md and a focused sync guide covering setup, privacy, recovery and physical-device checks.
- [ ] Run python3 -B -m tools.verify with Bridge, the Swift checks, both Xcode builds, entitlement and signature checks and git diff --check. Record device-only limits.

## Open questions
- None
