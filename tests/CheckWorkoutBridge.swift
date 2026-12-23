import SwiftUI
import AppKit

private actor Attempts {
    var count = 0
    func next() -> Int {
        count += 1
        return count
    }
}

private struct SyntheticExport: WorkoutLogSource {
    var fail = false
    var escape = false

    func export(to directory: URL) throws -> URL {
        let attributes = try FileManager.default.attributesOfItem(atPath: directory.path)
        precondition(attributes[.posixPermissions] as? Int == 0o700)
        let path = directory.appending(path: "log.csv")
        try Data("synthetic".utf8).write(to: path)
        if fail { throw ExportFailure("Interrupted save") }
        return escape ? directory.deletingLastPathComponent().appending(path: "log.csv") : path
    }
}

@MainActor @main
struct CheckWorkoutBridge {
    static func render(_ bridge: WorkoutBridge, name: String) throws {
        let view = WorkoutBridgeView(bridge: bridge)
            .background(Color(nsColor: .windowBackgroundColor))
        guard let image = ImageRenderer(content: view).cgImage,
              let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fatalError("Cannot render Workout Bridge sheet") }
        precondition(image.width == 470 && image.height > 120 && image.height < 630)
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        try bytes.write(to: root.appending(path: name + ".png"))
    }

    static func checkStaging(in folder: URL, result: WorkoutResult) async throws {
        let staged = try await WorkoutExport.stage(in: folder, source: SyntheticExport(), launch: {}) { file in
            precondition(FileManager.default.fileExists(atPath: file.path))
            do {
                _ = try await WorkoutExport.stage(in: folder, source: SyntheticExport(),
                                                  launch: { fatalError("Second export launched") }) { _ in result }
                fatalError("Second export obtained the lock")
            } catch is ExportFailure {}
            return result
        }
        precondition(staged.sets == result.sets)
        for source in [SyntheticExport(fail: true), SyntheticExport(escape: true), SyntheticExport()] {
            do {
                _ = try await WorkoutExport.stage(in: folder, source: source, launch: {}) { _ in
                    precondition(!source.fail && !source.escape)
                    throw HistoryEngine.Failure.invalidLog
                }
                fatalError("Failed export was accepted")
            } catch is ExportFailure {
                precondition(source.fail || source.escape)
            } catch HistoryEngine.Failure.invalidLog {}
            let contents = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            precondition(contents == ["org.workoutbridge.sync.lock"], "Staged file left behind")
        }
        print("Verified private staging, shared lock, file confinement and cleanup after success or failure.")
    }

    static func checkSchedule(folder: URL, defaults: UserDefaults, valid: WorkoutResult) async throws {
        func local(_ day: Int, _ hour: Int) -> Date {
            Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
        }
        var now = local(18, 9)  // Friday
        var setup = ExportSetup(installed: false, accessibility: false, companionScheduled: false)
        var unlocked = true
        var fail = false
        var calls = 0
        var overlap: (() async -> Void)?
        func controller() -> WorkoutBridge {
            WorkoutBridge(defaults: defaults, now: { now }, setup: { setup }, sessionAvailable: { unlocked },
                          exporter: { workspace in
                precondition(workspace.path == folder.path)
                calls += 1
                await overlap?()
                if fail { throw HistoryEngine.Failure.invalidLog }
                var receipt = valid
                receipt.exportLatest = "2024-03-29"
                return receipt
            }, refresh: { _ in valid })
        }

        let first = controller()
        await first.connect(folder)
        first.checkSetup()
        try render(first, name: "setup")
        await first.exportWorkouts()
        setup.installed = true
        await first.exportWorkouts()
        setup.accessibility = true
        first.setWeekly(true)
        precondition(calls == 0 && !first.schedule.weekly, "A test is required even with app and permission")
        fail = true
        await first.exportWorkouts()
        first.setWeekly(true)
        precondition(!first.schedule.weekly && first.schedule.issue != nil && calls == 1)
        precondition(first.schedule.issue?.contains("reps, duration or distance") == true)
        fail = false
        overlap = {
            precondition(first.exporting)
            await first.exportWorkouts()
            first.disconnect()
            precondition(first.workspace != nil)
        }
        await first.exportWorkouts()
        overlap = nil
        precondition(calls == 2 && first.schedule.lastSuccess == now && first.schedule.issue == nil)
        precondition(first.exportLatest == "2024-03-29" && first.result?.latest == "2024-03-30")
        setup.companionScheduled = true
        first.setWeekly(true)
        precondition(!first.schedule.weekly)
        setup.companionScheduled = false
        first.setWeekly(true)
        precondition(first.schedule.weekly)
        try render(first, name: "scheduled")
        await first.automaticCheck()
        let restored = controller()
        precondition(restored.schedule.weekly)
        now = local(19, 7)
        await restored.automaticCheck()
        precondition(restored.setup.ready && calls == 2, "Refresh setup for the dashboard before the export window")
        setup.accessibility = false
        await restored.automaticCheck()
        precondition(!restored.setup.ready && calls == 2, "Show a paused schedule without starting an export")
        setup.accessibility = true
        now = local(19, 8)
        unlocked = false
        await restored.automaticCheck()
        precondition(restored.waitingForUnlock && restored.schedule.lastAttempt == local(18, 9))
        unlocked = true
        setup.companionScheduled = true
        await restored.automaticCheck()
        precondition(!restored.waitingForUnlock)
        setup.companionScheduled = false
        setup.accessibility = false
        await restored.automaticCheck()
        setup.accessibility = true
        precondition(calls == 2, "No early, locked, duplicate or untrusted scheduled run")
        fail = true
        await restored.automaticCheck()
        await restored.automaticCheck()
        precondition(calls == 3 && restored.schedule.issue != nil)
        let retry = controller()
        now = local(22, 14)
        await retry.automaticCheck()
        precondition(calls == 3 && retry.schedule.issue != nil, "A failed run cannot relaunch later in the week")
        fail = false
        await retry.exportWorkouts()
        await retry.automaticCheck()
        precondition(calls == 4 && retry.schedule.issue == nil)
        now = local(26, 11)
        await retry.automaticCheck()
        await retry.automaticCheck()
        precondition(calls == 5 && retry.schedule.lastSuccess == now)
        let next = controller()
        now = local(26, 12)
        precondition(!ExportSchedule(workspace: folder.path, weekly: true, lastSuccess: local(19, 8)).due(at: now))
        await next.automaticCheck()
        precondition(calls == 5, "The morning export covers the entire week")
        next.setWeekly(false)
        precondition(!controller().schedule.weekly)
        next.setWeekly(true)
        await next.connect(folder.appending(path: "replacement"))
        precondition(!next.schedule.weekly && next.schedule.lastSuccess == nil)
        next.disconnect()
        precondition(controller().workspace == nil && defaults.data(forKey: "workoutBridgeExports") == nil)
        first.disconnect()
        print("Verified setup, test gate, schedule window, pause, relaunch, retry, overlap and workspace isolation.")
    }

    static func checkCatchUp(folder: URL, defaults: UserDefaults, valid: WorkoutResult) async throws {
        let calendar = Calendar(identifier: .gregorian)
        func local(_ day: Int, _ hour: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
        }
        let path = folder.path
        var now = local(5, 9) // First check after an upgrade, during the old Saturday window.
        var unlocked = false
        var calls = 0
        var ready = true
        func restored() -> WorkoutBridge {
            WorkoutBridge(defaults: defaults, sleep: { _ in throw CancellationError() }, now: { now }, setup: {
                ExportSetup(installed: true, accessibility: ready, companionScheduled: false)
            }, sessionAvailable: { unlocked }, exporter: { workspace in
                precondition(unlocked && ready && workspace.path == path)
                calls += 1
                var result = valid
                result.exportLatest = result.latest
                return result
            }, refresh: { _ in valid })
        }

        let prior = local(4, 12)
        let legacy = ExportSchedule(workspace: path, weekly: true, lastAttempt: prior, lastSuccess: prior)
        defaults.set(path, forKey: "workoutBridgeWorkspace")
        defaults.set(try JSONEncoder().encode(legacy), forKey: "workoutBridgeExports")
        let locked = restored()
        await locked.automaticCheck()
        now = local(5, 15)
        await locked.automaticCheck()
        precondition(locked.waitingForUnlock && calls == 0 && locked.schedule.lastAttempt == prior)
        try render(locked, name: "waiting-for-unlock")

        now = local(8, 10)
        let next = restored()
        await next.automaticCheck()
        precondition(next.waitingForUnlock && next.schedule.lastSuccess == prior)
        ready = false
        unlocked = true
        await next.automaticCheck()
        precondition(!next.waitingForUnlock && calls == 0)
        ready = true
        let before = next.refreshed
        await next.automaticCheck()
        precondition(!next.waitingForUnlock && next.refreshed == before + 1 && next.schedule.lastSuccess == now)
        await next.automaticCheck()
        await restored().automaticCheck()
        precondition(calls == 1, "One catch-up survives relaunch without a second attempt")

        // The app missed two entire Saturdays and has no stored lock observation.
        now = local(21, 16)
        let reopened = restored()
        reopened.launch()
        for _ in 0..<200 where reopened.schedule.lastSuccess != now {
            try await Task.sleep(for: .milliseconds(5))
        }
        precondition(calls == 2 && reopened.schedule.lastSuccess == now, "Launch covers multiple missed weeks")
        await reopened.automaticCheck()
        precondition(calls == 2)
        now = local(26, 8)
        unlocked = false
        await reopened.automaticCheck()
        precondition(reopened.waitingForUnlock)
        reopened.setWeekly(false)
        precondition(!reopened.waitingForUnlock && reopened.schedule.weeklySince == nil)
        now = local(27, 11)
        unlocked = true
        let optedOut = restored()
        await optedOut.automaticCheck()
        optedOut.setWeekly(true)
        await restored().automaticCheck()
        precondition(calls == 2, "Re-enabling cannot resurrect an earlier Saturday")

        now = calendar.date(byAdding: .day, value: 7, to: now)!
        unlocked = false
        await optedOut.automaticCheck()
        precondition(optedOut.waitingForUnlock)
        unlocked = true
        await optedOut.exportWorkouts()
        await restored().automaticCheck()
        precondition(!optedOut.waitingForUnlock && calls == 3, "A manual run settles the pending export")
        now = calendar.date(byAdding: .day, value: 7, to: now)!
        unlocked = false
        await optedOut.automaticCheck()
        precondition(optedOut.waitingForUnlock)
        optedOut.disconnect()
        unlocked = true
        await restored().automaticCheck()
        precondition(!optedOut.waitingForUnlock && calls == 3)
        print("Verified deferred exports, migration, relaunch, catch-up, cancellation and manual completion.")
    }

    static func checkLocalSaturdays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let iso = ISO8601DateFormatter()
        for (friday, saturday, monday) in [
            ("2026-03-06T22:00:00Z", "2026-03-07T16:00:00Z", "2026-03-09T16:00:00Z"),
            ("2026-10-30T22:00:00Z", "2026-10-31T15:00:00Z", "2026-11-02T16:00:00Z")
        ] {
            let enabled = iso.date(from: friday)!
            let start = iso.date(from: saturday)!
            let late = iso.date(from: monday)!
            var schedule = ExportSchedule(workspace: "example", weekly: true, lastSuccess: enabled)
            var upgrade = schedule
            upgrade.startCatchUpIfNeeded(at: late, calendar: calendar)
            precondition(!upgrade.due(at: late, calendar: calendar), "No backlog from before upgrade")
            schedule.weeklySince = enabled
            precondition(!schedule.due(at: start.addingTimeInterval(-1), calendar: calendar))
            precondition(schedule.due(at: start, calendar: calendar))
            precondition(schedule.due(at: late, calendar: calendar))
            schedule.lastAttempt = start.addingTimeInterval(-60)
            precondition(!schedule.due(at: late, calendar: calendar), "Early Saturday run covers that weekend")
            let next = calendar.date(byAdding: .day, value: 7, to: start)!
            precondition(!schedule.due(at: next.addingTimeInterval(-1), calendar: calendar))
            precondition(schedule.due(at: next, calendar: calendar))
        }
        print("Verified 8 AM local time across the spring and autumn clock changes.")
    }

    static func checkGuidedSetup(in root: URL, defaults: UserDefaults, valid: WorkoutResult) async throws {
        let parent = root.appending(path: "installed")
        let folder = parent.appending(path: "local-data", directoryHint: .isDirectory)
        for path in ["inbox/macrofactor", "archive/macrofactor", "manifests"] {
            try FileManager.default.createDirectory(at: folder.appending(path: path), withIntermediateDirectories: true)
        }
        let app = parent.appending(path: "dist/MacroFactor Workout Bridge.app")
        let cadence = root.appending(path: "Cadence/.build/CadenceMac/Build/Products/Release/Cadence.app")
        let paths = WorkoutDiscovery.locations(bridgeApp: app, cadenceApp: cadence)
        precondition(WorkoutDiscovery.suggest(saved: "", candidates: paths).folder?.path == folder.path)
        precondition(paths.contains { $0.path == root.appending(path: "MacroFactor Workout Bridge/local-data").path })

        let preview = WorkoutBridge(defaults: defaults, discover: {
            .found(URL(fileURLWithPath: "/Users/Shared/MacroFactor Workout Bridge/local-data", isDirectory: true))
        }, setup: {
            ExportSetup(installed: true, accessibility: true, companionScheduled: false)
        }, exporter: { _ in fatalError("Opening setup must never export") },
           refresh: { _ in fatalError("Opening setup must never import") })
        await preview.findWorkspace()
        preview.checkSetup()
        try render(preview, name: "first-run")
        preview.finishSetup()
        precondition(preview.discovery == nil && preview.workspace == nil && !preview.canTest)
        precondition(defaults.string(forKey: "workoutBridgeWorkspace") == nil)
        precondition(defaults.data(forKey: "workoutBridgeExports") == nil)

        var setup = ExportSetup(installed: true, accessibility: false, companionScheduled: false)
        let reads = Attempts()
        var exports = 0
        var fail = true
        let connect = WorkoutBridge(defaults: defaults, discover: { .found(folder) }, setup: { setup },
                                    exporter: { selected in
            precondition(selected.path == folder.path)
            exports += 1
            if fail { throw MacroFactorExport.ExportError.unavailable("More") }
            var receipt = valid
            receipt.exportLatest = valid.latest
            return receipt
        }, refresh: { selected in
            precondition(selected.path == folder.path)
            _ = await reads.next()
            throw HistoryEngine.Failure.empty
        })
        await connect.findWorkspace()
        connect.checkSetup()
        precondition(connect.discovery?.folder == folder && connect.workspace == nil)
        try render(connect, name: "permission")
        await connect.connectSuggested(test: true)
        let unapprovedReads = await reads.count
        precondition(exports == 0 && unapprovedReads == 0 && !connect.canTest)
        precondition(defaults.string(forKey: "workoutBridgeWorkspace") == nil)
        setup.accessibility = true
        connect.checkSetup()
        precondition(connect.canTest)
        try render(connect, name: "suggested")
        await connect.connectSuggested(test: true)
        let approvedReads = await reads.count
        precondition(approvedReads == 1 && exports == 1 && connect.workspace?.path == folder.path)
        precondition(connect.schedule.issue?.contains("More") == true && connect.emptyWorkspace)
        try render(connect, name: "retry")
        fail = false
        await connect.exportWorkouts()
        precondition(exports == 2 && !connect.emptyWorkspace && connect.schedule.lastSuccess != nil)
        precondition(connect.schedule.issue == nil && !connect.schedule.weekly)
        try render(connect, name: "tested")
        connect.setWeekly(true)
        let restored = WorkoutBridge(defaults: defaults, discover: { fatalError("Saved connection must win") },
                                     setup: { setup }, refresh: { _ in valid })
        await restored.findWorkspace()
        precondition(restored.workspace?.path == folder.path && restored.schedule.weekly)
        restored.choose(root)
        restored.finishSetup()
        precondition(restored.schedule.weekly && restored.workspace?.path == folder.path)
        restored.disconnect()
        connect.disconnect()

        let rejected = WorkoutBridge(defaults: defaults, discover: { .found(folder) }, setup: { setup },
                                     exporter: { _ in fatalError("Tried exporting into an invalid archive") },
                                     refresh: { _ in throw HistoryEngine.Failure.invalidArchive })
        await rejected.findWorkspace()
        await rejected.connectSuggested(test: true)
        precondition(rejected.workspace == nil && rejected.problem?.contains("Source status") == true)
        precondition(defaults.string(forKey: "workoutBridgeWorkspace") == nil)
        try render(rejected, name: "invalid")

        setup.installed = false
        setup.accessibility = false
        let history = WorkoutBridge(defaults: defaults, discover: { .ambiguous }, setup: { setup },
                                    exporter: { _ in fatalError("History-only setup activated Workouts") },
                                    refresh: { selected in
            precondition(selected.path == folder.path)
            return valid
        })
        await history.findWorkspace()
        await history.connectSuggested(test: false)
        precondition(history.workspace == nil)
        try render(history, name: "ambiguous")
        history.choose(root)
        precondition(history.discovery == .unavailable)
        history.choose(parent)
        precondition(history.discovery?.folder?.path == folder.path && history.workspace == nil)
        try render(history, name: "manual")
        precondition(history.discovery?.folder?.path == folder.path, "Reopening the sheet must keep the reviewed selection")
        await history.connectSuggested(test: false)
        precondition(history.workspace?.path == folder.path && history.result?.exports == valid.exports)
        precondition(history.schedule.lastSuccess == nil && !history.schedule.weekly)
        history.disconnect()
        print("Verified guided setup, saved-folder priority, permission checks, archive rejection, retry and history only.")
    }

    static func checkNavigationOnly(defaults: UserDefaults) async throws {
        var setup = ExportSetup(installed: true, accessibility: false, companionScheduled: false)
        var visits = 0
        var fail = true
        var overlap: (() async -> Void)?
        let bridge = WorkoutBridge(defaults: defaults, discover: { .missing }, setup: { setup },
                                   exporter: { _ in fatalError("Navigation opened an export") },
                                   openExportScreen: {
            visits += 1
            await overlap?()
            if fail { throw MacroFactorExport.ExportError.unavailable("sidebar access") }
        }, refresh: { _ in fatalError("Navigation imported a workspace") })
        await bridge.showExportScreen()
        precondition(visits == 0 && !bridge.navigating && bridge.navigationIssue == nil)
        setup.accessibility = true
        await bridge.showExportScreen()
        precondition(visits == 1 && bridge.navigationIssue?.contains("screen access") == true && !bridge.exportScreenReady)
        // An already open More page needs no screen permission.
        fail = false
        await bridge.showExportScreen()
        precondition(visits == 2 && bridge.navigationIssue == nil && bridge.exportScreenReady)
        precondition(bridge.workspace == nil && bridge.schedule.lastSuccess == nil && !bridge.schedule.weekly)
        precondition(defaults.string(forKey: "workoutBridgeWorkspace") == nil)
        precondition(defaults.data(forKey: "workoutBridgeExports") == nil)
        bridge.finishSetup()
        precondition(!bridge.exportScreenReady)
        let path = "/Users/Shared/Example Bridge/local-data"
        let schedule = ExportSchedule(workspace: path, weekly: true, lastSuccess: Date())
        let saved = try JSONEncoder().encode(schedule)
        defaults.set(path, forKey: "workoutBridgeWorkspace")
        defaults.set(saved, forKey: "workoutBridgeExports")
        setup.screenAccess = true
        let connected = WorkoutBridge(defaults: defaults, setup: { setup },
                                      exporter: { _ in fatalError("Preview allowed an overlapping export") },
                                      openExportScreen: {
            visits += 1
            await overlap?()
        }, refresh: { _ in fatalError("Preview refreshed history") })
        overlap = {
            precondition(connected.navigating)
            await connected.showExportScreen()
            await connected.exportWorkouts()
            await connected.automaticCheck()
            connected.setWeekly(false)
            connected.disconnect()
        }
        await connected.showExportScreen()
        overlap = nil
        precondition(visits == 3 && connected.schedule.weekly && connected.workspace?.path == path)
        precondition(defaults.data(forKey: "workoutBridgeExports") == saved && connected.exportScreenReady)
        try render(connected, name: "navigation-ready")
        connected.disconnect()
        print("Verified navigation preview has no export, archive or scheduling side effects.")
    }

    static func main() async throws {
        _ = NSApplication.shared
        precondition(NSApp.activationPolicy() == .prohibited && !NSApp.isActive)
        NSApp.finishLaunching()
        precondition(!NSApp.isActive)
        let suite = "Cadence.WorkoutBridge.Test.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = FileManager.default.temporaryDirectory.appending(path: "bridge-\(UUID())")
            .standardizedFileURL.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = FileManager.default.temporaryDirectory.appending(path: "wrong-\(UUID())")
        let valid = WorkoutResult(exports: 2, sets: 9, days: 3, latest: "2024-03-30",
                                  conflicts: 1, changed: false)
        try await checkStaging(in: folder, result: valid)
        try checkDiscovery(in: folder.appending(path: "discovery"))
        try await checkGuidedSetup(in: folder, defaults: defaults, valid: valid)
        try await checkNavigationOnly(defaults: defaults)
        let controller = WorkoutBridge(defaults: defaults, discover: { .missing }, setup: {
            ExportSetup(installed: false, accessibility: false, companionScheduled: false)
        }, refresh: { url in
            if url.lastPathComponent == folder.lastPathComponent { return valid }
            throw HistoryEngine.Failure.workspace
        })
        await controller.findWorkspace()
        try render(controller, name: "choose")
        await controller.connect(other)
        precondition(controller.workspace == nil, "Rejected workspace must not become paired")
        await controller.connect(folder)
        precondition(controller.workspace?.lastPathComponent == folder.lastPathComponent && controller.result?.sets == 9)
        precondition(controller.refreshed == 1, "First successful check must refresh the dashboard")
        try render(controller, name: "connected")
        await controller.check()
        precondition(controller.refreshed == 1, "Unchanged reviews should not repeatedly reload")
        let attempts = Attempts()
        var intervals: [Duration] = []
        let restored = WorkoutBridge(defaults: defaults, sleep: { delay in
            intervals.append(delay)
            if intervals.count == 2 { throw CancellationError() }
        }, refresh: { _ in
            if await attempts.next() == 1 { throw HistoryEngine.Failure.workspace }
            return valid
        })
        precondition(restored.workspace?.lastPathComponent == folder.lastPathComponent, "Connection must survive app relaunch")
        restored.launch()
        restored.launch()
        for _ in 0..<200 where intervals.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
        precondition(intervals == [.seconds(120), .seconds(120)])
        precondition(restored.refreshed == 1 && restored.problem == nil, "Retry should recover on launch")
        restored.disconnect()
        await restored.check()
        let count = await attempts.count
        precondition(count == 2, "No checks after disconnect")
        precondition(restored.workspace == nil && defaults.string(forKey: "workoutBridgeWorkspace") == nil)
        let empty = WorkoutBridge(defaults: defaults, refresh: { _ in throw HistoryEngine.Failure.empty })
        await empty.connect(folder)
        precondition(empty.workspace?.lastPathComponent == folder.lastPathComponent, "A valid empty Bridge workspace may be remembered")
        precondition(empty.problem != nil)
        empty.disconnect()
        let invalid = WorkoutBridge(defaults: defaults, refresh: { _ in throw HistoryEngine.Failure.invalidArchive })
        await invalid.connect(folder)
        precondition(invalid.workspace == nil)
        precondition(invalid.problem?.contains("Bridge folder was found") == true)
        precondition(invalid.problem?.contains("Source status") == true)
        invalid.disconnect()
        controller.disconnect()
        try await checkSchedule(folder: folder, defaults: defaults, valid: valid)
        try await checkCatchUp(folder: folder, defaults: defaults, valid: valid)
        checkLocalSaturdays()
        print("Verified connection, automatic retries, restore, no-op refresh, empty archive and disconnect.")
    }
}
