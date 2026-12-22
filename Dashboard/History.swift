import Foundation

struct DashboardSnapshot: Decodable {
    // Optional for Saturday summaries and reviews saved before weekly bests.
    let weeklyBests: [WeeklyBest]?
    let version: Int
    let periods: [ReviewPeriod]
    // Earlier Cadence and Saturday reviews predate source-level coverage.
    let sources: SourceHistory?

    /// Mirror the history engine's folder selection. Never show another
    /// database's review when the current database is missing its first report.
    static func localReview(in support: URL = .applicationSupportDirectory) -> URL {
        let current = support.appending(path: "Cadence")
        let previous = support.appending(path: "Saturday")
        let exists = FileManager.default.fileExists(atPath:)
        let summary = current.appending(path: "Cadence.json")
        if exists(current.appending(path: "history.sqlite").path) { return summary }
        let upgraded = previous.appending(path: "Cadence.json")
        let legacy = previous.appending(path: "Saturday.json")
        if exists(previous.appending(path: "history.sqlite").path) {
            return exists(upgraded.path) || !exists(legacy.path) ? upgraded : legacy
        }
        if !exists(summary.path) && exists(legacy.path) { return legacy }
        return summary
    }

    static func load(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try decoder.decode(Self.self, from: Data(contentsOf: url)).validated()
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .formatted(Day.iso)
        return decoder
    }

    func validated() throws -> Self {
        guard version == 1, periods.map(\.id) == ["4", "12", "26", "all"],
              let end = periods.first?.end,
              periods.allSatisfy({ $0.end == end && $0.isConsistent }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Recaps combine the selected range with All. Older files can lack the
        // new field, so enforce the combined contract on new summaries only.
        if let bests = weeklyBests, let history = periods.last {
            guard periods.allSatisfy({ period in
                let overlap = min(period.weeks, history.weeks)
                return period.partial == history.partial &&
                    period.training.suffix(overlap) == history.training.suffix(overlap)
            }), WeeklyBest.areConsistent(bests, in: history) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        return self
    }
}

struct SourceHistory: Decodable {
    let apple, nutrition, workouts: SourceDates
}

struct SourceDates: Decodable, Equatable {
    let latest: Date?
    let importedAt: Int64?

    // The record day is a calendar date. Imports are absolute instants.
    var imported: Date? {
        guard let importedAt, (0...253_402_300_799).contains(importedAt) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(importedAt))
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
        && metrics.values.allSatisfy { $0.hasConsistentCoverage(in: self) }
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

    func covers(_ expected: Int) -> Bool {
        days == expected && (expected == 0) == (average == nil)
    }
}

struct Trend: Decodable {
    let title, unit, source: String
    let prior, recent: Summary
    let weeks: [Summary]
    let dates: [Date]
    let compare: Bool
    let withheld: Int

    // The same logged dates support the chart, evidence sheet and target indicator.
    func hasConsistentCoverage(in period: ReviewPeriod) -> Bool {
        guard weeks.count == period.weeks, !dates.isEmpty,
              dates.count <= period.weeks * 7, Set(dates).count == dates.count else { return false }
        var counts = Array(repeating: 0, count: weeks.count)
        for date in dates {
            guard date >= period.start, date <= period.end else { return false }
            let day = Int(date.timeIntervalSince(period.start) / 86_400)
            counts[day / 7] += 1
        }
        guard zip(weeks, counts).allSatisfy({ $0.covers($1) }) else { return false }

        // The middle week of an odd range is chart-only. A single week is a snapshot.
        let first = counts.prefix(period.half)
        let last = counts.suffix(period.weeks == 1 ? 1 : period.half)
        guard prior.covers(first.reduce(0, +)), recent.covers(last.reduce(0, +)) else { return false }
        guard compare else { return true }
        let minimum = (period.half + 1) / 2
        return period.half > 0 && first.filter { $0 > 0 }.count >= minimum
            && last.filter { $0 > 0 }.count >= minimum
    }
}

/// The first date each high load was reached, for one matched standard set.
struct WeeklyBest: Decodable {
    let name: String
    let base: Double?
    let reps, rir, prior, recent: Double
    let priorDay, recentDay: Date
    let priorN: Int

    // Mirror the Python grouping key, including its exact spelling of exercise names.
    private struct Match: Hashable {
        let name: Data
        let base: Double?
        let reps, rir: Double
    }

    static func areConsistent(_ bests: [WeeklyBest], in history: ReviewPeriod) -> Bool {
        guard !bests.isEmpty else { return true }
        guard history.partial == false else { return false }
        let priorDays = history.training.dropLast().reduce(0, +)
        var matches = Set<Match>()
        var daysByWeek = [Int: Set<Date>]()
        for best in bests {
            let match = Match(name: Data(best.name.utf8), base: best.base, reps: best.reps, rir: best.rir)
            guard best.priorN <= priorDays, best.isConsistent(in: history),
                  matches.insert(match).inserted else { return false }
            // One session can supply several highs, but each distinct date needs a training day.
            for day in [best.priorDay, best.recentDay] {
                let week = Int(day.timeIntervalSince(history.start) / (7 * 86_400))
                daysByWeek[week, default: []].insert(day)
            }
        }
        return daysByWeek.allSatisfy { week, days in days.count <= history.training[week] }
    }

    private func isConsistent(in history: ReviewPeriod) -> Bool {
        let sunday = Day.adding(-6, to: history.end)
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && prior > 0 && recent > prior && recent.display(2) != prior.display(2)
            && reps > 0 && rir >= 0 && priorN > 0
            && priorDay >= history.start && priorDay < sunday
            && recentDay >= sunday && recentDay <= history.end
    }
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
