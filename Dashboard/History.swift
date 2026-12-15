import Foundation

struct DashboardSnapshot: Decodable {
    let version: Int
    let periods: [ReviewPeriod]

    static func load(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .formatted(Day.iso)
        let snapshot = try decoder.decode(Self.self, from: Data(contentsOf: url))
        guard snapshot.version == 1, snapshot.periods.map(\.id) == ["4", "12", "26", "all"],
              let end = snapshot.periods.first?.end,
              snapshot.periods.allSatisfy({ $0.end == end && $0.isConsistent }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return snapshot
    }
}

enum Day {
    // Calendar dates from exports must not shift when the viewing time zone changes.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    static func formatter(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = pattern
        return f
    }
    static let iso = formatter("yyyy-MM-dd")
    static let short = formatter("MMM d")
    static let long = formatter("MMM d, yyyy")
    static func adding(_ days: Int, to date: Date) -> Date {
        date.addingTimeInterval(Double(days) * 86400)
    }
    static func range(_ start: Date, _ end: Date) -> String {
        let format = calendar.isDate(start, equalTo: end, toGranularity: .year) ? short : long
        return format.string(from: start) + " – " + long.string(from: end)
    }
}

struct ReviewPeriod: Decodable, Identifiable {
    let id: String
    let start, end: Date
    let training: [Int]
    let effort: Bool
    let partial: Bool?
    let metrics: [String: Trend]
    let lifts: [Lift]
    var weeks: Int { training.count }
    var half: Int { weeks / 2 }
    var isConsistent: Bool {
        weeks > 0 && (id == "all" || Int(id) == weeks)
        && Day.adding(weeks * 7 - 1, to: start) == end
        && Day.calendar.component(.weekday, from: end) == 7
        && training.allSatisfy { (0...7).contains($0) }
        && metrics.values.allSatisfy { trend in
            trend.weeks.count == weeks && trend.weeks.contains { $0.average != nil }
            && trend.weeks.allSatisfy { (0...7).contains($0.days) && ($0.days == 0) == ($0.average == nil) }
            && (!trend.compare || (trend.prior.average != nil && trend.recent.average != nil))
        }
        && lifts.allSatisfy { $0.prior > 0 && $0.recent > 0 && $0.priorN > 0 && $0.recentN > 0 }
    }
    var interval: String { Day.range(start, end) }
    var groups: [String] {
        let regions = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Forearms",
                       "Abs", "Quads", "Hamstrings", "Glutes", "Adductors", "Calves"]
        return regions + Set(lifts.map(\.group)).subtracting(regions).sorted()
    }
    var statuses: [String: String] {
        Dictionary(uniqueKeysWithValues: groups.map { group in
            let values = lifts.filter { $0.group == group }.map(\.direction)
            let changed = Set(values).subtracting(["Same"])
            return (group, values.isEmpty ? "No match" : changed.count > 1 ? "Mixed" : changed.first ?? "Same")
        })
    }
}

struct Summary: Decodable {
    let average: Double?
    let days: Int
}

struct Trend: Decodable {
    let title, unit, source: String
    let prior, recent: Summary
    let weeks: [Summary]
    let dates: [Date]
    let compare: Bool
    let withheld: Int
}

struct Lift: Decodable {
    let name, group: String
    let base, rir: Double?
    let reps, prior, recent: Double
    let priorN, recentN: Int
    var direction: String { recent > prior ? "Higher" : recent < prior ? "Lower" : "Same" }
    var limited: Bool { min(priorN, recentN) == 1 }
}

extension Double {
    func display(_ digits: Int = 1, signed: Bool = false) -> String {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...digits))
        return formatted(signed ? format.sign(strategy: .always(includingZero: false)) : format)
    }
}
