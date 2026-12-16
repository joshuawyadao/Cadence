// Compile with the native views and History.swift, excluding SaturdayApp.swift.
import SwiftUI

@main
struct CheckDashboard {
    @MainActor
    static func main() throws {
        let snapshot = try DashboardSnapshot.load(URL(fileURLWithPath: CommandLine.arguments[1]))
        precondition(snapshot.periods.map(\.id) == ["4", "12", "26", "all"])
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
        precondition(period.metrics["steps"]!.goalStatus(6000, period: period) == .met)
        precondition(period.metrics["steps"]!.goalStatus(7000, period: period) == .below)
        let thin = Trend(title: "Steps", unit: "count", source: "Test", prior: Summary(average: nil, days: 0),
                         recent: Summary(average: 3000, days: 1), weeks: [Summary(average: 3000, days: 1)],
                         dates: [], compare: false, withheld: 0)
        precondition(thin.goalStatus(7000, period: period) == .limited)
        precondition(Trend.duration(7.75) == "7 hr 45 min")
        precondition(Trend.duration(7.999) == "8 hr")
        checkTakeaways(period)
        var settings = CardSettings(raw: "invalid")
        precondition(settings.pins == ["weight", "steps", "sleep", "resting_hr"] && settings.stepGoal == nil)
        precondition(settings.secondary(Array(period.metrics.keys)) == ["expenditure", "calories", "protein"])
        precondition(period.expenditurePreview(pins: settings.pins)?.contains("kcal/day · Last 6 weeks") == true)
        settings.replace(at: 0, with: "steps")
        settings.replace(at: 1, with: "expenditure")
        settings.replace(at: 3, with: "unknown")
        settings.stepGoal = 6000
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
        _ = NSApplication.shared
        NSApp.finishLaunching()
        checkExpansionRow()
        for item in snapshot.periods {
            let content = DashboardContent(period: item, periods: snapshot.periods, width: 390,
                                           selection: .constant(item.id), expanded: .constant(true),
                                           settingsRaw: .constant(settings.raw), markersRaw: .constant(restored.raw))
                .frame(width: 390)
            let image = ImageRenderer(content: content).cgImage
            precondition(image?.width == 390 && (image?.height ?? 0) > 500)
        }
        for width in [1080, 390, 1000] {
            let custom = width == 1000
            let view = DashboardContent(period: period, periods: snapshot.periods, width: CGFloat(width),
                                        selection: .constant("12"), expanded: .constant(custom),
                                        settingsRaw: .constant(custom ? settings.raw : ""),
                                        markersRaw: .constant(custom ? restored.raw : ""))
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

    // Only the test process receives events. The fixture window stays transparent.
    @MainActor
    static func checkExpansionRow() {
        var expanded = false
        let binding = Binding(get: { expanded }, set: { expanded = $0 })
        let row = ExpansionRow(title: "Activity, nutrition & recovery", icon: "waveform.path.ecg",
                               expanded: binding, preview: "Estimated expenditure · 2,500 kcal/day · Last 6 weeks")
            .frame(width: 720, height: 46)
        let host = NSHostingView(rootView: row)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 46),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.alphaValue = 0
        window.orderFront(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
        host.layoutSubtreeIfNeeded()
        window.display()
        for x in [70, 300, 600, 700] {
            let old = expanded
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 23),
                                               modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil,
                                               eventNumber: 0, clickCount: 1, pressure: 1)!
                NSApp.sendEvent(event)
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.03))
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.04))
            precondition(expanded != old, "Disclosure did not toggle at x = \(x)")
        }
        window.orderOut(nil)
        print("Verified disclosure clicks on text, empty space, the estimate and the chevron.")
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
