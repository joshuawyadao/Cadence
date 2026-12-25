#if os(iOS) || SYNC_TESTING
import Foundation

struct HealthSample: Encodable {
    let id: UUID
    let metric, source, start, end, zone, unit: String
    let value: Double
}

struct HealthDeletion: Encodable {
    let id: UUID
    let metric: String
}

struct HealthChanges {
    let samples: [HealthSample]
    let deleted: [HealthDeletion]
    let anchors: [String: Data]
}

struct HealthBatch: Encodable {
    let version = 1
    let id = UUID()
    let parent: String
    let samples: [HealthSample]
    let deleted: [HealthDeletion]
}

enum HealthSyncError: Error {
    case invalidCode, differentHistory, noReadings, tooLarge, rejected, busy
}

struct HealthCursor: Codable {
    let revision: String
    let since: Date
    let anchors: [String: Data]

    static func initial(now: Date) -> Self {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        let sunday = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        let start = calendar.date(byAdding: .weekOfYear, value: -26, to: sunday)!
        return Self(revision: "-", since: start, anchors: [:])
    }
}

// Save the proposed cursor before sending, without storing samples or pairing secrets.
// If a reply is lost, the authenticated Mac revision identifies which cursor to use.
struct HealthJournal: Codable {
    let confirmed: HealthCursor
    var pending: HealthCursor?

    func cursor(for revision: String) throws -> HealthCursor {
        if confirmed.revision == revision { return confirmed }
        if let pending, pending.revision == revision { return pending }
        throw HealthSyncError.differentHistory
    }

    struct Receipt: Decodable {
        let revision: String
        let review: DashboardSnapshot
    }

    func accepting(_ data: Data) throws -> (HealthJournal, DashboardSnapshot) {
        let receipt = try DashboardSnapshot.decoder.decode(Receipt.self, from: data)
        guard let pending, receipt.revision == pending.revision else { throw HealthSyncError.rejected }
        return (HealthJournal(confirmed: pending), try receipt.review.validated())
    }
}

actor HealthSync {
    typealias SyncResult = (review: DashboardSnapshot, change: HealthSyncStatus.Change)
    static let shared = HealthSync()
    private var busy = false

    static func cursor(for revision: String, at journalURL: URL) throws -> HealthCursor {
        let journal: HealthJournal
        if FileManager.default.fileExists(atPath: journalURL.path) {
            journal = try JSONDecoder().decode(HealthJournal.self, from: Data(contentsOf: journalURL))
        } else {
            journal = HealthJournal(confirmed: .initial(now: Date()))
        }
        return try journal.cursor(for: revision)
    }

    func update(_ pairing: HealthPairing, journalURL: URL,
                read: ([String: Data], Date) async throws -> HealthChanges) async throws -> DashboardSnapshot {
        try await reconcile(at: journalURL, paired: false, revision: { pairing.revision }, read: read) {
            payload, saveProgress in
            try await pairing.send(payload, onVerified: saveProgress)
        }.review
    }

    func update(_ link: SyncLink, journalURL: URL,
                read: ([String: Data], Date) async throws -> HealthChanges) async throws -> SyncResult {
        try await reconcile(at: journalURL, paired: true, revision: { try await link.revision() }, read: read) {
            payload, saveProgress in
            // The revision probe already authenticated the Mac with the saved device key.
            try saveProgress()
            return try await link.request(payload, timeout: 120)
        }
    }

    private func reconcile(at journalURL: URL, paired: Bool, revision: () async throws -> String,
                           read: ([String: Data], Date) async throws -> HealthChanges,
                           send: (Data, @escaping @Sendable () throws -> Void) async throws -> Data)
        async throws -> SyncResult {
        guard !busy else { throw HealthSyncError.busy }
        busy = true
        defer { busy = false }
        let current = try await revision()
        let cursor = try Self.cursor(for: current, at: journalURL)
        let changes = try await read(cursor.anchors, cursor.since)
        guard cursor.revision != "-" || !changes.samples.isEmpty else { throw HealthSyncError.noReadings }
        let batch = HealthBatch(parent: cursor.revision, samples: changes.samples, deleted: changes.deleted)
        let payload = try JSONEncoder().encode(batch)
        // The paired Mac returns a current review without writing an empty update.
        let unchanged = paired && changes.samples.isEmpty && changes.deleted.isEmpty
        let next = HealthCursor(revision: unchanged ? current : batch.id.uuidString.lowercased(),
                                since: cursor.since, anchors: changes.anchors)
        let proposed = HealthJournal(confirmed: cursor, pending: next)
        try Task.checkCancellation()
        let response = try await send(payload) {
            try Self.save(proposed, to: journalURL)
        }
        let (accepted, review) = try proposed.accepting(response)
        try Self.save(accepted, to: journalURL)
        if paired { try Self.write(response, to: journalURL.deletingLastPathComponent().appending(path: "latest")) }
        return (review, .init(previous: current, accepted: accepted.confirmed.revision))
    }

    private static func save(_ journal: HealthJournal, to url: URL) throws {
        try write(JSONEncoder().encode(journal), to: url)
    }

    static func cachedReview(in folder: URL) throws -> DashboardSnapshot {
        let data = try Data(contentsOf: folder.appending(path: "latest"))
        let receipt = try DashboardSnapshot.decoder.decode(HealthJournal.Receipt.self, from: data)
        return try receipt.review.validated()
    }

    private static func write(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    #if os(iOS)
    static func storage() throws -> URL {
        var folder = URL.applicationSupportDirectory.appending(path: "HealthSync", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        return folder
    }

    func sync(with link: SyncLink) async throws -> SyncResult {
        let folder = try Self.storage()
        return try await update(link, journalURL: folder.appending(path: "progress")) { anchors, since in
            try await HealthKitReader().read(from: anchors, since: since, requestAccess: false)
        }
    }

    func sync(with pairing: HealthPairing) async throws -> DashboardSnapshot {
        let folder = try Self.storage()
        return try await update(pairing, journalURL: folder.appending(path: "progress")) { anchors, since in
            try await HealthKitReader().read(from: anchors, since: since)
        }
    }
    #endif
}
#endif
