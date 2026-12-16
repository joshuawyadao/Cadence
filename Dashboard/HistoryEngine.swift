#if os(macOS)
import Foundation

enum HistoryEngine {
    enum Failure: Error { case missingRuntime, missingBundle, failed, oversized }

    static func exchange(_ body: Data) async throws -> Data {
        try await Task.detached(priority: .utility) {
            guard let root = Bundle.main.resourceURL else { throw Failure.missingBundle }
            return try perform(body, bundleRoot: root)
        }.value
    }

    // Injection lets synthetic tests use an isolated fixture directory.
    static func perform(_ body: Data, bundleRoot: URL, testHome: URL? = nil) throws -> Data {
        guard body.count <= 64 * 1024 * 1024 else { throw Failure.oversized }
        let script = bundleRoot.appending(path: "History/saturday/app_sync.py")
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
