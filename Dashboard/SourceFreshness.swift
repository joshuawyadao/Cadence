import Foundation

enum DataSource: CaseIterable {
    case health, nutrition, workouts

    var title: String {
        switch self {
        case .health: "Apple Health"
        case .nutrition: "Nutrition"
        case .workouts: "Workouts"
        }
    }

    var graceDays: Int { self == .health ? 1 : 7 }

    func dates(in history: SourceHistory?) -> SourceDates? {
        switch self {
        case .health: history?.apple
        case .nutrition: history?.nutrition
        case .workouts: history?.workouts
        }
    }
}

// Connection state belongs to the current device. Never associate the live
// pairing or Bridge workspace with a file opened through Choose summary.
struct SyncActivity {
    var paired = false
    var lastSync: HealthSyncStatus?
    var healthProblem: String?
    var backgroundUnavailable = false
    var lastCheck: Date?
    var lastExport: Date?
    var bridgeProblem: String?
    var exportProblem: String?
    var weekly = false
    var paused = false
    var waitingForUnlock = false

    func warning(for source: DataSource, now: Date) -> SourceWarning? {
        switch source {
        case .health:
            if let healthProblem { return SourceWarning("Check sync", healthProblem) }
            if backgroundUnavailable {
                return SourceWarning("Background sync off", "Open Cadence on your iPhone to sync while background updates are unavailable.")
            }
            if paired, let lastSync, now.timeIntervalSince(lastSync.date) >= 48 * 3600 {
                return SourceWarning("Sync delayed", "Open Cadence on both devices on the same Wi-Fi to catch up.")
            }
        case .workouts:
            if let bridgeProblem { return SourceWarning("Check Bridge", bridgeProblem) }
            if weekly && paused {
                return SourceWarning("Exports paused", "Check Workouts, Accessibility and any other export schedule on your Mac.")
            }
            if weekly && waitingForUnlock {
                return SourceWarning("Waiting for Mac to unlock", "Cadence will open Workouts on its next check after you unlock your Mac.")
            }
            if let exportProblem { return SourceWarning("Export failed", exportProblem) }
            if weekly, let lastExport, now.timeIntervalSince(lastExport) >= 8 * 86400 {
                return SourceWarning("Export overdue", "The last weekly export was over a week ago. Check the setup and choose Export now.")
            }
        case .nutrition: break
        }
        return nil
    }
}

struct SourceWarning {
    let title, advice: String
    init(_ title: String, _ advice: String) {
        self.title = title
        self.advice = advice
    }
}

struct SourceFreshness: Identifiable {
    let id: DataSource
    let dates: SourceDates?
    let daysAgo: Int?
    let warning: SourceWarning?

    var needsAttention: Bool { warning != nil || (daysAgo.map { !(0...id.graceDays).contains($0) } ?? false) }

    var age: String {
        guard let daysAgo else { return dates == nil ? "Unknown" : "No records" }
        switch daysAgo {
        case ..<0: return "Future date"
        case 0: return "Today"
        case 1: return "Yesterday"
        default: return "\(daysAgo) days ago"
        }
    }

    var advice: String? {
        if let warning { return warning.advice }
        guard dates != nil else { return nil }
        if let daysAgo, daysAgo < 0 { return "Check the record date and your device’s time zone." }
        guard needsAttention || daysAgo == nil else { return nil }
        switch id {
        case .health: return "Check read access in Health and open Cadence on your iPhone to sync."
        case .nutrition: return "Import a current MacroFactor nutrition workbook on your Mac."
        case .workouts: return "Rest days are normal. If newer sets are missing, check the workout export on your Mac."
        }
    }
}

struct SourceOverview {
    let rows: [SourceFreshness]
    let activity: SyncActivity?
    let reviewBehind: Bool
    let reviewEnd: Date

    init(history: SourceHistory?, reviewEnd: Date, activity: SyncActivity?, now: Date,
         timeZone: TimeZone = .autoupdatingCurrent) {
        self.activity = activity
        self.reviewEnd = reviewEnd
        // Exported days are UTC midnights representing calendar dates. Map
        // today's local date onto that same scale before counting days.
        let localTime = now.addingTimeInterval(TimeInterval(timeZone.secondsFromGMT(for: now)))
        let today = Day.calendar.startOfDay(for: localTime)
        reviewBehind = activity != nil && Day.adding(7, to: reviewEnd) <= today
        rows = DataSource.allCases.map { source in
            let dates = source.dates(in: history)
            let age = dates?.latest.flatMap { Day.calendar.dateComponents([.day], from: $0, to: today).day }
            return SourceFreshness(id: source, dates: dates, daysAgo: age,
                                   warning: activity?.warning(for: source, now: now))
        }
    }

    var alertCount: Int { rows.filter(\.needsAttention).count + (reviewBehind ? 1 : 0) }

    var headline: String {
        if let issue = rows.first(where: { $0.warning != nil }), let warning = issue.warning {
            return "\(issue.id.title) · \(warning.title)"
        }
        if reviewBehind { return "Review needs updating" }
        if let row = rows.first(where: \.needsAttention) {
            return "\(row.id.title) · \(row.age)"
        }
        guard rows.first?.dates != nil else { return "Dates unavailable" }
        let count = rows.filter { $0.daysAgo != nil }.count
        return count == rows.count ? "All recent" : "\(count) of \(rows.count) with records"
    }
}
