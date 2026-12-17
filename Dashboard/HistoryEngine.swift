#if os(macOS)
import Foundation

struct WorkoutResult: Decodable, Sendable {
    let exports: Int
    let sets: Int
    let days: Int
    let latest: String
    let conflicts: Int
    let changed: Bool
}

enum HistoryEngine {
    enum Failure: Error {
        case missingRuntime, missingBundle, failed, oversized, workspace, empty, invalidArchive
    }

    // The database and the two report files are published by one process at a time.
    private static let queue = DispatchQueue(label: "Cadence.history", qos: .utility)

    private static func run(_ body: Data, workouts: Bool) async throws -> Data {
        guard let root = Bundle.main.resourceURL else { throw Failure.missingBundle }
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result {
                    try perform(body, bundleRoot: root, workouts: workouts)
                })
            }
        }
    }

    static func exchange(_ body: Data) async throws -> Data {
        try await run(body, workouts: false)
    }

    static func refreshWorkouts(at workspace: URL) async throws -> WorkoutResult {
        guard workspace.isFileURL else { throw Failure.workspace }
        let result = try await run(Data(workspace.path.utf8), workouts: true)
        return try JSONDecoder().decode(WorkoutResult.self, from: result)
    }

    // Injection lets synthetic tests use an isolated fixture directory.
    static func perform(_ body: Data, bundleRoot: URL, testHome: URL? = nil,
                        workouts: Bool = false) throws -> Data {
        guard body.count <= 64 * 1024 * 1024 else { throw Failure.oversized }
        // Only local UI can select this entry point. A paired request is always HealthKit.
        let script = bundleRoot.appending(path: workouts ? "History/cadence/bridge_sync.py" : "History/cadence/app_sync.py")
        guard FileManager.default.fileExists(atPath: script.path) else { throw Failure.missingBundle }
        let candidates = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
        guard let executable = candidates.first(where: { path in
            FileManager.default.isExecutableFile(atPath: path) &&
            ((try? pythonVersion(path)) ?? 0) >= 311
        }) else { throw Failure.missingRuntime }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["-I", "-S", "-B", script.path]
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": testHome?.path ?? NSHomeDirectory()]
        process.standardError = FileHandle.nullDevice
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        let deadline = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 180, execute: deadline)
        defer { deadline.cancel() }
        try input.fileHandleForWriting.write(contentsOf: body)
        try? input.fileHandleForWriting.close()
        let result = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if workouts, process.terminationReason == .exit {
            switch process.terminationStatus {
            case 10: throw Failure.workspace
            case 11: throw Failure.empty
            case 12: throw Failure.invalidArchive
            default: break
            }
        }
        guard process.terminationStatus == 0 else { throw Failure.failed }
        return result
    }

    private static func pythonVersion(_ path: String) throws -> Int {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = ["-I", "-S", "-c", "import sys;print(sys.version_info.major*100+sys.version_info.minor)"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try task.run()
        let value = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return Int(String(decoding: value, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
}
#endif
