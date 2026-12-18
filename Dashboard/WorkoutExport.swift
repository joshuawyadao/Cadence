#if os(macOS)
import AppKit
import ApplicationServices
import Darwin

struct ExportSetup {
    var installed: Bool
    var accessibility: Bool
    var companionScheduled: Bool
    var screenAccess = false
    var ready: Bool { installed && accessibility }

    @MainActor static func current() -> ExportSetup {
        let job = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/LaunchAgents/org.workoutbridge.sync.weekly.plist")
        return ExportSetup(
            installed: NSWorkspace.shared.urlForApplication(withBundleIdentifier: MacroFactorExport.bundleID) != nil,
            accessibility: AXIsProcessTrusted(),
            companionScheduled: FileManager.default.fileExists(atPath: job.path),
            screenAccess: CGPreflightScreenCaptureAccess()
        )
    }

    @MainActor static func sessionAvailable() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              session[kCGSessionOnConsoleKey] as? Bool == true,
              session[kCGSessionLoginDoneKey] as? Bool == true,
              session["CGSSessionScreenIsLocked"] as? Bool != true,
              CGDisplayIsAsleep(CGMainDisplayID()) == 0,
              let foreground = NSWorkspace.shared.frontmostApplication else { return false }
        return foreground.bundleIdentifier != "com.apple.loginwindow"
    }
}

struct ExportSchedule: Codable {
    let workspace: String
    var weekly = false
    var lastAttempt: Date?
    var lastSuccess: Date?
    var issue: String?

    func due(at date: Date, calendar: Calendar = .current) -> Bool {
        guard weekly, lastSuccess != nil, calendar.component(.weekday, from: date) == 7,
              (8..<12).contains(calendar.component(.hour, from: date)) else { return false }
        return lastAttempt.map { !calendar.isDate($0, inSameDayAs: date) } ?? true
    }
}

enum WorkoutExport {
    @MainActor private static func launchApp() async throws {
        guard AXIsProcessTrusted(),
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MacroFactorExport.bundleID) else {
            throw ExportFailure("Check MacroFactor Workouts and allow Cadence in Accessibility settings.")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        guard app.bundleIdentifier == MacroFactorExport.bundleID else {
            throw ExportFailure("Couldn’t open MacroFactor Workouts. Check the installed app and try again.")
        }
    }

    static func run(workspace: URL) async throws -> WorkoutResult {
        try await stage(in: FileManager.default.temporaryDirectory, source: MacroFactorExport(),
                        launch: { try await launchApp() }) { file in
            try await HistoryEngine.importExport(at: file, into: workspace)
        }
    }

    static func openExportScreen() async throws {
        let lock = try acquireLock(in: FileManager.default.temporaryDirectory)
        defer { close(lock) }
        try await launchApp()
        try await Task.detached(priority: .userInitiated) {
            try MacroFactorExport().openExportScreen()
        }.value
    }

    private static func acquireLock(in temporary: URL) throws -> Int32 {
        let lock = open(temporary.appending(path: "org.workoutbridge.sync.lock").path,
                        O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lock >= 0 else { throw ExportFailure("Couldn’t lock the workout export. Try again.") }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            close(lock)
            throw ExportFailure("Another workout export is running. Try again when it finishes.")
        }
        return lock
    }

    // Share Workout Sync's advisory lock before activating the app. Keep it until
    // the importer is finished with the file, including manual or failed attempts.
    static func stage(in temporary: URL, source: any WorkoutLogSource,
                      launch: @MainActor () async throws -> Void,
                      publish: (URL) async throws -> WorkoutResult) async throws -> WorkoutResult {
        let lock = try acquireLock(in: temporary)
        defer { close(lock) }
        let folder = temporary.appending(path: "Cadence-Workout-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        try await launch()
        // AX discovery and save-panel polling must stay off the main thread.
        let file = try await Task.detached(priority: .userInitiated) {
            try source.export(to: folder)
        }.value
        guard file.isFileURL, file.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path,
              try MacroFactorExport.candidateExportFile(in: folder)?.lastPathComponent == file.lastPathComponent else {
            throw ExportFailure("MacroFactor didn’t save a single workout log in the export folder.")
        }
        return try await publish(file)
    }
}
#endif
