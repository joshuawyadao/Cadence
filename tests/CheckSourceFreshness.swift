import SwiftUI

extension CheckDashboard {
    @MainActor
    static func checkSources(_ snapshot: DashboardSnapshot, folder: URL) throws {
        let legacy = try DashboardSnapshot.load(folder.appending(path: "legacy.json"))
        precondition(legacy.sources == nil && legacy.weeklyBests == nil)
        let end = Day.iso.date(from: "2024-06-29")!
        precondition(snapshot.sources?.apple.latest == end)
        precondition(snapshot.sources?.nutrition.latest == nil)
        // Monday's best is followed by three bodyweight days, through Thursday.
        precondition(snapshot.weeklyBests?.first?.recentDay == Day.adding(-5, to: end))
        precondition(snapshot.sources?.workouts.latest == Day.adding(-2, to: end))

        let utc = TimeZone(secondsFromGMT: 0)!
        let noon = end.addingTimeInterval(12 * 3600)
        func dates(_ offset: Int) -> SourceDates {
            SourceDates(latest: Day.adding(offset, to: end), importedAt: Int64(noon.timeIntervalSince1970))
        }
        let fresh = SourceHistory(apple: dates(-1), nutrition: dates(-7), workouts: dates(0))
        let stale = SourceHistory(apple: dates(-2), nutrition: dates(-8), workouts: dates(-8))
        func review(_ history: SourceHistory?, _ activity: SyncActivity? = SyncActivity(),
                    now: Date = noon, zone: TimeZone = utc) -> SourceOverview {
            SourceOverview(history: history, reviewEnd: end, activity: activity, now: now, timeZone: zone)
        }
        let legacyReview = review(legacy.sources)
        precondition(legacyReview.alertCount == 0 && legacyReview.rows[0].age == "Unknown")
        let missing = SourceDates(latest: nil, importedAt: nil)
        let partial = review(SourceHistory(apple: dates(0), nutrition: missing, workouts: missing))
        precondition(partial.alertCount == 0 && partial.rows[1].age == "No records")
        precondition(partial.headline != "All recent")
        precondition(review(fresh).alertCount == 0)
        precondition(review(stale).alertCount == 3)
        precondition(review(stale).rows[0].dates?.imported == noon)
        let success = HealthSyncStatus(date: noon, change: .unchanged)
        precondition(review(stale, SyncActivity(paired: true, lastSync: success, lastCheck: noon)).alertCount == 3)
        precondition(review(fresh, now: Day.adding(7, to: noon)).reviewBehind)
        precondition(!review(fresh, now: Day.adding(6, to: noon)).reviewBehind)
        let saved = review(fresh, nil, now: Day.adding(14, to: noon))
        precondition(!saved.reviewBehind && saved.rows.allSatisfy { $0.warning == nil })
        let early = end.addingTimeInterval(1800)
        let local = review(fresh, now: early, zone: TimeZone(identifier: "America/Los_Angeles")!)
        precondition(local.rows[0].daysAgo == 0 && local.rows[2].daysAgo == -1 && local.alertCount == 1)
        // The LA day after the spring-forward transition is only 23 hours later.
        let march = SourceDates(latest: Day.iso.date(from: "2024-03-09"), importedAt: nil)
        let dst = review(SourceHistory(apple: march, nutrition: missing, workouts: missing),
                         now: ISO8601DateFormatter().date(from: "2024-03-11T07:01:00Z")!,
                         zone: TimeZone(identifier: "America/Los_Angeles")!)
        precondition(dst.rows[0].daysAgo == 2 && dst.alertCount == 1)

        var live = SyncActivity(paired: true, lastSync: success, lastCheck: noon, lastExport: noon, weekly: true)
        precondition(review(fresh, live).activity?.lastSync?.change?.rawValue == "No changes to Health data")
        live.lastSync = HealthSyncStatus(date: noon, change: .updated)
        precondition(review(fresh, live).activity?.lastSync?.change?.rawValue == "Health data updated")
        precondition(saved.activity == nil, "A manually opened review has no live sync result")
        live.healthProblem = "Waiting for your Mac."
        precondition(review(fresh, live).alertCount == 1)
        live.healthProblem = nil
        live.backgroundUnavailable = true
        precondition(review(fresh, live).rows[0].warning?.title == "Background sync off")
        live.backgroundUnavailable = false
        live.lastSync = HealthSyncStatus(date: noon.addingTimeInterval(-48 * 3600), change: nil)
        precondition(review(fresh, live).activity?.lastSync?.change == nil)
        precondition(review(fresh, live).rows[0].warning?.title == "Sync delayed")
        live.lastSync = success
        live.lastExport = Day.adding(-8, to: noon)
        precondition(review(fresh, live).rows[2].warning?.title == "Export overdue")
        live.exportProblem = "Earlier export failed."
        live.waitingForUnlock = true
        let waiting = review(fresh, live)
        precondition(waiting.rows[2].warning?.title == "Waiting for Mac to unlock")
        precondition(waiting.rows[2].advice?.contains("after you unlock your Mac") == true)
        precondition(waiting.headline == "Workouts · Waiting for Mac to unlock" && waiting.alertCount == 1)
        live.paused = true
        precondition(review(fresh, live).rows[2].warning?.title == "Exports paused")
        live.paused = false
        live.bridgeProblem = "Check the connected folder."
        precondition(review(fresh, live).rows[2].warning?.title == "Check Bridge")
        live.bridgeProblem = nil
        live.weekly = false
        live.exportProblem = nil
        precondition(review(fresh, live).rows[2].warning?.title == nil)
        live.weekly = true
        live.waitingForUnlock = false
        live.exportProblem = "Check the workout log in pounds and retry Test export."
        let problem = review(fresh, live)
        precondition(problem.headline == "Workouts · Export failed" && problem.alertCount == 1)
        live.exportProblem = nil
        live.lastExport = noon
        precondition(review(fresh, live).alertCount == 0)
        precondition(review(fresh, nil).rows[2].warning == nil)
        print("Verified source ages, UTC boundaries, DST, saved reviews, separate import and sync dates, failure and recovery.")

        for width in [320, 390, 980] {
            let content = SourceStatusView(overview: problem, wide: width >= 960, expanded: .constant(true), openSettings: { _ in })
                .frame(width: CGFloat(width - 28)).padding(14)
                .environment(\.dynamicTypeSize, width == 320 ? .accessibility2 : .large)
                .background(Color.surface)
                .environment(\.colorScheme, width == 390 ? .dark : .light)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("Could not render source dates") }
            precondition(image.width == width * 2 && image.height > 370)
            try bytes.write(to: folder.appendingPathComponent("sources-\(width).png"))
        }
    }
}
