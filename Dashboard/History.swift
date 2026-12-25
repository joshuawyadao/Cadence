import Foundation
import os

struct DashboardSnapshot: Decodable {
    // Optional for Saturday summaries and reviews saved before weekly bests.
    let weeklyBests: [WeeklyBest]?
    let version: Int
    let periods: [ReviewPeriod]
    // Earlier Cadence and Saturday reviews predate source-level coverage.
    let sources: SourceHistory?
    let calendarReviews: [CalendarReview]?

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
        // The same day can occur in every measure at all four calendar scales.
        // Do the expensive format conversion once per distinct day in this load.
        let days = OSAllocatedUnfairLock(initialState: [String: Date]())
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            let stamp = try value.decode(String.self)
            return try days.withLock { cache in
                if let day = cache[stamp] { return day }
                guard let day = Day.iso.date(from: stamp) else {
                    throw DecodingError.dataCorruptedError(in: value, debugDescription: "Invalid review date")
                }
                cache[stamp] = day
                return day
            }
        }
        return decoder
    }

    func validated() throws -> Self {
        guard version == 1, periods.map(\.id) == ["4", "12", "26", "all"],
              let end = periods.first?.end,
              periods.allSatisfy({ $0.end == end && $0.isConsistent }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let calendarReviews,
           !CalendarReview.areConsistent(calendarReviews, through: end, partialSaturday: periods[1].partial == true) {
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

// Local to a paired exchange. A workout-only refresh can deliver a different
// review even though the HealthKit revision stayed the same.
struct HealthSyncStatus: Equatable {
    enum Change: String {
        case updated = "Health data updated"
        case unchanged = "No changes to Health data"

        init(previous: String, accepted: String) {
            self = previous == accepted ? .unchanged : .updated
        }
    }

    let date: Date
    // A restored cache has a timestamp but no record of the previous revision.
    let change: Change?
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

enum CalendarSpan: Int, CaseIterable, Decodable {
    case month = 1, quarter = 3, halfYear = 6, year = 12

    var title: String {
        switch self {
        case .month: "Month"
        case .quarter: "Quarter"
        case .halfYear: "Half-year"
        case .year: "Year"
        }
    }
}

struct CalendarReview: Decodable {
    let months: CalendarSpan
    let start, end: Date
    let partial: Bool
    let metrics: [String: CalendarMetric]
    let training: [Date]
    let lifts: [Lift]

    var days: Int { Int(end.timeIntervalSince(start) / 86_400) + 1 }
    var half: Int { days / 2 }
    var firstEnd: Date { Day.adding(half - 1, to: start) }
    var lastStart: Date { Day.adding(1 - half, to: end) }

    private static let monthYear = Day.formatter("MMMM yyyy")
    var title: String {
        let month = Day.calendar.component(.month, from: start)
        let year = Day.calendar.component(.year, from: start)
        switch months {
        case .month: return Self.monthYear.string(from: start)
        case .quarter: return "Q\((month - 1) / 3 + 1) \(year)"
        case .halfYear: return (month == 1 ? "Jan–Jun " : "Jul–Dec ") + String(year)
        case .year: return String(year)
        }
    }

    static func areConsistent(_ reviews: [Self], through cutoff: Date, partialSaturday: Bool) -> Bool {
        guard !reviews.isEmpty else { return true }
        // Calendar periods may select different health sources. Training dates
        // come from the same completed sets at every scale.
        var starts = [CalendarSpan: Set<Date>]()
        var training = [CalendarSpan: Set<Date>]()
        for review in reviews {
            guard starts[review.months, default: []].insert(review.start).inserted,
                  review.isConsistent(through: cutoff, partialSaturday: partialSaturday) else { return false }
            training[review.months, default: []].formUnion(review.training)
        }
        guard let months = starts[.month] else { return false }
        return CalendarSpan.allCases.allSatisfy { span in
            let expected = Set(months.compactMap { start -> Date? in
                let offset = (Day.calendar.component(.month, from: start) - 1) % span.rawValue
                return Day.calendar.date(byAdding: .month, value: -offset, to: start)
            })
            return training[span] == training[.month] && starts[span] == expected
        }
    }

    private func isConsistent(through cutoff: Date, partialSaturday: Bool) -> Bool {
        let calendar = Day.calendar
        guard calendar.component(.day, from: start) == 1,
              (calendar.component(.month, from: start) - 1).isMultiple(of: months.rawValue),
              let next = calendar.date(byAdding: .month, value: months.rawValue, to: start),
              start <= end, end == min(Day.adding(-1, to: next), cutoff),
              partial == (next > Day.adding(1, to: end) || (end == cutoff && partialSaturday)),
              !metrics.isEmpty || !training.isEmpty, validDates(training),
              metrics.values.allSatisfy({ $0.hasConsistentCoverage(in: self) }),
              !partial || lifts.isEmpty else { return false }

        let first = training.filter { $0 <= firstEnd }.count
        let last = training.filter { $0 >= lastStart }.count
        // Match Python's exact spelling, as WeeklyBest does for the same export.
        var seen = [Data: Set<Double?>]()
        return lifts.allSatisfy { lift in
            lift.reps > 0 && lift.rir != nil && lift.prior > 0 && lift.recent > 0 &&
            lift.priorN > 0 && lift.priorN <= first && lift.recentN > 0 && lift.recentN <= last &&
            seen[Data(lift.name.utf8), default: []].insert(lift.base).inserted
        }
    }

    func validDates(_ dates: [Date]) -> Bool {
        dates.count <= days && dates.allSatisfy { $0 >= start && $0 <= end } &&
            zip(dates, dates.dropFirst()).allSatisfy { $0 < $1 }
    }
}

struct CalendarMetric: Decodable {
    let title, source, unit: String
    let overall, prior, recent: Summary
    let dates: [Date]
    let withheld: Int
    let compare: Bool

    func hasConsistentCoverage(in review: CalendarReview) -> Bool {
        guard !dates.isEmpty, review.validDates(dates), overall.covers(dates.count),
              (0...(review.days - dates.count)).contains(withheld),
              prior.covers(dates.filter { $0 <= review.firstEnd }.count),
              recent.covers(dates.filter { $0 >= review.lastStart }.count),
              let average = overall.average,
              [average, prior.average ?? 0, recent.average ?? 0].allSatisfy({ $0.isFinite && $0 >= 0 })
        else { return false }

        // The full total includes a possible extra logged middle day. Its
        // individual value isn't sent, but it cannot reduce the combined total.
        let total = average * Double(overall.days)
        let halves = (prior.average ?? 0) * Double(prior.days) + (recent.average ?? 0) * Double(recent.days)
        let tolerance = max(1, total, halves) * 1e-12
        let middleLogged = overall.days > prior.days + recent.days
        guard total.isFinite, halves.isFinite, total >= halves - tolerance,
              middleLogged || total <= halves + tolerance else { return false }
        return compare == (!review.partial && min(prior.days, recent.days) * 2 >= review.half)
    }
}
