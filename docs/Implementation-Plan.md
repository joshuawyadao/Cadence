# Plan

Rebrand the weekly dashboard as Cadence with “See the rhythm in your routine” across the apps, offline review, tools and docs while keeping existing history and paired devices connected.

## Scope
- In: Cadence app and project names, visual identity, setup, reports, CLI, compatibility, tests, docs and GitHub repository rename.
- Out: Device installation, personal data changes, new metrics, changes to week boundaries or pairing protocols.

## Action items
- [x] Map product references separately from calendar Saturdays, private files, Apple identifiers and pairing contracts.
- [x] Add Cadence report names and CLI behavior, reuse existing history in place and guard both generations of private files.
- [x] Design a Cadence mark, app icons and matching native and offline headers with the chosen tagline.
- [x] Rename the Xcode project, app, Python command and package, and update setup, accessibility, permission strings, bundling and CI.
- [x] Retain existing signing and network identifiers, the old command and support for previous summaries. Test fresh and existing installations with synthetic data.
- [x] Update README.md, CONTRIBUTING.md and docs/Dashboard.md, Design.md, History.md and HealthSync.md with the identity, commands and upgrade behavior.
- [x] Verify Python with Bridge, Swift dashboard and transfer checks, both Xcode builds, compiled icons, signing, responsive previews, local links and the Git diff.
- [x] Rename the existing GitHub repository to Cadence and update the local origin and SECURITY.md link.
- [x] Verify the repository ID, visibility, default branch, branch tips, redirect and documentation links.

## Verification
- The repository retained its ID, public visibility, default branch and branch tips through the rename. The old URL redirects to Cadence and private vulnerability reporting remains enabled. This documentation and remote change required no new application tests.
- All 44 Python tests passed with Bridge. The Swift dashboard, paired sync and one-time transfer checks passed. Upgrade fixtures verified both CLI names, old summary fallback, in-place history and separate databases.
- Verified the macOS Release and iOS Simulator Debug builds, signatures, display names, icon files, simulator HealthKit entitlements, Bonjour identifiers and bundled history engine.
- Checked the iPhone simulator launch screen, synthetic native dashboards, offline report at desktop and narrow widths, SVG, 11 icon variants, local links, dependencies and Git whitespace.
- No personal history or device settings were changed. An actual device upgrade, Keychain access and login launch still need confirmation on the original signed installations.

## Open questions
- None
