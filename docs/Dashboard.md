# Cadence dashboard

Cadence is a SwiftUI app for macOS 14+ and iOS 17+. It reads a private summary generated on the Mac. You can open the summary manually or receive it on iPhone during an [Apple Health sync](HealthSync.md).

## Upgrading from Saturday

Open `Cadence.xcodeproj` and keep the same signing team and bundle identifier on each device. Quit the earlier Mac app before opening Cadence. Keep the existing iPhone installation in place so the update retains local settings, saved reviews and sync progress. Check **Open Cadence when I log in** if you used the previous Mac login item.

Cadence opens the earlier `Saturday.json` until a new report is available for the same history. The next sync or import writes `Cadence.json` and `Cadence.html`. See [local history](History.md#where-reviews-live) for folder selection and the original reports.

## Mac

1. Open `Cadence.xcodeproj` in Xcode, choose the Cadence scheme and My Mac, then Run. The commands below are an optional local build alternative.
2. For automatic updates, choose **iPhone sync → Pair iPhone** and follow the [pairing guide](HealthSync.md). The Mac app includes the history code and uses an installed Python 3.11 or newer. **Open Cadence when I log in** is optional.
3. For manual imports, follow the [history guide](History.md). With an existing database, `python3 -m cadence` regenerates both reports. Use `--ending YYYY-MM-DD` to choose a past Saturday.
4. The Mac opens its current `Cadence.json` and refreshes it after a paired update. A new installation stores the file in `~/Library/Application Support/Cadence`. An existing Saturday database stays in its original folder. **Open summary** (⌘O) keeps another file on screen until you return to **Load latest local review** (⌘R). Reloading never runs an import.

### Connect Workout Bridge

1. For manual imports, add an exercise-log CSV or XLSX export in pounds to MacroFactor Workout Bridge and use its **Auto-load inboxes** or **Refresh inboxes** action to validate and archive it. An all-time export gives the broadest initial coverage. Cadence reads only Bridge's archived workout exports, so an unprocessed file in the inbox does not update Cadence.
2. In Cadence on Mac, choose **MacroFactor** from the toolbar or opening screen. The **MacroFactor Workouts** sheet suggests the folder saved by Bridge or a workspace beside a known installation. Cadence uses an existing connection first. Review the suggestion and choose **Connect history only** to add verified archives without Workouts or Accessibility access. For a test export, follow the steps below. If there is no suggestion, the saved folder has moved, or more than one workspace is found, choose **Choose folder…**. Use **Choose another folder…** to override a suggestion. You can select `local-data` or its parent. An empty managed workspace works for a first export. Cadence remembers the confirmed folder.
3. Cadence checks a connected folder at launch and about every two minutes while running. Choose **Refresh now** to check immediately. The sheet shows the latest workout, imported sets, training days and conflicting dates. If Cadence cannot verify an archive, review **Source status…** in Bridge and follow the [archive recovery steps](History.md#workout-bridge-archives). If you move a connected folder, choose **Disconnect** and then **Choose folder…**. Test the new connection before turning Saturday exports back on. Bridge can close after it archives an export.

### Export workouts from the Mac

1. Sign in to [MacroFactor Workouts](https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524) on an Apple silicon Mac running macOS 15 or later. Use English controls and pounds. Start on Dashboard with the sidebar visible. Cadence can also resume from More, Data Export or Granular Export.
2. In Cadence, open **MacroFactor** and review the Bridge folder. Use **Open settings…** if Accessibility needs approval. Enable Cadence under **Privacy & Security → Accessibility**. On some macOS versions this page is called **Device Control and Data Access**. Cadence checks again when you return.
3. If Workouts hides More from Accessibility, choose **Allow screen access…** to let Cadence find the label automatically. Approve Cadence in [Screen & System Audio Recording](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac) and relaunch if macOS asks. Cadence reads the Workouts sidebar locally in memory and saves no images. Without this optional permission, click **More** yourself and retry. Scheduled runs never request permission.
4. To check the range first, choose **Open export screen**. Cadence opens **More → Data Export → Granular Export** and scrolls to the workout log without exporting. Under **Logs**, choose **All Time** for full history. Cadence uses the selected range and never changes it.
5. Choose **Connect & Test Sync**, or **Test export** for an existing connection. Cadence verifies the workspace, navigates automatically and uses the dedicated **Export Workout Log** action. Leave Workouts in front until saving finishes.
6. Compare **Latest completed workout** with MacroFactor and check the dates and sets. After a successful test you can enable **Automatically export Saturdays at 8 AM**. Cadence uses the Mac’s local time and [catches up after a missed Saturday](#automatic-catch-up). **Export now** uses the same navigation for a manual retry or an earlier update.

You can leave timed holds and distance exercises in an **All Time** export. Cadence archives the full log. The strength review and **Latest completed workout** use [sets with positive reps](History.md#workout-bridge-archives). If the selected range contains only timed or distance exercises, choose a range that includes at least one completed rep.

After a sidebar click, **More** can include a settings row named **Dashboard**. Cadence recognizes that layout only when the expected settings labels are unique, one scroll area is visible and no dialog or later export action is in the way. If navigation stops, close any overlay, open **More** manually and retry **Open export screen**. If another control or the save dialog stops the test, let MacroFactor finish syncing and confirm the range and units. A failed attempt waits for a manual retry or the next Saturday. You can still archive a file yourself through Bridge. Turn off weekly sync in the separate Workout Sync helper before enabling Cadence’s schedule. Disconnecting Bridge stops Saturday exports.

Cadence keeps older training dates when a newer export covers fewer weeks and preserves repeated sets within a workout. For conflicting exports on the same date, it uses one date's set list and flags the conflict for review. Your paired iPhone receives the updated weekly review at its next successful sync. The review still ends on the most recent Saturday, so later workouts appear in the following review. **Disconnect** stops checks and retains workout history already imported into Cadence. It does not affect Bridge files or coach workbooks.

```sh
xcodebuild -project Cadence.xcodeproj -scheme Cadence -configuration Release \
  -destination 'platform=macOS' -derivedDataPath .build/DerivedData build
open .build/DerivedData/Build/Products/Release/Cadence.app
```

### Automatic catch-up

If your Mac is locked at 8 AM on Saturday and you unlock it on Tuesday, Cadence can bring Workouts to the front on Tuesday. Leave Workouts in front until the export finishes. Cadence checks at launch and about every two minutes while running. If you quit Cadence, it checks again when you reopen it.

- **Waiting for Mac to unlock** appears in MacroFactor setup and **Data sources** when a check finds an export due and the desktop unavailable. Cadence waits for an awake, signed-in, unlocked desktop. It never unlocks your Mac.
- **One export covers missed weeks.** Cadence uses the range already selected in Workouts. Choose **All Time** for full coverage. An export earlier on Saturday or a manual export while a run is pending counts for that week.
- **Exports paused** means the setup needs attention. Fix the issue and Cadence checks again. If an export actually starts and fails, use **Export now** to retry or wait for the next Saturday.
- Turning off the schedule or disconnecting Bridge cancels pending work. Turning it back on starts with the next scheduled time. An existing weekly schedule stays enabled on upgrade, with no backlog from prior weeks.

## iPhone

Choose an iPhone simulator in Xcode, or select your signing team for your own physical device. Run the Cadence target.

On a signed iPhone, use **Sync Apple Health** on the opening screen or the toolbar heart. Scan the code shown in the Mac app and choose **Pair and sync automatically**. The latest verified review opens on both devices and stays available offline on iPhone. Open the heart to see **Last sync**, **Sync now** or **Disconnect Mac**. See the [pairing guide](HealthSync.md) for background timing and recovery.

For a manual transfer, use **Choose summary** to open a copy of Cadence.json in Files. Compatible older Saturday.json files also open. Transfer only to a device you control and choose local storage for the copy. A manually opened file stays on screen for the session. Choose **Open synced review** in Apple Health to return to the paired review. All summaries pass the same coverage checks.

The summary contains personal information, including dates, source labels, weekly averages, training counts, exercise names, matched loads and the dates of new and previous workout bests. Keep it outside Git alongside the private database and HTML review. The app has no built-in sample history. An unreadable or incompatible file leaves the previous review intact. The private summary is generated with account-only permissions on the Mac. Protect any additional copies you make.

## Data sources

Expand **Data sources** below the dashboard header. Each row shows the latest record across your imported history and when the Mac last imported changes. A source date can fall after the Saturday shown on the charts. Changing the chart range leaves these dates alone. One recent reading does not guarantee complete coverage of every measure.

| Source | When Cadence flags older records | What to check |
| --- | --- | --- |
| Apple Health | Two or more calendar days | Open **Apple Health sync**. Check read access on iPhone and keep both devices on the same Wi-Fi. |
| MacroFactor Nutrition | More than seven calendar days | [Import an updated workbook](History.md#run-a-review) on the Mac. |
| MacroFactor Workouts | More than seven calendar days since a positive-rep set | Rest weeks are fine. For missing sessions, open **Workout setup** on Mac and check the latest successful export. |

A checkmark means the latest record is recent. A clock flags a gap or a future date. A triangle points to a sync or setup problem. Expand the row for the reason and next step. **No records** is neutral for an unused source. **Unknown** means the review lacks source dates. New imports or syncs upgrade older local reviews.

**Last sync** tracks a successful device exchange. When available, the [sync result](HealthSync.md) shows whether Apple Health data changed. A workout can reach your iPhone even when the result says **No changes to Health data**. **Bridge checked** tracks a successful archive check. A recent check can coexist with a failed or overdue export. On Mac, the panel also shows when a weekly export is waiting for unlock, paused or eight days past the last success. The panel never starts an export or changes a schedule.

A live review is behind when another Saturday has arrived. **Saved review** identifies a manually opened file. Its dates age against the viewing device’s local calendar, with live connection warnings and actions hidden. Return to the latest local review with **⌘R** on Mac or **Open synced review** on iPhone.

## Reading a review

Before displaying a review, Cadence checks that each measure’s logged dates are unique, fall within the period and match the day counts for each week and comparison period. It rejects comparisons without enough weekly evidence. If these checks fail, the previous review stays open.

- The dashboard starts at **12 weeks** and remembers your last range on this device. An unrecognized setting falls back to 12 weeks. **All** starts on the Sunday of the first recorded workout week through the selected Saturday. When workouts are absent, it starts with the earliest health record through that date. The middle week of an odd range appears in weekly evidence and is excluded from both comparison averages.
- **Data sources** (or **Saved review**), **Activity, nutrition & recovery** and **Training goal** start collapsed. Each remembers its own state across range changes and launches. Sheets and individual weeks open fresh.
- **Health & recovery** starts with weight, steps, sleep and resting heart rate. Choose **Customize → Cards** to change a card or move it with the arrows. Choosing a measure already pinned swaps the two cards. **Reset cards** restores the four defaults and keeps your targets. Save to apply changes.
- Select a health card for its source, usable dates, partial weeks and logged-day counts. Weekly lines break at gaps. Each card scales to its own observed range. A comparison needs records in at least half of each side’s weeks, rounded up. Otherwise the card shows the latest logged week. Missing values stay missing.
- Click anywhere on **Activity, nutrition & recovery** to expand or collapse it. Estimated expenditure comes first, followed by calorie intake and protein, when available and unpinned. A comparable expenditure trend also shows its recent daily average on the collapsed row.
- The strength counts refer to lifts. The four- and twelve-week views match reps in reserve. The longer views match reps without requiring effort, since older effort records can be sparse. Exercise and base weight must still match. Read the [comparison method](History.md) for how dates and medians are chosen.
- Select a body region or use the named menu or List. One primary muscle is estimated per exercise using common movement terms. Cadence looks for whole words such as “row” and “rows” so “narrow grip” alone cannot classify a lift as a back exercise. Unrecognized names appear under Other in the list and menu. Additional weighted exercises that meet the comparison rules remain visible. Opposing changes produce Mixed. No match means there is too little comparable evidence. Limited matches show a single-date warning.
- The goal counts weeks with at least four distinct logged training days. The dashboard uses Sunday through Saturday. Coach weeks remain Monday through Sunday. Cadence does not change workouts or coach workbooks.

## Calendar reviews

Choose **Calendar reviews** below **Data sources**. The sheet starts with the most recent finished month with records, or the current month if that is all you have. Use the arrows for adjacent recorded periods, or open the date menu to jump. Switch between **Month**, **Quarter**, **Half-year** and **Year** to explore the same point in history. Closing the sheet preserves your weekly range.

The large value is the average over all logged days in the displayed dates. The colored strip shows where records exist. Expand **Source and dates** to inspect the source, withheld count, logged dates and coverage in each half. A signed change compares the two half-period averages. The [calendar rules](History.md#calendar-periods) explain middle days, source choices, sparse data and snapshots through Saturday.

Available pinned measures appear first. Expand **Training days logged**, **Matched lifts** or **Week markers** when present. Markers belong to the period containing their week-ending Saturday. Markers and pins stay on this device. Calendar reviews leave weekly targets unchanged.

The button appears when the summary contains a calendar period with usable records. An older file still opens in the weekly view. Generate a new review on Mac or sync again with the updated Mac app to get the archive. The paired iPhone keeps it available offline.

## Personal targets

Choose **Customize → Targets**, or select the status beneath a chart to put that measure first in the editor. Set **At least**, **At most** or **Range** and enter the values in the units shown. For durations, enter hours and minutes such as 7:30 or decimal hours such as 7.5. Range endpoints count as on target. Choose **No target** to remove one setting or **Clear targets** to clear the measures available in this review. **Save** applies changes. **Cancel** discards them.

Each indicator compares the displayed average, rounded to the precision shown, with the current target. For example, a 12-week comparison uses the last six weeks. A snapshot uses its logged week. The chart keeps its own color even when the indicator changes.

| Indicator | Meaning |
| --- | --- |
| Green check · On target | The average meets the minimum, stays under or at the maximum, or falls inside the range. |
| Red down arrow · Below target | The average falls short of the minimum or lower bound. |
| Red up arrow · Above target | The average exceeds the maximum or upper bound. |
| Gray · No target set | No target has been chosen for this measure. |
| Gray · Limited data | The review is partial, the final week has no readings, units differ, or the displayed average covers fewer than five logged days per week on average. |

Existing daily steps goals carry forward as minimums. Other targets start unset. Reordering or unpinning a card preserves its target. Current targets apply to historical views too. Marking a cut or deload leaves targets unchanged.

## Weekly recap

Open **Weekly recap** above the cards to see the exact weeks, logged dates, averages and source behind it. It uses the last two weeks in the selected report, even when you open a past report. Comparing them requires at least five logged days in each and a finished final week. The longer card comparisons use the separate rules above.

**Weekly snapshot** lists the four pins in card order when any pin has data in the final week. Each row shows its average per logged day, day count and change from the week before when eligible. Small changes appear even below the headline thresholds. Sleep changes use minutes and body fat changes use percentage points. Missing days never count as zero. A training-only recap skips the snapshot.

Cadence divides the size of each qualifying change by its display threshold and shows the largest result among pinned measures. For example, steps must change by at least 500 per day and 8%, sleep by 15 minutes, resting heart rate by 2 bpm or weight by 1 lb. These are display choices for picking a single observation. They have no clinical meaning. If no change qualifies, Cadence shows a dated average for a pinned measure with the most logged days in the final week. If a file lacks a week completion flag, the recap labels that uncertainty and shows only a snapshot. When no pin has data, a completed week with logged workouts can still show a training recap. Otherwise the recap is hidden.

**Related changes** appear only alongside a qualifying comparison. Cadence checks the other pins plus sleep, resting heart rate, heart rate variability, steps, calorie intake, protein and estimated expenditure. It shows up to two changes ranked by the same method. Each must share at least five logged dates with the lead measure in **each** week. Each average still uses its own logged days. Read **Dates and sources** to see the difference. A change in sleep, intake or training during the same week cannot explain another change on its own.

**Training** uses the full imported workout history through the report’s Saturday, even in the four-week view. Expand a streak to see each week and its number of distinct logged training days. A streak needs at least two consecutive weeks with four or more days, ending in the final week. A week below four or with no logs ends the count. A gap can reflect missing records.

A [new logged best](History.md#weekly-workout-bests) shows the load and date, previous high, exercise, base weight, reps, reps in reserve and number of earlier matching days. Check the single-day warning when evidence is limited. A partial final week has no recap milestones. The strength section still compares medians over the selected range.

### Week markers

Open **Week markers**, choose **Add** or **Edit** and select a cut, deload, new training block or travel. Uncheck a marker to remove it. Save to show a flag on every health chart and the label beside that week’s evidence. Markers leave calculations unchanged.

The app chooses the recap on the device using the private summary. It stores the range, dashboard section choices, four pins, optional targets and markers in local app preferences. Markers follow the week-ending Saturday across ranges and files opened on that device. Keep this in mind if showing someone another summary. These preferences stay separate from the database, HTML report and Cadence.json. The app does not sync them between devices. The original HTML report retains its own layout.

## Verification

Run `python3 -m unittest discover -v` in the [history environment](History.md). With Xcode installed, `sh tests/check_dashboard.sh` builds a local Swift check, decodes an invented review and renders synthetic layouts at desktop and phone widths. It writes previews to a temporary directory. The iOS simulator target can also be built with the following command.

```sh
xcodebuild -project Cadence.xcodeproj -scheme Cadence -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/DerivedData \
  build
```

Keep simulator signing enabled so Xcode embeds the simulated app identifier and HealthKit entitlements. Run `sh tests/check_paired_sync.sh` and `sh tests/check_health_sync.sh` for encrypted transfers with synthetic changes. Verify HealthKit background delivery on a physical device.

Run `sh tests/check_workout_bridge.sh` to simulate missed Saturdays and relaunches. Verify the [installed Saturday schedule](#verify-a-saturday-export) separately.

The Mac check delivers clicks directly to an offscreen panel for charts, target indicators and the full disclosure row. It checks the recap’s Return shortcut, saved pin changes across all four ranges, steps migration, target editing and removal, inclusive boundaries, time entry, chart colors, marker removal across ranges, weekly comparisons and incomplete histories. It also loads one-week and odd-length histories and verifies that contradictory dates, counts and comparisons are rejected.

The [calendar checks](../tests/CheckCalendarReviews.swift) cover period selection, pinned order, week-ending markers, the Done shortcut, narrow layouts, legacy files and invalid calendar evidence. The paired check reads calendar averages and workout dates from the offline cache.

The [recap checks](../tests/CheckWeeklyRecap.swift) cover pin order, weekly change units and rounding, overlapping dates, insufficient coverage, incompatible units, workout-only weeks, streaks across ranges and synthetic recap layouts. The decoder accepts earlier files and allows multiple lifts on one day. It rejects duplicate bests for the same exercise, base, reps and effort, more distinct best dates than logged training days in any week, and inconsistent training counts across overlapping weeks in new summaries.

Run `sh tests/check_dashboard.sh --iphone` for the [isolated simulator check](../tests/CheckRecapIOS.swift). It opens and dismisses both reviews through the dashboard’s accessibility controls. It hosts the complete detail views separately to check offscreen rows, sources, markers, both best dates and all five weeks of an expandable streak. Calendar checks switch between all four lengths, browse adjacent months and expand matched lifts. A second launch checks the saved range, all three dashboard sections, the synthetic offline cache and the updated pin in dark mode with increased contrast and maximum Dynamic Type. The test checks accessible text and horizontal bounds but cannot judge visual clarity.

On a physical iPhone, open a synced review, go offline and reopen it. Compare a weekly observation, a completed month and an in-progress period with the Mac. Check dates, sources and training counts. Use the [pairing checklist](HealthSync.md#verify) for changes to physical HealthKit delivery.

On Mac, check keyboard focus through both review sheets, including the calendar menu, evidence disclosures and Done. For broader dashboard changes, also compare a selected muscle in both Map and List.

### Verify a Saturday export

1. After a [verified test and opt-in](#export-workouts-from-the-mac), check the selected range, pounds, dates and sets. Note **Last successful export** in **Data sources**. Leave Cadence running and lock the Mac across Saturday at 8 AM local time. An earlier Saturday export already covers that week.
2. Unlock the Mac when ready. Let Workouts stay in front during the export. Confirm one new **Last successful export** and the expected latest workout date. Avoid a manual export during this check.
3. Wait for **Bridge checked** to advance again, normally after about two minutes. Confirm that Workouts does not launch another export and that **Last successful export** stays unchanged.
4. After the next paired sync, compare the workout date on the iPhone and Mac. If there was a change, verify the updated review reached the phone. An identical log can verify the export but leaves delivery of changed content untested.
