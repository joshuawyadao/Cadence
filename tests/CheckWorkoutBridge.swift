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
        precondition(image.width == 470 && image.height > 120)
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

    static func main() async throws {
        _ = NSApplication.shared
        NSApp.finishLaunching()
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
        let controller = WorkoutBridge(defaults: defaults, refresh: { url in
            if url.lastPathComponent == folder.lastPathComponent { return valid }
            throw HistoryEngine.Failure.workspace
        })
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
        }) { _ in
            if await attempts.next() == 1 { throw HistoryEngine.Failure.workspace }
            return valid
        }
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
        controller.disconnect()
        print("Verified connection, automatic retries, restore, no-op refresh, empty archive and disconnect.")
    }
}
