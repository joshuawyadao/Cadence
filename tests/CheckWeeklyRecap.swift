import SwiftUI

extension CheckDashboard {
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

        func training(_ counts: [Int], partial: Bool? = false) -> WeeklyRecap? {
            let range = ReviewPeriod(id: "all", start: Day.adding(1 - counts.count * 7, to: four.end),
                                     end: four.end, training: counts, effort: false, partial: partial,
                                     metrics: [:], lifts: [])
            return WeeklyRecap(period: range, history: range, bests: [], pins: CardSettings.defaults)
        }
        precondition(training([4, 0, 5, 4])?.goalWeeks == [4, 5])
        precondition(training([4, 3, 4])?.goalWeeks == [4])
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
