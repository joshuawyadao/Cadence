import Foundation

extension CheckWorkoutBridge {
    static func checkDiscovery(in root: URL) throws {
        let manager = FileManager.default
        func managed(_ name: String) throws -> URL {
            let folder = root.appending(path: name, directoryHint: .isDirectory)
            for child in ["inbox/macrofactor", "archive/macrofactor", "manifests"] {
                try manager.createDirectory(at: folder.appending(path: child, directoryHint: .isDirectory),
                                            withIntermediateDirectories: true)
            }
            return folder
        }
        func matches(_ suggestion: WorkoutDiscovery, _ folder: URL) -> Bool {
            if case let .found(actual) = suggestion {
                return actual.standardizedFileURL == folder.resolvingSymlinksInPath().standardizedFileURL
            }
            return false
        }

        let first = try managed("first/local-data")
        let second = try managed("second/local-data")
        let invalid = root.appending(path: "partial/local-data", directoryHint: .isDirectory)
        try manager.createDirectory(at: invalid.appending(path: "inbox", directoryHint: .isDirectory),
                                    withIntermediateDirectories: true)
        let missing = root.appending(path: "moved/local-data", directoryHint: .isDirectory)

        precondition(WorkoutDiscovery.suggest(saved: nil, candidates: []) == .missing)
        precondition(matches(WorkoutDiscovery.suggest(saved: nil, candidates: [invalid, first]), first))
        precondition(matches(WorkoutDiscovery.suggest(saved: first.path, candidates: [second]), first),
                     "A saved connection takes precedence over another installation")
        precondition(WorkoutDiscovery.suggest(saved: missing.path, candidates: [first]) == .unavailable,
                     "A moved saved folder must never silently select another dataset")
        precondition(WorkoutDiscovery.suggest(saved: invalid.path, candidates: [first]) == .unavailable)
        precondition(WorkoutDiscovery.suggest(saved: "relative/local-data", candidates: [first]) == .unavailable)
        precondition(WorkoutDiscovery.suggest(saved: nil, candidates: [first, second]) == .ambiguous)
        precondition(matches(WorkoutDiscovery.suggest(saved: nil, candidates: [first, first]), first),
                     "Duplicate installation paths must count as one folder")

        let alias = root.appending(path: "first-alias", directoryHint: .isDirectory)
        try manager.createSymbolicLink(at: alias, withDestinationURL: first.deletingLastPathComponent())
        precondition(matches(WorkoutDiscovery.suggest(saved: alias.appending(path: "local-data").path,
                                                      candidates: [second]), first),
                     "A moved project alias should resolve to the same managed workspace")
        precondition(matches(WorkoutDiscovery.suggest(saved: nil,
                                                      candidates: [alias.appending(path: "local-data"), first]), first))

        precondition(matches(WorkoutDiscovery.selected(first), first))
        precondition(matches(WorkoutDiscovery.selected(first.deletingLastPathComponent()), first),
                     "A manually chosen project folder may contain local-data")
        precondition(WorkoutDiscovery.selected(invalid) == .unavailable)
        precondition(WorkoutDiscovery.selected(missing) == .unavailable)

        let linkedRoot = root.appending(path: "linked-local-data", directoryHint: .isDirectory)
        try manager.createSymbolicLink(at: linkedRoot, withDestinationURL: first)
        precondition(WorkoutDiscovery.selected(linkedRoot) == .unavailable,
                     "Manual choice must reject a symlinked managed root")
        let linkedChild = try managed("linked-child/local-data")
        let child = linkedChild.appending(path: "manifests", directoryHint: .isDirectory)
        try manager.removeItem(at: child)
        try manager.createSymbolicLink(at: child, withDestinationURL: first.appending(path: "manifests"))
        precondition(WorkoutDiscovery.selected(linkedChild) == .unavailable)

        precondition(manager.fileExists(atPath: first.appending(path: "manifests").path))
        let manifests = try manager.contentsOfDirectory(atPath: first.appending(path: "manifests").path)
        precondition(manifests.isEmpty,
                     "Discovery should inspect managed folders without adding archives")
        print("Verified suggested and manual workspace discovery, saved path precedence and refusal to switch datasets.")
    }
}
