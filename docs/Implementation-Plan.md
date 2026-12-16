# Plan

Let Saturday pair an iPhone and Mac once, discover the trusted Mac locally and refresh both reviews automatically while keeping manual transfers available.

## Scope
- In: In-app pairing, persistent device-only credentials, an app-managed Mac receiver with optional launch at login, iPhone foreground and HealthKit-triggered sync, offline review access, retry and disconnect controls.
- Out: Cloud services, remote sync outside the local network, guaranteed iOS background timing, HealthKit writes and workout automation.

## Action items
- [x] Inspect the current transfer, history, dashboard, verification and Apple platform contracts.
- [x] Add a bounded, authenticated local connection with Bonjour discovery and a one-time pairing exchange that retires the displayed secret.
- [x] Bundle the existing local history engine for the Mac app, validate revisions and avoid generating new history on unchanged checks.
- [x] Restore trusted connections on launch, allow revocation, show status and refresh the Mac review after accepted updates.
- [x] Add foreground retries and HealthKit background delivery with safe completions, protected iPhone review caching and manual fallback.
- [x] Test repeat sync without a code, stale and mismatched credentials, lost responses, offline recovery and revocation with synthetic inputs.
- [x] Update README.md, CONTRIBUTING.md and docs/HealthSync.md, Dashboard.md, History.md and Design.md with setup, privacy and limits.
- [x] Run tools.verify with Bridge, Swift checks, both Xcode builds, signature and entitlement checks and git diff --check. Record physical-device limits.

## Verification
- All 41 Python tests passed with Bridge, including the isolated Mac history entry point. Compilation, dependency checks and whitespace checks passed.
- The paired, one-time transfer and dashboard Swift checks passed. These used synthetic data, local network connections, temporary storage and an in-memory pairing store.
- The macOS Release and iOS Simulator Debug builds passed signature checks. Verified the Mac-only history files, Bonjour declarations and simulated iPhone HealthKit and background delivery entitlements.
- Checked the iPhone setup screen in a temporary simulator and decoded a synthetic QR code from the rendered Mac pairing sheet in memory.
- Physical-device checks remain for camera scanning, HealthKit authorization and background delivery, Keychain persistence, discovery between devices and login launch. See [the pairing guide](HealthSync.md#verify).

## Open questions
- None
