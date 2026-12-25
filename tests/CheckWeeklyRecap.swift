import SwiftUI

extension CheckDashboard {
    @MainActor
    static func renderRecap(_ snapshot: DashboardSnapshot, markers: WeekMarkers, folder: URL) throws {
        let period = snapshot.periods[1]
        let recap = WeeklyRecap(period: period, history: snapshot.periods.last!,
                                bests: snapshot.weeklyBests!, pins: CardSettings.defaults)!
        precondition(recap.related.contains { $0.key == "calories" })
        precondition(markers.tags(ending: Day.adding(-7, to: recap.end)) == [.cut, .deload])
        let sheet = WeeklyRecapSheet(recap: recap, period: period, markers: markers)
        let window = testWindow(for: NSHostingView(rootView: sheet))
        defer { window.orderOut(nil) }
        let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: window.windowNumber, context: nil,
                                     characters: "\r", charactersIgnoringModifiers: "\r",
                                     isARepeat: false, keyCode: 36)!
        precondition(window.performKeyEquivalent(with: enter), "Recap did not handle the Done shortcut")
        for width in [320, 390, 510] {
            let content = WeeklyRecapDetails(recap: recap, period: period, markers: markers)
                .padding(20).frame(width: CGFloat(width)).background(Color.surface)
                .environment(\.colorScheme, width == 390 ? .dark : .light)
                .environment(\.dynamicTypeSize, width == 320 ? .accessibility2 : .large)
            guard let image = ImageRenderer(content: content).cgImage, image.width == width, image.height > 450,
                  let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("Cannot render weekly recap") }
            try bytes.write(to: folder.appendingPathComponent("recap-\(width).png"))
        }
    }

    static func checkRecap(_ snapshot: DashboardSnapshot) {
        let four = snapshot.periods[0]
        let history = snapshot.periods.last!
        let bests = snapshot.weeklyBests!
        precondition(bests.count == 1)
        let best = bests[0]
        precondition(best.name == "Cable Row" && best.prior == 90 && best.recent == 95)
        precondition(best.priorN == 11 && best.recentDay == Day.adding(-5, to: four.end))
        let recap = WeeklyRecap(period: four, history: history, bests: bests, pins: CardSettings.defaults)!
        precondition(recap.lead?.key == "steps" && recap.bests.count == 1)
        precondition(recap.goalWeeks == [4, 4, 4, 4, 4]) // Includes a week outside the four-week view.
        precondition(recap.preview?.contains("5-week") == true)

        var settings = CardSettings(raw: "")
        settings.replace(at: 1, with: "calories")
        let savedPins = CardSettings(raw: settings.raw).pins
        for range in snapshot.periods {
            let changed = WeeklyRecap(period: range, history: history, bests: bests, pins: savedPins)!
            precondition(changed.lead?.key == "calories", "New pin must drive the recap in \(range.id)")
            precondition(changed.related.map(\.key) == ["steps", "sleep"], "Recalculate context after repinning")
            precondition(changed.lead?.evidenceWeeks == (range.weeks - 2)..<range.weeks)
            precondition(changed.goalWeeks == recap.goalWeeks && changed.bests.first?.priorDay == best.priorDay,
                         "Changing pins or ranges must retain full-history milestones")
        }

        func training(_ counts: [Int], partial: Bool? = false) -> WeeklyRecap? {
            let range = ReviewPeriod(id: "all", start: Day.adding(1 - counts.count * 7, to: four.end),
                                     end: four.end, training: counts, effort: false, partial: partial,
                                     metrics: [:], lifts: [])
            return WeeklyRecap(period: range, history: range, bests: [], pins: CardSettings.defaults)
        }
        precondition(training([4, 0, 5, 4])?.goalWeeks == [4, 5])
        precondition(training([4, 3, 4])?.goalWeeks == [4])
        precondition(training([1])?.snapshot.isEmpty == true)
        precondition(training([1])?.headline == "1 training day logged")
        precondition(training([4, 0]) == nil && training([0]) == nil)
        precondition(training([4, 4], partial: true) == nil && training([4], partial: nil) == nil)
        let onlyBests = WeeklyRecap(period: four, history: history, bests: bests, pins: [])!
        precondition(onlyBests.headline.contains("Cable Row") && onlyBests.lead == nil)

        let start = Day.adding(-13, to: four.end)
        func metric(_ from: Double, _ to: Double, _ unit: String, offset: Int = 0, days: Int = 5) -> Trend {
            let dates = [0, 7].flatMap { week in
                (0..<days).map { Day.adding(week + offset + $0, to: start) }
            }
            let prior = Summary(average: from, days: days)
            let recent = Summary(average: to, days: days)
            return Trend(title: "Test", unit: unit, source: "Example", prior: prior, recent: recent,
                         weeks: [prior, recent], dates: dates, compare: true, withheld: 0)
        }
        func health(_ metrics: [String: Trend], partial: Bool? = false, pins: [String] = ["steps"]) -> WeeklyRecap? {
            let range = ReviewPeriod(id: "all", start: start, end: four.end, training: [0, 0],
                                     effort: false, partial: partial, metrics: metrics, lifts: [])
            precondition(range.isConsistent)
            return WeeklyRecap(period: range, history: range, bests: [], pins: pins)
        }
        let steps = metric(5000, 5500, "count")
        let sleep = metric(7, 6.5, "h")
        let metrics = ["steps": steps, "sleep": sleep, "protein": metric(90, 120, "g"),
                       "resting_hr": metric(60, 62, "bpm"), "hrv": metric(50, 65, "ms", offset: 1)]
        let changes = health(metrics)!
        precondition(changes.lead?.key == "steps")
        precondition(changes.related.map(\.key) == ["protein", "sleep"])
        precondition(changes.related.last!.headline.contains("30 min less"))
        let pinned = health(metrics, pins: ["sleep", "steps", "body_fat", "weight"])!
        precondition(pinned.snapshot.map(\.key) == ["sleep", "steps", "body_fat", "weight"])
        precondition(pinned.snapshot[0].average == "6 hr 30 min" &&
                     pinned.snapshot[0].change == "-30 min" &&
                     pinned.snapshot[0].coverage == "5/7 logged days")
        precondition(pinned.snapshot[1].change == "+500 steps")
        precondition(pinned.snapshot[2].average == "No logged days" &&
                     pinned.snapshot[2].change == "No comparison")
        precondition(health(["steps": steps, "body_fat": metric(20, 19.5, "%")],
                            pins: ["steps", "body_fat"])!.snapshot[1].change == "-0.5 percentage points")
        precondition(health(["steps": metric(5000, 5000, "count"), "sleep": sleep],
                            pins: ["steps", "sleep"])!.snapshot[0].change == "Unchanged")
        precondition(health(["weight": metric(150.004, 150.106, "lb")],
                            pins: ["weight"])!.snapshot[0].change == "+0.1 lb")
        precondition(health(["weight": metric(150.006, 150.004, "lb")],
                            pins: ["weight"])!.snapshot[0].change == "Unchanged")
        let sparse = health(["steps": steps, "protein": metric(90, 120, "g", days: 4)],
                            pins: ["steps", "protein"])!
        precondition(sparse.snapshot[1].average == "120 g" &&
                     sparse.snapshot[1].coverage == "4/7 logged days" &&
                     sparse.snapshot[1].change == "Limited data")
        precondition(health(metrics, partial: true, pins: ["steps"])!.snapshot[0].change ==
                     "Partial week")
        precondition(health(metrics, partial: nil, pins: ["steps"])!.snapshot[0].change ==
                     "Week completion unknown")
        let oneWeekStart = Day.adding(-6, to: four.end)
        let oneWeekSummary = Summary(average: 5500, days: 5)
        let oneWeekTrend = Trend(title: "Steps", unit: "count", source: "Example",
                                 prior: Summary(average: nil, days: 0), recent: oneWeekSummary,
                                 weeks: [oneWeekSummary],
                                 dates: (0..<5).map { Day.adding($0, to: oneWeekStart) },
                                 compare: false, withheld: 0)
        let oneWeek = ReviewPeriod(id: "all", start: oneWeekStart, end: four.end,
                                   training: [0], effort: false, partial: false,
                                   metrics: ["steps": oneWeekTrend], lifts: [])
        precondition(oneWeek.isConsistent)
        precondition(WeeklySnapshotRow(key: "steps", period: oneWeek).change == "No previous week")
        let noRecent = Trend(title: "Steps", unit: "count", source: "Example",
                             prior: Summary(average: 5000, days: 5),
                             recent: Summary(average: nil, days: 0),
                             weeks: [Summary(average: 5000, days: 5), Summary(average: nil, days: 0)],
                             dates: (0..<5).map { Day.adding($0, to: start) },
                             compare: false, withheld: 0)
        precondition(health(["steps": noRecent, "sleep": sleep],
                            pins: ["steps", "sleep"])!.snapshot[0].average == "No logged days")
        precondition(health(metrics, pins: ["sleep", "steps"])?.lead?.key == "sleep")
        precondition(health(["steps": steps, "sleep": metric(7, 6.5, "h", offset: 2)])!.related.isEmpty)
        precondition(health(["steps": steps, "sleep": metric(7, 6.5, "min")])!.related.isEmpty)
        precondition(health(["steps": steps, "sleep": metric(7, 7.2, "h")])!.related.isEmpty)
        precondition(health(["steps": metric(1000, 3000, "count", days: 4), "sleep": sleep])!.related.isEmpty)
        precondition(health(metrics, partial: true)!.related.isEmpty)
        precondition(health(metrics, partial: nil)!.lead?.evidenceWeeks.count == 1)
        precondition(health(["sleep": sleep]) == nil)
        print("Verified weekly bests, streaks, training-only recaps, pinned changes and shared coverage.")
    }
}
