import Foundation

/// One observation grounded in the two most recent displayed weeks.
struct WeeklyTakeaway: Hashable {
    let key: String
    let headline: String
    let detail: String
    let evidenceWeeks: Range<Int>

    static func make(period: ReviewPeriod, pins: [String]) -> WeeklyTakeaway? {
        if let lead = changes(period: period, keys: pins).first { return lead }
        guard period.weeks > 0 else { return nil }
        let latestIndex = period.weeks - 1
        let latestEnd = period.end
        let ordered = pins.filter { period.metrics[$0] != nil }
        // A measured value is useful when comparison is unavailable. Always name its week
        // and coverage so an older export or a single logged day cannot appear current.
        let byCoverage = ordered.sorted {
            (period.metrics[$0]?.weeks.last?.days ?? 0) > (period.metrics[$1]?.weeks.last?.days ?? 0)
        }
        for key in byCoverage {
            guard let trend = period.metrics[key], trend.weeks.count > latestIndex else { continue }
            let week = trend.weeks[latestIndex]
            guard week.days > 0, let value = week.average, value.isFinite else { continue }
            let title = CardSettings.title(key, trend: trend)
            let qualifier = week.days < 5 ? " · limited data" : ""
            let partial = period.partial.map { $0 ? " · partial week" : "" } ?? " · week completion unknown"
            return WeeklyTakeaway(
                key: key,
                headline: "\(title) averaged \(trend.formatted(value)) for the week.",
                detail: "Week ending \(Day.long.string(from: latestEnd)) · \(week.days)/7 logged days\(qualifier)\(partial)",
                evidenceWeeks: latestIndex..<period.weeks
            )
        }
        return nil
    }

    // Rank by the size of a change relative to the measure's display threshold.
    // Keep the caller's order for ties. An older file can lack a completion flag.
    static func changes(period: ReviewPeriod, keys: [String]) -> [WeeklyTakeaway] {
        guard period.partial == false, period.weeks >= 2 else { return [] }
        let latestIndex = period.weeks - 1
        let latestEnd = period.end
        let priorEnd = Day.adding(-7, to: latestEnd)
        let candidates: [(score: Double, takeaway: WeeklyTakeaway)] = keys.compactMap { key in
            guard let trend = period.metrics[key], trend.weeks.count > latestIndex else { return nil }
            let current = trend.weeks[latestIndex]
            let previous = trend.weeks[latestIndex - 1]
            guard current.days >= 5, previous.days >= 5,
                  let currentValue = current.average, let previousValue = previous.average,
                  currentValue.isFinite, previousValue.isFinite else { return nil }
            let change = currentValue - previousValue
            let threshold = meaningfulChange(for: key, from: previousValue, unit: trend.unit)
            guard change.isFinite, threshold.isFinite, abs(change) >= threshold else { return nil }
            let direction = change > 0 ? "higher" : "lower"
            let amount = key == "body_fat" ? "\(abs(change).display(1)) pp" : trend.formatted(abs(change))
            let title = CardSettings.title(key, trend: trend)
            let headline: String
            if key == "sleep" {
                headline = "You slept \(amount) \(change > 0 ? "longer" : "less") per logged day than the week before."
            } else if key == "steps" {
                headline = "You averaged \(abs(change).display(0)) \(change > 0 ? "more" : "fewer") steps per logged day than the week before."
            } else {
                headline = "\(title) averaged \(amount) \(direction) than the week before."
            }
            let detail = "Weeks ending \(Day.long.string(from: priorEnd)) and \(Day.long.string(from: latestEnd)) · \(previous.days)/7 and \(current.days)/7 days logged"
            let takeaway = WeeklyTakeaway(key: key, headline: headline, detail: detail,
                                          evidenceWeeks: (latestIndex - 1)..<period.weeks)
            return (abs(change) / threshold, takeaway)
        }
        return candidates.sorted { $0.score > $1.score }.map(\.takeaway)
    }

    private static func meaningfulChange(for key: String, from previous: Double, unit: String) -> Double {
        switch (key, unit) {
        case ("steps", "count"): return max(500, abs(previous) * 0.08)
        case ("sleep", "h"): return 0.25 // hours
        case ("resting_hr", "bpm"): return 2 // beats per minute
        case ("weight", "kg"): return 0.5
        case ("weight", "lb"): return 1
        case ("hrv", "ms"): return max(3, abs(previous) * 0.08)
        case ("body_fat", "%"): return 0.5 // percentage points
        case ("expenditure", "kcal"), ("calories", "kcal"): return max(100, abs(previous) * 0.05)
        case ("protein", "g"): return max(10, abs(previous) * 0.08)
        default: return .infinity
        }
    }
}

/// The four pinned measures in their saved order. Weekly comparisons use each
/// measure's own logged days and are independent of the longer card comparison.
struct WeeklySnapshotRow {
    let key: String
    let title: String
    let average: String
    let change: String
    let coverage: String?

    init(key: String, period: ReviewPeriod) {
        self.key = key
        let trend = period.metrics[key]
        title = CardSettings.title(key, trend: trend)
        guard let trend, let current = trend.weeks.last, current.days > 0,
              let value = current.average, value.isFinite else {
            average = "No logged days"
            change = "No comparison"
            coverage = nil
            return
        }
        average = trend.formatted(value)
        coverage = "\(current.days)/7 logged days"
        guard period.partial == false else {
            change = period.partial == true ? "Partial week" : "Week completion unknown"
            return
        }
        guard period.weeks >= 2, trend.weeks.count >= 2 else {
            change = "No previous week"
            return
        }
        let previous = trend.weeks[trend.weeks.count - 2]
        guard previous.days >= 5, current.days >= 5,
              let prior = previous.average, prior.isFinite else {
            change = "Limited data"
            return
        }
        let delta = trend.displayValue(value - prior)
        guard delta.isFinite else {
            change = "No comparison"
            return
        }
        if delta == 0 {
            change = "Unchanged"
        } else if trend.unit == "h" {
            change = "\((delta * 60).rounded().display(0, signed: true)) min"
        } else {
            let unit = trend.unit == "%" ? "percentage points" : trend.unitLabel
            change = "\(delta.display(trend.precision, signed: true)) \(unit)"
        }
    }
}

/// The selected range determines the health sources. Training milestones always
/// use the complete imported history ending on the same Saturday.
struct WeeklyRecap {
    let lead: WeeklyTakeaway?
    let snapshot: [WeeklySnapshotRow]
    let related: [WeeklyTakeaway]
    let bests: [WeeklyBest]
    let trainingDays: Int
    let goalWeeks: [Int] // Consecutive qualifying weeks, newest first.
    let end: Date

    init?(period: ReviewPeriod, history: ReviewPeriod, bests: [WeeklyBest], pins: [String]) {
        guard period.weeks > 0, history.end == period.end else { return nil }
        let lead = WeeklyTakeaway.make(period: period, pins: pins)
        let finished = period.partial == false && history.partial == false
        let days = finished ? history.training.last ?? 0 : 0
        guard lead != nil || days > 0 else { return nil }
        self.lead = lead
        snapshot = lead == nil ? [] : pins.map { WeeklySnapshotRow(key: $0, period: period) }
        end = period.end
        trainingDays = days
        goalWeeks = finished ? Array(history.training.reversed().prefix { $0 >= 4 }) : []
        self.bests = days > 0 ? bests : []

        // A snapshot has no comparison to put in context. Never imply that two
        // weekly averages are based on identical samples or that one caused another.
        let context = ["sleep", "resting_hr", "hrv", "steps", "calories", "protein", "expenditure"]
        let keys = pins + context.filter { !pins.contains($0) }
        if let lead, lead.evidenceWeeks.count == 2, let primary = period.metrics[lead.key] {
            let logged = Set(primary.dates)
            related = Array(WeeklyTakeaway.changes(period: period, keys: keys).lazy.filter { item in
                guard item.key != lead.key, let trend = period.metrics[item.key] else { return false }
                let shared = logged.intersection(trend.dates)
                return lead.evidenceWeeks.allSatisfy { index in
                    let start = Day.adding(index * 7, to: period.start)
                    let end = Day.adding(6, to: start)
                    return shared.filter { $0 >= start && $0 <= end }.count >= 5
                }
            }.prefix(2))
        } else {
            related = []
        }
    }

    var headline: String {
        if let lead { return lead.headline }
        if let best = bests.first {
            return "New logged best for \(best.name) · \(best.recent.display(2)) lb for \(best.reps.display()) reps"
        }
        return trainingSummary
    }

    var trainingSummary: String {
        if goalWeeks.count >= 2 {
            return "\(goalWeeks.count) weeks in a row with 4+ logged training days"
        }
        return trainingDays == 1 ? "1 training day logged" : "\(trainingDays) training days logged"
    }

    var detail: String {
        lead?.detail ?? "Week ending \(Day.long.string(from: end)) · Imported workouts"
    }

    var preview: String? {
        var parts = [String]()
        if lead != nil && !bests.isEmpty {
            parts.append(bests.count == 1 ? "1 new logged best" : "\(bests.count) new logged bests")
        }
        if goalWeeks.count >= 2 && (lead != nil || !bests.isEmpty) {
            parts.append("\(goalWeeks.count)-week training streak")
        }
        if !related.isEmpty {
            parts.append(related.count == 1 ? "1 related change" : "\(related.count) related changes")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
