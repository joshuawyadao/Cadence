# Plan

Let an opted-in Mac catch up on a missed Saturday workout export when the desktop is available again, even days later.

## Scope
- In: Local Saturday scheduling, persistent eligibility across sleep and relaunch, one pending export, Mac status and synthetic checks.
- Out: Unlocking the Mac, changing permissions or live settings, new export formats, pairing changes, background services and coach workbook writes.

## Action items
- [x] Trace the Saturday window, activation checks, workspace preferences and existing test and opt-in gates.
- [x] Derive the latest due Saturday at 8 AM local time and persist a start boundary so turning on exports never triggers a run for a past week.
- [x] Reuse the launch and periodic checks to catch up once when eligible, preserving foreground checks, manual retries and duplicate protection.
- [x] Show “Waiting for Mac to unlock” in workout setup and Data sources, keeping saved reviews and iPhone status independent.
- [x] Test locked sessions, relaunch, missed weeks, local time changes, failures, manual exports, cancellation, older preferences and status priority.
- [x] Update README, Dashboard, Design, Architecture and Status with timing, recovery and device verification limits.
- [x] Run the Bridge, dashboard, MacroFactor and paired sync checks, strict Python verification and isolated Mac and iPhone Simulator builds.
- [x] Review scoped changes and save the branch without interacting with a signed-in account.

All 99 strict Python tests passed with the pinned Bridge parser. The synthetic Bridge, dashboard, navigation, paired sync and one-time sync checks passed. The Mac Release build passed signature verification and the iPhone Simulator build succeeded. A signed-in export and a real lock and unlock still need [device verification](Dashboard.md#verification).

## Open questions
- None.
