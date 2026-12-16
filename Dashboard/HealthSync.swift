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
// If the response is lost, the next code from the Mac identifies which cursor to use.
struct HealthJournal: Codable {
    let confirmed: HealthCursor
    var pending: HealthCursor?

    func cursor(for revision: String) throws -> HealthCursor {
        if confirmed.revision == revision { return confirmed }
        if let pending, pending.revision == revision { return pending }
        throw HealthSyncError.differentHistory
    }

    func accepting(_ data: Data) throws -> (HealthJournal, DashboardSnapshot) {
        struct Receipt: Decodable {
            let revision: String
            let review: DashboardSnapshot
        }
        let receipt = try DashboardSnapshot.decoder.decode(Receipt.self, from: data)
        guard let pending, receipt.revision == pending.revision else { throw HealthSyncError.rejected }
        return (HealthJournal(confirmed: pending), try receipt.review.validated())
    }
}

actor HealthSync {
    static let shared = HealthSync()
    private var busy = false

    func update(_ pairing: HealthPairing, journalURL: URL,
                read: ([String: Data], Date) async throws -> HealthChanges) async throws -> DashboardSnapshot {
        guard !busy else { throw HealthSyncError.busy }
        busy = true
        defer { busy = false }
        let journal: HealthJournal
        if FileManager.default.fileExists(atPath: journalURL.path) {
            journal = try JSONDecoder().decode(HealthJournal.self, from: Data(contentsOf: journalURL))
        } else {
            journal = HealthJournal(confirmed: .initial(now: Date()))
        }
        let cursor = try journal.cursor(for: pairing.revision)
        let changes = try await read(cursor.anchors, cursor.since)
        guard cursor.revision != "-" || !changes.samples.isEmpty else { throw HealthSyncError.noReadings }
        let batch = HealthBatch(parent: cursor.revision, samples: changes.samples, deleted: changes.deleted)
        let payload = try JSONEncoder().encode(batch)
        let next = HealthCursor(revision: batch.id.uuidString.lowercased(),
                                since: cursor.since, anchors: changes.anchors)
        let proposed = HealthJournal(confirmed: cursor, pending: next)
        // A stale QR code must not overwrite the cursor of an update with a lost receipt.
        let response = try await pairing.send(payload) {
            try Self.save(proposed, to: journalURL)
        }
        let (accepted, review) = try proposed.accepting(response)
        try Self.save(accepted, to: journalURL)
        return review
    }

    private static func save(_ journal: HealthJournal, to url: URL) throws {
        let data = try JSONEncoder().encode(journal)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    #if os(iOS)
    func sync(with pairing: HealthPairing) async throws -> DashboardSnapshot {
        var folder = URL.applicationSupportDirectory.appending(path: "HealthSync", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        return try await update(pairing, journalURL: folder.appending(path: "progress")) { anchors, since in
            try await HealthKitReader().read(from: anchors, since: since)
        }
    }
    #endif
}
#endif
