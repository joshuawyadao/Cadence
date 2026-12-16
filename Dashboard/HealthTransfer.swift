#if os(iOS) || SYNC_TESTING
import CryptoKit
import Foundation
import Security

struct HealthPairing {
    let host: String
    let port: UInt16
    let revision: String
    fileprivate let pin: Data
    fileprivate let token: String

    init(_ code: String) throws {
        let parts = code.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "|")
        guard parts.count == 6, parts[0] == "saturday1", Self.isLocal(parts[1]),
              let number = UInt16(parts[2]), number > 0, String(number) == parts[2],
              let digest = Data(base64Encoded: parts[3]), digest.count == 32,
              Data(base64Encoded: parts[4])?.count == 32,
              parts[5] == "-" || UUID(uuidString: parts[5])?.uuidString.lowercased() == parts[5]
        else { throw HealthSyncError.invalidCode }
        (host, port, pin, token, revision) = (parts[1], number, digest, parts[4], parts[5])
    }

    private static func isLocal(_ host: String) -> Bool {
        #if SYNC_TESTING
        if host == "127.0.0.1" { return true }
        #endif
        let bytes = host.components(separatedBy: ".").compactMap { UInt8($0) }
        guard bytes.count == 4, bytes.map({ String($0) }).joined(separator: ".") == host else {
            return false
        }
        return bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1]))
            || (bytes[0] == 192 && bytes[1] == 168)
    }

    func send(_ body: Data, onVerified: @escaping @Sendable () throws -> Void) async throws -> Data {
        guard body.count <= 64 * 1024 * 1024 else { throw HealthSyncError.tooLarge }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.allowsCellularAccess = false
        config.tlsMinimumSupportedProtocolVersion = .TLSv12
        config.timeoutIntervalForResource = 180
        let session = URLSession(configuration: config, delegate: PinnedMac(self, onVerified), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: "https://\(host):\(port)/update")!)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.mimeType == "application/json" else { throw HealthSyncError.rejected }
        return data
    }
}

/// Trust only the exact leaf certificate in the code shown by this Mac for this transfer.
private final class PinnedMac: NSObject, URLSessionTaskDelegate {
    let pairing: HealthPairing
    let onVerified: @Sendable () throws -> Void

    init(_ pairing: HealthPairing, _ onVerified: @escaping @Sendable () throws -> Void) {
        self.pairing = pairing
        self.onVerified = onVerified
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              space.host == pairing.host, space.port == Int(pairing.port),
              let trust = space.serverTrust,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let certificate = chain.first,
              Data(SHA256.hash(data: SecCertificateCopyData(certificate) as Data)) == pairing.pin else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        do {
            try onVerified()
            completionHandler(.useCredential, URLCredential(trust: trust))
        } catch {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif
