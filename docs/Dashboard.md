# Saturday dashboard

Saturday is a SwiftUI app for macOS 14+ and iOS 17+. It reads a private summary generated on the Mac. It has no network service or live HealthKit connection.

## Mac

1. Follow the [history guide](History.md) to import exports. With an existing Saturday database, run `python3 -m saturday` in this checkout to regenerate both reports. Use `--ending YYYY-MM-DD` to choose a past Saturday.
2. Open `Saturday.xcodeproj` in Xcode, choose the Saturday scheme and My Mac, then Run. For a local command-line build, use the commands below.
3. The local Mac build opens `~/Library/Application Support/Saturday/Saturday.json`. Use **Open summary** (⌘O) for another file. **Load latest local review** (⌘R) returns to the default file after a new import. Reloading never runs an import.

```sh
xcodebuild -project Saturday.xcodeproj -scheme Saturday -configuration Release \
  -destination 'platform=macOS' -derivedDataPath .build/DerivedData build
open .build/DerivedData/Build/Products/Release/Saturday.app
```

## iPhone

Choose an iPhone simulator in Xcode, or select your signing team for your own physical device. Run the Saturday target. Use **Choose summary** to open a copy of Saturday.json in Files. Transfer only to a device you control and choose local storage for the copy. A manually opened file stays in memory for that session. Reopen it after relaunching. There is no automatic device transfer.

The summary contains personal information, including dates, source labels, weekly averages, training counts, exercise names and matched loads. Keep it outside Git alongside the private database and HTML review. The app has no built-in sample history. An unreadable or incompatible file leaves the previous review intact. The private summary is generated with account-only permissions on the Mac. Protect any additional copies you make.

## Reading a review

- The dashboard starts at **12 weeks**. **All** starts on the Sunday of the first recorded workout week through the selected Saturday. When workouts are absent, it starts with the earliest health record through that date. The middle week of an odd range appears in weekly evidence and is excluded from both comparison averages.
- **Health & recovery** starts with weight, steps, sleep and resting heart rate. Choose **Customize** to change a card or move it with the arrows. Choosing a measure already pinned swaps the two cards. Save to apply changes. **Reset to defaults** restores the four cards and clears the optional target when saved.
- Select a health card for its source, usable dates, partial weeks and logged-day counts. Weekly lines break at gaps. Each card scales to its own observed range. A comparison needs records in at least half of each side’s weeks, rounded up. Otherwise the card shows the latest logged week. Missing values stay missing.
- Click anywhere on **Activity, nutrition & recovery** to expand or collapse it. Estimated expenditure comes first, followed by calorie intake and protein, when available and unpinned. A comparable expenditure trend also shows its recent daily average on the collapsed row.
- Chart colors identify measures. An optional daily steps target adds a text label to the steps card. Green means the displayed average met the target and red means it fell short. The label stays neutral for partial reviews or when the displayed period averages fewer than five logged days per week. Leave the field blank to remove the target.
- The strength counts refer to lifts. The four- and twelve-week views match reps in reserve. The longer views match reps without requiring effort, since older effort records can be sparse. Exercise and base weight must still match. Read the [comparison method](History.md) for how dates and medians are chosen.
- Select a body region or use the named menu or List. One primary muscle is estimated per exercise using common movement terms. Unrecognized names appear under Other in the list and menu. Additional weighted exercises that meet the comparison rules remain visible. Opposing changes produce Mixed. No match means there is too little comparable evidence. Limited matches show a single-date warning.
- The goal counts weeks with at least four distinct logged training days. The dashboard uses Sunday through Saturday. Coach weeks remain Monday through Sunday. Saturday does not change workouts or coach workbooks.

## Weekly takeaway and context

Select the observation above the cards to see the exact weeks, logged dates, averages and source behind it. It uses the last two weeks in the selected report, even when you open a past report. Comparing them requires at least five logged days in each and a finished final week. The longer card comparisons use the separate rules above.

Saturday divides the size of each qualifying change by its display threshold and shows the largest result among pinned measures. For example, steps must change by at least 500 per day and 8%, sleep by 15 minutes, resting heart rate by 2 bpm or weight by 1 lb. These are display choices for picking a single observation. They have no clinical meaning. If no change qualifies, Saturday shows a dated average for a pinned measure with the most logged days in the final week. If none has data that week, the observation is omitted.

Open **Week markers**, choose **Add** or **Edit** and select a cut, deload, new training block or travel. Uncheck a marker to remove it. Save to show a flag on every health chart and the label beside that week’s evidence. Markers leave calculations unchanged.

The app calculates the takeaway locally. It stores the four pins, optional goal and markers in local app preferences. Markers follow the week-ending Saturday across ranges and files opened on that device. Keep this in mind if showing someone another summary. These preferences stay separate from the database, HTML report and Saturday.json. The app does not sync them between devices. The original HTML report retains its own layout.

## Verification

Run `python3 -m unittest discover -v` in the [history environment](History.md). With Xcode installed, `sh tests/check_dashboard.sh` builds a local Swift check, decodes an invented review and renders synthetic layouts at desktop and phone widths. It writes previews to a temporary directory. The iOS simulator target can also be built with the following command.

```sh
xcodebuild -project Saturday.xcodeproj -scheme Saturday -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/DerivedData \
  CODE_SIGNING_ALLOWED=NO build
```

The native check also exercises clicks on the disclosure text, empty space, estimate and chevron in a transparent AppKit test window. It checks pin swaps, goal status, marker removal across ranges, weekly comparisons and short or incomplete histories using synthetic inputs.

For a manual check, switch periods, compare a weekly observation with its evidence, change a pin, add and remove a week marker, and compare a selected muscle in both Map and List. Check very large text, keyboard navigation and VoiceOver on the target devices.
