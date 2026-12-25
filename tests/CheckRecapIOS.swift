// Built only into the disposable simulator test app. No access to real Health data.
import SwiftUI

@main
struct RecapChecks: App {
    var body: some Scene {
        WindowGroup { RecapScenario() }
    }
}

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

private struct RecapScenario: View {
    @State private var snapshot: DashboardSnapshot?
    @State private var details = false
    @State private var calendarDetails = false
    @AppStorage("overviewSettings") private var settings = ""
    @AppStorage("weekMarkers") private var markers = ""
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geometry in
            if let snapshot {
                let period = snapshot.periods[1]
                let bests = snapshot.weeklyBests ?? []
                if calendarDetails {
                    // Mount the full review content to inspect rows below the sheet's viewport.
                    if let reviews = snapshot.calendarReviews {
                        CalendarReviewBrowser(reviews: reviews, settings: CardSettings(raw: settings),
                                              markers: WeekMarkers(raw: markers))
                            .padding(16).frame(width: geometry.size.width)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if details {
                    // Host the entire scroll content so the test can inspect offscreen rows too.
                    if let recap = WeeklyRecap(period: period, history: snapshot.periods.last!,
                                               bests: bests, pins: CardSettings(raw: settings).pins) {
                        WeeklyRecapDetails(recap: recap, period: period, markers: WeekMarkers(raw: markers))
                            .padding(20).frame(width: geometry.size.width)
                    }
                } else {
                    DashboardOverview(snapshot: snapshot, width: geometry.size.width, activity: nil,
                                      openSettings: { _ in })
                        .frame(width: geometry.size.width).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task {
            let offline = CommandLine.arguments.contains("--offline")
            let output = URL.documentsDirectory.appending(path: offline ? "offline" : "initial")
            do {
                try await check(offline: offline)
                try "PASS".write(to: output, atomically: true, encoding: .utf8)
            } catch {
                try? "FAIL \(error)".write(to: output, atomically: true, encoding: .utf8)
            }
        }
    }

    private func check(offline: Bool) async throws {
        let folder = try HealthSync.storage()
        if !offline {
            let fixture = Bundle.main.url(forResource: "fixture", withExtension: "json")!
            let review = try JSONSerialization.jsonObject(with: Data(contentsOf: fixture))
            let receipt = try JSONSerialization.data(withJSONObject: ["revision": "synthetic", "review": review])
            try receipt.write(to: folder.appending(path: "latest"), options: [.atomic, .completeFileProtection])
        }
        let saved = try HealthSync.cachedReview(in: folder)
        snapshot = saved
        guard size == (offline ? .accessibility5 : .large),
              scheme == (offline ? .dark : .light),
              contrast == (offline ? .increased : .standard) else {
            throw Failure("Unexpected simulator display settings \(size), \(scheme), \(contrast)")
        }
        try await checkPreferences(restored: offline)
        if offline {
            let range = try await element("12 weeks", trait: .button)
            _ = range.accessibilityActivate()
            try await wait("restore 12-week fixture") { labels().contains { $0.contains("First 6 weeks") } }
        }
        let lead = offline ? "209 kcal higher" : "more steps per logged day"
        let button = try await element(lead, trait: .button)
        guard button.accessibilityHint?.contains("recap") == true else { throw Failure("Missing recap hint") }
        _ = button.accessibilityActivate()
        _ = try await element("Weekly recap", trait: .header)
        let done = try await element("Done", trait: .button)
        _ = done.accessibilityActivate()
        try await wait("recap sheet to close") {
            let text = labels()
            return !text.contains("Done") && text.contains { $0.contains(lead) }
        }

        if !offline {
            var flags = WeekMarkers(raw: markers)
            flags.toggle(.deload, ending: Day.adding(-7, to: saved.periods[1].end))
            markers = flags.raw
        }
        details = true
        _ = try await element("Weekly snapshot", trait: .header)
        _ = try await element("Dates and sources", trait: .header)
        let streak = try await element("5 weeks in a row", trait: .button)
        let text = labels()
        let snapshotChange = offline ? "+209 kcal" : "+1,239 steps"
        for value in [lead, snapshotChange, "7/7 logged days", "Jun 22, 2024 · Deload", "New logged best · Cable Row", "95 lb · Jun 24, 2024",
                      "Previous best · 90 lb on May 20, 2024", "11 earlier matching days",
                      "8 reps · 2 reps in reserve · Base 0 lb", "6,421 steps", "7,660 steps",
                      "Jun 16, Jun 17, Jun 18, Jun 19, Jun 20, Jun 21, Jun 22",
                      "Jun 23, Jun 24, Jun 25, Jun 26, Jun 27, Jun 28, Jun 29",
                      "Apple Health · Sample", "7 hr 35 min", "7 hr 55 min", "7/7 days"] {
            guard text.contains(where: { $0.contains(value) }) else { throw Failure("Missing evidence \(value)") }
        }
        guard !text.contains(where: { $0.hasPrefix("Week ending ") }) else { throw Failure("Initially expanded") }
        _ = streak.accessibilityActivate()
        try await wait("streak dates to expand") {
            let weeks = labels().filter { $0.hasPrefix("Week ending ") }
            return weeks == [29, 22, 15, 8, 1].map { "Week ending Jun \($0), 2024 · 4 days" }
        }
        try checkLayout()
        let expanded = try await element("5 weeks in a row", trait: .button)
        _ = expanded.accessibilityActivate()
        try await wait("streak to collapse") {
            let text = labels()
            return text.contains("Dates and sources") && !text.contains { $0.hasPrefix("Week ending ") }
        }
        details = false
        if !offline {
            var cards = CardSettings(raw: settings)
            cards.replace(at: 1, with: "calories")
            settings = cards.raw
            _ = try await element("209 kcal higher", trait: .button)
        }
        try await checkCalendar(offline: offline)
        if !offline {
            calendarDetails = false
            let sections = ["Saved review", "Activity, nutrition & recovery", "Training goal"]
            for title in sections {
                let control = try await element(title, trait: .button)
                _ = control.accessibilityActivate()
                try await wait("expand " + title) { isExpanded(title) }
            }
            let range = try await element("4 weeks", trait: .button)
            _ = range.accessibilityActivate()
            try await wait("range change") { labels().contains { $0.contains("First 2 weeks") } }
            try await checkPreferences(restored: true)
        }
    }

    private func isExpanded(_ title: String) -> Bool {
        guard let window else { return false }
        return elements(in: window).contains {
            $0.accessibilityLabel?.hasPrefix(title) == true && $0.accessibilityValue == "Expanded"
        }
    }

    private func checkPreferences(restored: Bool) async throws {
        let range = try await element(restored ? "4 weeks" : "12 weeks", trait: .button)
        guard range.accessibilityTraits.contains(.selected) else { throw Failure("Wrong dashboard range") }
        for title in ["Saved review", "Activity, nutrition & recovery", "Training goal"] {
            let control = try await element(title, trait: .button)
            guard control.accessibilityValue == (restored ? "Expanded" : "Collapsed") else {
                throw Failure("Wrong disclosure state for " + title)
            }
        }
    }

    private func checkCalendar(offline: Bool) async throws {
        let button = try await element("Calendar reviews", trait: .button)
        _ = button.accessibilityActivate()
        _ = try await element("Calendar reviews", trait: .header)
        let done = try await element("Done", trait: .button)
        _ = done.accessibilityActivate()
        try await wait("calendar sheet to close") { !labels().contains("Done") }
        if !offline {
            var flags = WeekMarkers(raw: markers)
            flags.toggle(.deload, ending: Day.iso.date(from: "2024-05-04")!)
            markers = flags.raw
        }
        calendarDetails = true
        _ = try await element("May 2024", trait: .button)
        let previous = try await element("Previous review", trait: .button)
        _ = previous.accessibilityActivate()
        _ = try await element("April 2024", trait: .button)
        let next = try await element("Next review", trait: .button)
        _ = next.accessibilityActivate()
        _ = try await element("May 2024", trait: .button)
        for (name, title) in [("Quarter", "Q2 2024"), ("Half-year", "Jan–Jun 2024"),
                              ("Year", "2024"), ("Month", "May 2024")] {
            let control = try await element(name, trait: .button)
            _ = control.accessibilityActivate()
            try await wait("show " + title) { labels().contains(title) }
        }
        _ = try await element("Daily averages", trait: .header)
        let flags = try await element("Week markers", trait: .button)
        _ = flags.accessibilityActivate()
        try await wait("markers") { labels().contains { $0.contains("Deload") } }
        let lifts = try await element("Matched lifts", trait: .button)
        _ = lifts.accessibilityActivate()
        try await wait("lifts") { labels().contains { $0.contains("Cable Row") } }
        let evidence = try await element("Source and dates", trait: .button)
        _ = evidence.accessibilityActivate()
        try await wait("source") { labels().contains { $0.contains("Apple Health · Sample") } }
        try checkLayout()
    }

    private func checkLayout() throws {
        guard let window = window else { throw Failure("No test window") }
        for row in elements(in: window) {
            let rect = row.accessibilityFrame
            guard !rect.isEmpty, rect.minX >= -1, rect.maxX <= window.bounds.width + 1 else {
                throw Failure("Unexpected horizontal layout \(row.accessibilityLabel ?? "?") \(rect)")
            }
        }
    }

    private var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    private func elements(in node: NSObject) -> [NSObject] {
        if node.isAccessibilityElement { return [node] }
        if let children = node.accessibilityElements as? [NSObject], !children.isEmpty {
            return children.flatMap { elements(in: $0) }
        }
        return (node as? UIView)?.subviews.flatMap { elements(in: $0) } ?? []
    }

    private func labels() -> [String] {
        window.map { elements(in: $0).compactMap(\.accessibilityLabel) } ?? []
    }

    private func element(_ text: String, trait: UIAccessibilityTraits) async throws -> NSObject {
        for _ in 0..<50 {
            if let window, let result = elements(in: window).first(where: {
                $0.accessibilityTraits.contains(trait) && $0.accessibilityLabel?.contains(text) == true
            }) { return result }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw Failure("Missing \(text) in \(labels().prefix(12))")
    }

    private func wait(_ action: String, until ready: () -> Bool) async throws {
        for _ in 0..<50 {
            if ready() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw Failure("Timed out waiting for \(action) in \(labels().prefix(12))")
    }
}
