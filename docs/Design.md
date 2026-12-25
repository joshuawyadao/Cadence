# Cadence design brief

**See the rhythm in your routine.**

Cadence brings training, nutrition, activity and recovery together for a weekly check-in. Each comparison should help the reader see a longer trend, inspect the evidence and prepare questions for a coach.

The white C frames seven gold-to-coral beats, one for each day. The sunrise over layered hills connects the mark to the weekly view. Use the mark and tagline on the opening screen, dashboard and offline review. Keep decorative waves separate from charts so readers can distinguish them from recorded data.

The Mac keeps a private local history. After [one-time pairing](HealthSync.md), the iPhone reads four optional HealthKit measures and automatically exchanges changes for the weekly review. The Mac app receives updates while running. The iPhone checks on activation and requests background delivery from HealthKit. It keeps protected query progress and the latest verified review for offline access. Either device can stop sync. No hosted service or cloud storage is required.

## Review and layout

- Default to 12 weeks. Offer 4 weeks, 26 weeks and all available history. The all-history range must grow with available data. Remember the range and expanded dashboard sections independently on each device.
- Compare the first and last equal halves of a weekly range. Omit a middle week when the range has an odd number of weeks.
- Offer a separate [calendar archive](Dashboard.md#calendar-reviews) for months, quarters, half-years and years. Keep real calendar boundaries even when they split a week. Show the overall logged-day average and compare equal numbers of days only in completed periods with enough evidence. Keep incomplete periods available as snapshots.
- Lead the native dashboard with weight, steps, sleep and resting heart rate. Let the reader pin and reorder four cards. Each comparable card shows a recent average, a weekly chart, a prior average and a signed change with units, with dates and logging coverage available for inspection.
- Give each measure its own consistent chart color. Beneath the chart, pair a symbol and text with green for meeting a personal target, red for missing it and gray for unset targets or insufficient data. Show a one-week snapshot when history is short and mark partial weeks.
- Allow a minimum, maximum or range for each measure. Compare the displayed average with the chosen target. Leave every measure neutral until the reader sets a target. Keep targets independent of card order and week markers.
- Keep calorie and protein intake in the expandable section by default. Make the entire row clickable and preview the recent estimated expenditure there when available.
- Preview one pinned observation on the dashboard. Open the [weekly recap](Dashboard.md#weekly-recap) with a snapshot of all four pinned averages, coverage and eligible changes. Link the observation to specific weeks and sources. Include logged training milestones and related changes with enough shared dates. Keep this comparison separate from the longer trends. Allow local flags for cuts, deloads, training blocks and travel without inferring that an event caused a change.
- Use simple typography, restrained colors, light and dark appearances, clear controls, and responsive phone and Mac layouts. Leave day pickers and training-volume cards off the home screen.
- Use standard SwiftUI controls and labels on both platforms. Cadence relies on the operating system for VoiceOver behavior. Custom VoiceOver integration and testing are outside the product scope.
- Avoid an overall health score. Keep limitations close to the relevant observation. Test whether a reader can grasp the main changes in five seconds.

## Strength view

Use an interactive front and back muscle map to summarize higher, unchanged, and lower loads across matched lifts. Pair color with symbols and text. Provide a named muscle selector and an equivalent list so the information remains available without using the map. Selecting a group should reveal its exercises, loads, percent changes, and session counts. Keep the four-day training goal secondary.

The proposed comparison matches an exercise by variant, logged base weight, and rep count. Match reported reps in reserve for the 4- and 12-week views. Disclose gaps in older effort records for the 26-week and all-history views. Choose one representative rep count per lift, favoring repeated sessions in both halves. For each date, take the heaviest matching standard set, then compare the median of those daily values between halves. Preserve variants, reps, and effort in the underlying records. Test these assumptions before treating the method as final.

Assign each lift one primary muscle group for display. Opposing changes within a group produce **Mixed**. Use **No match** when comparable history is insufficient. A change in one movement describes only that movement. Equipment, effort, and programming changes can affect logged load and should remain inspectable.

The dashboard week runs Sunday through Saturday. The coach workbook week runs Monday through Sunday. Label unfinished weeks clearly. An export taken on Saturday cannot establish whether every expected training session was logged.

## Data and evidence

Apple Health is the preferred aggregate when its coverage supports a metric. Keep a direct MacroFactor workout source for set-level detail. Candidate measures include weight, body fat, waist, calorie and macronutrient intake, estimated expenditure, steps, running distance and pace, workout frequency and duration, VO₂ max, sleep duration and consistency, resting heart rate, and heart rate variability. Verify fields, source, dates, units, and measurement methods before showing a trend. Keep scale estimates distinct from direct measurements and distinguish intake from expenditure.

Treat missing values as unknown. Unlogged food days are not zero-intake days. Deduplicate overlapping device records and repeated exports, including workouts present in multiple sources. Keep source identifiers, original timestamps, time zones, units, and import provenance. Define how corrections replace or coexist with earlier records. Leave source files unchanged and keep raw health data on the user's devices.

## First milestone

1. Inventory available historical exports and report coverage by metric and source, including units, date range, logged days, duplicates, and gaps. Import only project-relevant metrics.
2. Choose a local store and document record identity, source overlap, repeat imports, and corrections.
3. Build a repeatable read-only import from unchanged source files. Verify with synthetic fixtures that repeating an import leaves totals unchanged before using personal data.
4. Produce a real twelve-week summary through the latest suitable Saturday. Compare the first six weeks with the last six, identify partial weeks, and verify representative values against source exports.
5. Connect one real health trend and one matched lift to the layout when coverage permits. Report gaps and never substitute simulated data in a personal view.

If a complete Apple Health export is unavailable, continue with available MacroFactor files and synthetic import tests. State which export is needed for the remaining metrics and why.

## Bridge and later phases

MacroFactor Workout Bridge remains an independent local Mac utility for validated workout imports, workout history, and explicit coach workbook previews. Cadence keeps its confirmed workspace choice first. When unconnected, it suggests Bridge's saved workspace or a managed workspace beside a known installation. A stale saved path or ambiguous matches require a manual choice. Discovery does not import records. The user confirms a workspace in the Mac's MacroFactor sheet before Cadence verifies its archived exercise logs. Cadence checks for new archives while running, retains broader history, preserves repeated sets, and reports conflicting dates. Cadence can drive the signed-in Mac Workouts app through its English interface for a test or a scheduled export. The staged log is validated and published to Bridge's workout archive and manifest folders before the review refreshes. Cadence does not handle MacroFactor credentials. A future official source can feed the `WorkoutLogSource` interface after verification. No official API connection is assumed.

The sheet offers a history only connection without MacroFactor sign-in or Accessibility access. Connect & Test Sync first verifies the chosen workspace, then opens and navigates Workouts when permission is ready. Open export screen runs that navigation without saving or changing the selected range. Test, manual and scheduled exports share the same navigation. Labeled Accessibility controls are preferred. When More is unlabeled, optional ScreenCaptureKit access can read sidebar labels from the Workouts window with Vision, locally in memory, after the user explicitly requests macOS Screen & System Audio Recording permission. Scheduled runs never request permission. Unsupported layouts stop with a manual More fallback. Automated export requires a checked range and pound units. The user tests one export and verifies its latest date before explicitly enabling Saturday checks. The Mac must be awake, signed in and unlocked, with Cadence running and MacroFactor in front during export. A shared lock prevents overlapping runs with Workout Sync. Cadence pauses scheduled exports when it sees the Workout Sync weekly job. Manual export and Bridge intake remain available. Coach workbook changes require an explicit preview and approval before saving a copy.

The Saturday schedule uses [automatic catch-up](Dashboard.md#automatic-catch-up). If the desktop is unavailable at 8 AM local time, keep one pending export across sleep and relaunch. Show the reason for waiting. Bring Workouts forward once when the desktop and setup are ready, even days later. A failed attempt requires a manual retry or a new scheduled week. Disabling the schedule or disconnecting cancels pending work.

Use the [source panel](Dashboard.md#data-sources) to distinguish gaps in recorded activity from failed transfers. Show whether a successful sync received Health changes. Show dates for all sources, label saved files and keep recovery actions in the existing setup sheets. A rest week alone does not establish an export failure.

Automatic nutrition imports and configurable schedules are deferred under the [maintenance policy](Status.md#maintenance). Associations between health measures need cautious language and relevant context such as training phases, travel, or deloads.
