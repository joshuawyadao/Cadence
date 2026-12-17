import Foundation
import CryptoKit
import Security

enum LinkError: Error {
    case invalid, expired, unavailable, keychain, busy
}

/// The service name is public. Its random TLS key belongs only on the two devices.
struct SyncLink: Codable, Equatable, Sendable {
    let service: UUID
    let key: Data

    init() {
        service = UUID()
        key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    init(service: UUID, key: Data) throws {
        guard key.count == 32 else { throw LinkError.invalid }
        self.service = service
        self.key = key
    }

    func request(_ body: Data, timeout: TimeInterval = 10) async throws -> Data {
        try Task.checkCancellation()
        return try await PeerTransport.request(body, service: service, key: key, timeout: timeout)
    }

    func revision() async throws -> String {
        let value = String(decoding: try await request(Data()), as: UTF8.self)
        guard Self.validRevision(value) else { throw LinkError.invalid }
        return value
    }

    static func validRevision(_ value: String) -> Bool {
        value == "-" || UUID(uuidString: value)?.uuidString.lowercased() == value
    }
}

/// A short-lived invitation can only establish a separate, permanent pairing.
struct SyncInvitation {
    let bootstrap: SyncLink
    let revision: String

    init(revision: String) throws {
        guard SyncLink.validRevision(revision) else { throw LinkError.invalid }
        self.revision = revision
        bootstrap = SyncLink()
    }

    init(code: String) throws {
        let fields = code.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "|")
        guard fields.count == 4, fields[0] == "saturday2",
              let service = UUID(uuidString: fields[1]), let key = Data(base64Encoded: fields[2]),
              SyncLink.validRevision(fields[3]) else { throw LinkError.invalid }
        bootstrap = try SyncLink(service: service, key: key)
        revision = fields[3]
    }

    var code: String {
        ["saturday2", bootstrap.service.uuidString, bootstrap.key.base64EncodedString(), revision]
            .joined(separator: "|")
    }

    func enroll() async throws -> SyncLink {
        let permanent = SyncLink()
        let body = try JSONEncoder().encode(permanent)
        do {
            let confirmation = try await bootstrap.request(body, timeout: 20)
            guard confirmation == Data("paired".utf8) else { throw LinkError.invalid }
        } catch {
            // The Mac may already have switched keys before its reply reached the phone.
            try Task.checkCancellation()
            _ = try await permanent.revision()
        }
        return permanent
    }
}

protocol PairingStore {
    func load() throws -> SyncLink?
    func save(_ link: SyncLink) throws
    func remove() throws
}

struct DeviceKeychain: PairingStore {
    private var match: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "local.saturday.dashboard") + ".health-sync",
         kSecAttrAccount as String: "paired-device",
         kSecAttrSynchronizable as String: false]
    }

    func load() throws -> SyncLink? {
        var query = match
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        let result = SecItemCopyMatching(query as CFDictionary, &item)
        if result == errSecItemNotFound { return nil }
        guard result == errSecSuccess, let data = item as? Data else { throw LinkError.keychain }
        let link = try JSONDecoder().decode(SyncLink.self, from: data)
        guard link.key.count == 32 else { throw LinkError.invalid }
        return link
    }

    func save(_ link: SyncLink) throws {
        var fields: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(link)]
        #if os(iOS)
        fields[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        #endif
        let status = SecItemAdd(match.merging(fields) { _, value in value } as CFDictionary, nil)
        if status == errSecDuplicateItem {
            guard SecItemUpdate(match as CFDictionary, fields as CFDictionary) == errSecSuccess
            else { throw LinkError.keychain }
        } else if status != errSecSuccess { throw LinkError.keychain }
    }

    func remove() throws {
        let result = SecItemDelete(match as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw LinkError.keychain }
    }
}
