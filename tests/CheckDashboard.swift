// Compile with the native views and History.swift, excluding CadenceApp.swift.
import SwiftUI

@main
struct CheckDashboard {
    @MainActor
    static func main() throws {
        let snapshot = try DashboardSnapshot.load(URL(fileURLWithPath: CommandLine.arguments[1]))
        precondition(snapshot.periods.map(\.id) == ["4", "12", "26", "all"])
        precondition(DashboardOverview.selectedPeriod("unknown", in: snapshot.periods)?.id == "12")
        for period in snapshot.periods {
            precondition(DashboardOverview.selectedPeriod(period.id, in: snapshot.periods)?.id == period.id)
        }
        let period = snapshot.periods[1]
        precondition(period.weeks == 12 && period.half == 6 && period.effort)
        precondition(snapshot.periods[3].effort == false)
        precondition(period.groups.allSatisfy { period.statuses[$0] != nil })
        print("Decoded four periods. \(period.metrics.count) metrics and \(period.lifts.count) matched lifts in twelve weeks.")
        guard CommandLine.arguments.count == 3 else { return }
        // Only request screenshots with the synthetic fixture produced by the test script.
        precondition(period.statuses["Chest"] == "Mixed")
        precondition(period.statuses["Calves"] == "No match")
        precondition(period.statuses["Back"] == "Higher")
        precondition(period.metrics["steps"]?.compare == true)
        precondition(period.metrics["weight"]?.compare == false)
        precondition(period.metrics["sleep"]!.recent.average! > 7)
        let minimum = MetricTarget(mode: .atLeast, value: 6000, unit: "count")
        precondition(period.metrics["steps"]!.targetStatus(minimum, period: period) == .met)
        let higher = MetricTarget(mode: .atLeast, value: 7000, unit: "count")
        precondition(period.metrics["steps"]!.targetStatus(higher, period: period) == .below)
        let thin = Trend(title: "Steps", unit: "count", source: "Test", prior: Summary(average: nil, days: 0),
                         recent: Summary(average: 3000, days: 1), weeks: [Summary(average: 3000, days: 1)],
                         dates: [], compare: false, withheld: 0)
        precondition(thin.targetStatus(higher, period: period) == .limited)
        precondition(Trend.duration(7.75) == "7 hr 45 min")
        precondition(Trend.duration(7.999) == "8 hr")
        checkTakeaways(period)
        checkRecap(snapshot)
        var settings = CardSettings(raw: "invalid")
        precondition(settings.pins == ["weight", "steps", "sleep", "resting_hr"] && settings.targets.isEmpty)
        precondition(settings.secondary(Array(period.metrics.keys)) == ["expenditure", "calories", "protein"])
        precondition(period.expenditurePreview(pins: settings.pins)?.contains("kcal/day · Last 6 weeks") == true)
        settings.replace(at: 0, with: "steps")
        settings.replace(at: 1, with: "expenditure")
        settings.replace(at: 3, with: "unknown")
        checkTargets(period, minimum)
        settings.targets = [
            "steps": minimum,
            "sleep": MetricTarget(mode: .range, value: 8, upper: 9, unit: "h"),
            "weight": MetricTarget(mode: .range, value: 162, upper: 168, unit: "lb"),
            "resting_hr": MetricTarget(mode: .atMost, value: 60, unit: "bpm"),
            "expenditure": MetricTarget(mode: .atLeast, value: 2500, unit: "kcal")
        ]
        precondition(settings.pins == ["steps", "expenditure", "sleep", "resting_hr"])
        precondition(period.expenditurePreview(pins: settings.pins) == nil)
        precondition(settings.secondary(Array(period.metrics.keys)) == ["calories", "protein", "weight"])
        precondition(CardSettings(raw: settings.raw) == settings)
        precondition(CardSettings(raw: #"{"pins":["steps","steps","weight","sleep"]}"#).pins == CardSettings.defaults)
        var markers = WeekMarkers(raw: "invalid")
        let first = Day.adding(6, to: period.start)
        let recent = Day.adding(-7, to: period.end)
        markers.toggle(.cut, ending: first)
        markers.toggle(.deload, ending: recent)
        markers.toggle(.cut, ending: recent)
        let restored = WeekMarkers(raw: markers.raw)
        precondition(restored.inPeriod(period) == [0: [.cut], 10: [.cut, .deload]])
        precondition(restored.inPeriod(snapshot.periods[0]) == [2: [.cut, .deload]])
        markers.toggle(.cut, ending: recent)
        markers.toggle(.deload, ending: recent)
        precondition(WeekMarkers(raw: markers.raw).inPeriod(period) == [0: [.cut]])
        print("Checked pins, target storage, weekly changes, sparse and partial weeks, and dated markers.")
        let folder = URL(fileURLWithPath: CommandLine.arguments[2])
        try checkUpgrade(in: folder, fixture: URL(fileURLWithPath: CommandLine.arguments[1]))
        try checkSummaryCoverage(in: folder)
        _ = NSApplication.shared
        #if !FOREGROUND_CHECKS
        precondition(NSApp.activationPolicy() == .prohibited && !NSApp.isActive)
        #endif
        NSApp.finishLaunching()
        try checkCalendar(snapshot, folder: folder)
        try checkSources(snapshot, folder: folder)
        try renderRecap(snapshot, markers: restored, folder: folder)
        checkExpansionRow()
        checkCardActions(period, minimum)
        for item in snapshot.periods {
            let content = DashboardContent(period: item, periods: snapshot.periods, bests: snapshot.weeklyBests ?? [], width: 390,
                                           selection: .constant(item.id), expanded: .constant(true),
                                           settingsRaw: .constant(settings.raw), markersRaw: .constant(restored.raw),
                                           sources: snapshot.sources, activity: nil, openSettings: { _ in },
                                           calendarReviews: snapshot.calendarReviews)
                .frame(width: 390)
            let image = ImageRenderer(content: content).cgImage
            precondition(image?.width == 390 && (image?.height ?? 0) > 500)
        }
        settings.pins = CardSettings.defaults
        for width in [1080, 390, 1000, 1090] {
            let custom = width == 1000
            let view = DashboardContent(period: period, periods: snapshot.periods, bests: snapshot.weeklyBests ?? [], width: CGFloat(width),
                                        selection: .constant("12"), expanded: .constant(custom),
                                        settingsRaw: .constant(width == 1080 ? "" : settings.raw),
                                        markersRaw: .constant(custom ? restored.raw : ""),
                                        sources: snapshot.sources, activity: SyncActivity(), openSettings: { _ in },
                                        calendarReviews: snapshot.calendarReviews)
                .frame(width: CGFloat(width))
                .background(Color.surface)
                .environment(\.colorScheme, width == 390 ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            guard let image = renderer.cgImage,
                  let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("Cannot render dashboard") }
            try bytes.write(to: folder.appendingPathComponent("layout-\(width).png"))
        }
    }

    static func checkUpgrade(in folder: URL, fixture: URL) throws {
        let files = FileManager.default
        let current = folder.appending(path: "Cadence")
        let previous = folder.appending(path: "Saturday")
        let summary = current.appending(path: "Cadence.json")
        let upgraded = previous.appending(path: "Cadence.json")
        let legacy = previous.appending(path: "Saturday.json")
        func selected() -> URL { DashboardSnapshot.localReview(in: folder) }
        precondition(selected() == summary)
        try files.createDirectory(at: previous, withIntermediateDirectories: true)
        try files.copyItem(at: fixture, to: legacy)
        precondition(selected() == legacy)
        try Data().write(to: previous.appending(path: "history.sqlite"))
        precondition(selected() == legacy)
        _ = try DashboardSnapshot.load(selected())
        try files.copyItem(at: fixture, to: upgraded)
        precondition(selected() == upgraded)
        try files.createDirectory(at: current, withIntermediateDirectories: true)
        try Data().write(to: current.appending(path: "history.sqlite"))
        precondition(selected() == summary)
        print("Verified new, upgraded and separate Mac review paths.")
    }

    static func checkSummaryCoverage(in folder: URL) throws {
        for weeks in [1, 5] {
            let file = folder.appendingPathComponent("valid-\(weeks).json")
            let snapshot = try DashboardSnapshot.load(file)
            precondition(snapshot.weeklyBests == nil)
            precondition(snapshot.periods.last?.weeks == weeks, "Wrong all-history length for \(weeks) weeks")
        }
        let shared = try DashboardSnapshot.load(folder.appendingPathComponent("valid-shared-session.json"))
        precondition(shared.weeklyBests?.count == 5, "Different matches may share a training day")
        for name in ["overcount", "missing-dates", "duplicate-date", "wrong-week", "one-week", "sparse-comparison",
                     "recent_day", "prior_day", "prior_n", "recent", "rir", "partial-best", "training-overlap",
                     "duplicate-best", "prior-dates", "recent-dates"] {
            do {
                _ = try DashboardSnapshot.load(folder.appendingPathComponent("invalid-\(name).json"))
                preconditionFailure("Accepted inconsistent \(name) coverage")
            } catch CocoaError.fileReadCorruptFile {
                continue
            }
        }
        print("Verified one-week and odd ranges and rejected inconsistent summary coverage.")
    }

    static func checkTargets(_ period: ReviewPeriod, _ minimum: MetricTarget) {
        let legacy = CardSettings(raw: #"{"pins":["steps","weight","sleep","resting_hr"],"stepGoal":6000}"#)
        precondition(legacy.pins.first == "steps" && legacy.targets == ["steps": minimum])
        precondition(CardSettings(raw: legacy.raw) == legacy)
        precondition(TargetDraft(minimum).target(unit: "count") == minimum)
        precondition(Set(CardSettings.supported.map { MetricStyle.forKey($0).color }).count == CardSettings.supported.count)

        var draft = TargetDraft()
        precondition(draft.error(unit: "h") == nil)
        draft.mode = .range
        draft.value = "7:31"
        draft.upper = "8.5"
        let sleep = draft.target(unit: "h")!
        precondition(TargetDraft(sleep).value == "7:31" && TargetDraft(sleep).upper == "8:30")
        precondition(TargetDraft(sleep).target(unit: "h") == sleep)
        let edited = legacy.applying(["sleep": draft], metrics: period.metrics)!
        precondition(edited.pins == legacy.pins && edited.targets == ["steps": minimum, "sleep": sleep])
        let cleared = edited.applying(["steps": TargetDraft()], metrics: period.metrics)!
        precondition(CardSettings(raw: cleared.raw).targets == ["sleep": sleep])
        precondition(legacy.targets == ["steps": minimum])
        for upper in ["", "6", "7:31", "7:60", "24:01", "7.501", "-8", "nan"] {
            draft.upper = upper
            precondition(draft.error(unit: "h") != nil && draft.target(unit: "h") == nil,
                         "Accepted invalid sleep upper bound '\(upper)'")
            precondition(legacy.applying(["sleep": draft], metrics: period.metrics) == nil,
                         "Saved invalid sleep upper bound '\(upper)'")
        }
        draft.mode = .atLeast
        if let separator = Locale.current.groupingSeparator, !separator.isEmpty {
            draft.value = "6\(separator)000"
            precondition(draft.target(unit: "count") == minimum)
            draft.value = "6\(separator)00"
            precondition(draft.target(unit: "count") == nil)
        }
        for (unit, value) in [("count","0"), ("count","100001"), ("count","7.5"), ("count","1e3"),
                              ("%","101"), ("lb","161.101"), ("h","7:5"), ("bpm","-1"), ("g","")] {
            draft.value = value
            precondition(draft.error(unit: unit) != nil && draft.target(unit: unit) == nil,
                         "Accepted invalid \(unit) target '\(value)'")
        }
        for (unit, value) in [("count","7500"), ("%","15.4"), ("lb","161.12"), ("h","7.5"), ("mi","1.25")] {
            draft.value = value
            precondition(draft.error(unit: unit) == nil && draft.target(unit: unit) != nil,
                         "Rejected valid \(unit) target '\(value)'")
        }

        func measurement(_ value: Double, unit: String = "h", days: Int = 7, stale: Bool = false) -> Trend {
            let source = Summary(average: value, days: days)
            let gap = Summary(average: nil, days: 0)
            return Trend(title: "Sample", unit: unit, source: "Test", prior: gap, recent: source,
                         weeks: stale ? [source, gap] : [source], dates: [], compare: false, withheld: 0)
        }
        let maximum = MetricTarget(mode: .atMost, value: 60, unit: "bpm")
        precondition(measurement(60.03, unit: "bpm").targetStatus(maximum, period: period) == .met)
        precondition(measurement(60.1, unit: "bpm").targetStatus(maximum, period: period) == .above)
        precondition(measurement(5999.5, unit: "count").targetStatus(minimum, period: period) == .met)
        precondition(measurement(7.5).targetStatus(sleep, period: period) == .below)
        precondition(measurement(451.0 / 60, days: 5).targetStatus(sleep, period: period) == .met)
        precondition(measurement(8.5).targetStatus(sleep, period: period) == .met)
        precondition(measurement(8.6).targetStatus(sleep, period: period) == .above)
        precondition(measurement(8).targetStatus(nil, period: period) == .unset)
        precondition(measurement(8).targetStatus(minimum, period: period) == .limited)
        precondition(measurement(8, stale: true).targetStatus(sleep, period: period) == .limited)
        precondition(measurement(8, days: 4).targetStatus(sleep, period: period) == .limited)
        let partial = ReviewPeriod(id: "all", start: Day.adding(-6, to: period.end), end: period.end,
                                   training: [0], effort: false, partial: true, metrics: [:], lifts: [])
        precondition(measurement(8).targetStatus(sleep, period: partial) == .limited)
        print("Verified target migration, clearing, validation, inclusive bounds, coverage and fixed chart colors.")
    }

    @MainActor
    static func testWindow(for host: NSView) -> NSWindow {
        let frame = NSRect(origin: .zero, size: host.fittingSize)
        #if FOREGROUND_CHECKS
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.alphaValue = 0
        window.orderFront(nil)
        #else
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.contentView = host
        window.alphaValue = 0
        window.hidesOnDeactivate = false
        window.ignoresMouseEvents = true
        window.hasShadow = false
        let right = NSScreen.screens.map { $0.frame.maxX }.max() ?? 0
        window.setFrameOrigin(NSPoint(x: right + 5000, y: 0))
        precondition(NSScreen.screens.allSatisfy { !$0.frame.intersects(window.frame) })
        window.orderBack(nil)
        precondition(!NSApp.isActive && window.alphaValue == 0)
        #endif
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
        return window
    }

    @MainActor
    static func checkCardActions(_ period: ReviewPeriod, _ minimum: MetricTarget) {
        var evidence = 0
        var edits = 0
        let card = TrendCard(key: "steps", trend: period.metrics["steps"], period: period, compact: false,
                             target: minimum, marked: [:], showEvidence: { evidence += 1 }, editTarget: { edits += 1 })
            .frame(width: 250)
        let host = NSHostingView(rootView: card)
        let window = testWindow(for: host)
        click(window, x: 72, y: 20)
        precondition(edits == 1 && evidence == 0)
        click(window, x: 72, y: 110)
        precondition(edits == 1 && evidence == 1)
        window.orderOut(nil)
        print("Verified separate chart evidence and target actions.")
    }

    // Only the test process receives events. The fixture window stays transparent.
    @MainActor
    static func checkExpansionRow() {
        var expanded = false
        let binding = Binding(get: { expanded }, set: { expanded = $0 })
        let row = ExpansionRow(title: "Activity, nutrition & recovery", icon: "waveform.path.ecg",
                               expanded: binding, preview: "Estimated expenditure · 2,500 kcal/day · Last 6 weeks")
            .frame(width: 720, height: 46)
        let host = NSHostingView(rootView: row)
        let window = testWindow(for: host)
        host.layoutSubtreeIfNeeded()
        window.display()
        for x in [70, 300, 600, 700] {
            let old = expanded
            click(window, x: x, y: 23)
            precondition(expanded != old, "Disclosure did not toggle at x = \(x)")
        }
        window.orderOut(nil)
        print("Verified disclosure clicks on text, empty space, the estimate and the chevron.")
    }

    @MainActor
    private static func click(_ window: NSWindow, x: Int, y: Int) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y),
                                           modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil,
                                           eventNumber: 0, clickCount: 1, pressure: 1)!
            #if FOREGROUND_CHECKS
            NSApp.sendEvent(event)
            #else
            window.sendEvent(event)
            precondition(!NSApp.isActive)
            #endif
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.03))
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.04))
    }

    static func checkTakeaways(_ period: ReviewPeriod) {
        let weekly = WeeklyTakeaway.make(period: period, pins: CardSettings.defaults)
        precondition(weekly?.key == "steps" && weekly!.headline.contains("more steps"))
        precondition(weekly?.evidenceWeeks == 10..<12)
        precondition(weekly!.detail.contains("Jun 22, 2024") && weekly!.detail.contains("Jun 29, 2024"))
        precondition(WeeklyTakeaway.make(period: period, pins: ["weight"])?.key == "weight")
        precondition(WeeklyTakeaway.make(period: period, pins: ["absent"]) == nil)

        func sleep(_ prior: Int, _ latest: Int, partial: Bool = false) -> WeeklyTakeaway? {
            let a = Summary(average: prior == 0 ? nil : 7.5, days: prior)
            let b = Summary(average: latest == 0 ? nil : 7.0, days: latest)
            let trend = Trend(title: "Sleep by interval end date", unit: "h", source: "Test",
                              prior: a, recent: b, weeks: [a, b], dates: [], compare: false, withheld: 0)
            let range = ReviewPeriod(id: "all", start: Day.adding(-13, to: period.end), end: period.end,
                                     training: [0, 0], effort: false, partial: partial, metrics: ["sleep": trend], lifts: [])
            return WeeklyTakeaway.make(period: range, pins: ["sleep"])
        }
        precondition(sleep(5, 5)!.headline.contains("30 min less"))
        precondition(sleep(4, 7)!.headline.contains("7 hr"))
        precondition(sleep(0, 7)!.detail.contains("Week ending"))
        precondition(sleep(7, 1)!.detail.contains("limited data"))
        precondition(sleep(7, 7, partial: true)!.detail.contains("partial week"))
        precondition(sleep(7, 7, partial: true)!.evidenceWeeks == 1..<2)
        precondition(sleep(7, 0) == nil)
    }
}
