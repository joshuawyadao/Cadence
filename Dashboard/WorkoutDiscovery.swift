#if os(macOS)
import AppKit

/// Only inspect directory markers. The importer verifies archives after the user connects.
enum WorkoutDiscovery: Equatable, Sendable {
    case found(URL)
    case missing
    case unavailable
    case ambiguous

    var folder: URL? {
        if case .found(let url) = self { return url }
        return nil
    }

    static func current() -> Self {
        // The Mac Bridge dashboard uses QSettings("MacroFactor Workout Bridge", "Dashboard").
        let saved = CFPreferencesCopyValue("workspace" as CFString,
                                           "com.macrofactor-workout-bridge.Dashboard" as CFString,
                                           kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        if let saved {
            guard let path = saved as? String else { return .unavailable }
            if !path.isEmpty { return suggest(saved: path, candidates: []) }
        }
        let bridge = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.joshuawyadao.macrofactor-workout-bridge")
        return suggest(saved: nil, candidates: locations(bridgeApp: bridge, cadenceApp: Bundle.main.bundleURL))
    }

    static func locations(bridgeApp: URL?, cadenceApp: URL) -> [URL] {
        var roots = [URL]()
        if let app = bridgeApp {
            let parent = app.deletingLastPathComponent()
            roots.append(parent)
            if parent.lastPathComponent == "dist" { roots.append(parent.deletingLastPathComponent()) }
        }
        // Development builds often live in adjacent Cadence and Workout Bridge checkouts.
        var directory = cadenceApp.deletingLastPathComponent()
        for _ in 0..<6 {
            if directory.lastPathComponent == ".build" {
                let projects = directory.deletingLastPathComponent().deletingLastPathComponent()
                for name in ["MacroFactor Workout Bridge", "MacroFactor-Workout-Bridge"] {
                    roots.append(projects.appendingPathComponent(name, isDirectory: true))
                }
                break
            }
            directory.deleteLastPathComponent()
        }
        return roots.map { $0.appendingPathComponent("local-data", isDirectory: true) }
    }

    static func suggest(saved: String?, candidates: [URL]) -> Self {
        if let saved, !saved.isEmpty {
            // A moved or inaccessible workspace must never redirect imports to another dataset.
            guard saved.hasPrefix("/"), !saved.utf8.contains(0),
                  let folder = managed(URL(fileURLWithPath: saved, isDirectory: true)) else { return .unavailable }
            return .found(folder)
        }
        let matches = Set(candidates.compactMap(managed))
        guard let only = matches.first else { return .missing }
        return matches.count == 1 ? .found(only) : .ambiguous
    }

    static func selected(_ folder: URL) -> Self {
        guard folder.isFileURL, isDirectory(folder) else { return .unavailable }
        guard let root = managed(folder) ?? managed(folder.appendingPathComponent("local-data", isDirectory: true))
        else { return .unavailable }
        return .found(root)
    }

    private static func isDirectory(_ url: URL) -> Bool {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.type] as? FileAttributeType == .typeDirectory
    }

    private static func managed(_ root: URL) -> URL? {
        guard root.isFileURL, isDirectory(root) else { return nil }
        for path in ["inbox", "inbox/macrofactor", "archive", "archive/macrofactor", "manifests"] {
            guard isDirectory(root.appendingPathComponent(path, isDirectory: true)) else { return nil }
        }
        // A parent project folder may have been moved and linked from its former location.
        return URL(fileURLWithPath: root.resolvingSymlinksInPath().standardizedFileURL.path, isDirectory: true)
    }
}
#endif
