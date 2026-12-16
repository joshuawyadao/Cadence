import Foundation

/// One observation grounded in the two most recent displayed weeks.
struct WeeklyTakeaway: Hashable {
    let key: String
    let headline: String
    let detail: String
    let evidenceWeeks: Range<Int>

    static func make(period: ReviewPeriod, pins: [String]) -> WeeklyTakeaway? {
        guard period.weeks > 0 else { return nil }
        let latestIndex = period.weeks - 1
        let latestEnd = period.end
        let priorEnd = Day.adding(-7, to: latestEnd)
        let ordered = pins.filter { period.metrics[$0] != nil }

        // A partial latest week and sparse weeks cannot support a fair week-to-week claim.
        if period.partial != true && latestIndex > 0 {
            let candidates: [(score: Double, takeaway: WeeklyTakeaway)] = ordered.compactMap { key in
                guard let trend = period.metrics[key], trend.weeks.count > latestIndex else { return nil }
                let current = trend.weeks[latestIndex]
                let previous = trend.weeks[latestIndex - 1]
                guard current.days >= 5, previous.days >= 5,
                      let currentValue = current.average, let previousValue = previous.average,
                      currentValue.isFinite, previousValue.isFinite else { return nil }
                let change = currentValue - previousValue
                let threshold = meaningfulChange(for: key, from: previousValue, unit: trend.unit)
                guard threshold.isFinite, abs(change) >= threshold else { return nil }
                let direction = change > 0 ? "higher" : "lower"
                let amount = key == "body_fat" ? "\(abs(change).display(1)) pp" : trend.formatted(abs(change))
                let title = CardSettings.title(key, trend: trend)
                let headline: String
                if key == "sleep" {
                    headline = "You slept \(amount) \(change > 0 ? "longer" : "less") per logged day than the week before."
                } else if key == "steps" {
                    headline = "You averaged \(abs(change).display(0)) \(change > 0 ? "more" : "fewer") steps per day than the week before."
                } else {
                    headline = "\(title) averaged \(amount) \(direction) than the week before."
                }
                let detail = "Weeks ending \(Day.long.string(from: priorEnd)) and \(Day.long.string(from: latestEnd)) · \(previous.days)/7 and \(current.days)/7 days logged"
                let takeaway = WeeklyTakeaway(key: key, headline: headline, detail: detail,
                                              evidenceWeeks: (latestIndex - 1)..<period.weeks)
                return (abs(change) / threshold, takeaway)
            }
            // Score represents the size of a change relative to that metric's display threshold.
            if let selected = candidates.max(by: { $0.score < $1.score }) {
                return selected.takeaway
            }
        }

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
            let partial = period.partial == true ? " · partial week" : ""
            return WeeklyTakeaway(
                key: key,
                headline: "\(title) averaged \(trend.formatted(value)) for the week.",
                detail: "Week ending \(Day.long.string(from: latestEnd)) · \(week.days)/7 logged days\(qualifier)\(partial)",
                evidenceWeeks: latestIndex..<period.weeks
            )
        }
        return nil
    }

    private static func meaningfulChange(for key: String, from previous: Double, unit: String) -> Double {
        switch key {
        case "steps": return max(500, abs(previous) * 0.08)
        case "sleep": return 0.25 // hours
        case "resting_hr": return 2 // beats per minute
        case "weight": return unit == "kg" ? 0.5 : 1
        case "hrv": return max(3, abs(previous) * 0.08)
        case "body_fat": return 0.5 // percentage points
        case "expenditure", "calories": return max(100, abs(previous) * 0.05)
        case "protein": return max(10, abs(previous) * 0.08)
        default: return .infinity
        }
    }
}
