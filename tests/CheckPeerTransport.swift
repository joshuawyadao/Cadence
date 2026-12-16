import Foundation
import Network

@main
struct CheckPeerTransport {
    static func main() async throws {
        let service = UUID()
        let key = Data(repeating: 7, count: 32)
        let listener = try PeerListener(service: service, key: key) { data in
            Data(data.reversed())
        }
        try await listener.start()
        defer { listener.stop() }
        let response = try await PeerTransport.request(Data("test".utf8), service: service, key: key, timeout: 6)
        precondition(String(decoding: response, as: UTF8.self) == "tset")
        do {
            _ = try await PeerTransport.request(Data("wrong".utf8), service: service,
                                                key: Data(repeating: 8, count: 32), timeout: 3)
            fatalError("Accepted a wrong key")
        } catch { print("Rejected wrong key") }
        let next = try await PeerTransport.request(Data("again".utf8), service: service, key: key, timeout: 6)
        precondition(String(decoding: next, as: UTF8.self) == "niaga")
        listener.stop()
        do {
            _ = try await PeerTransport.request(Data("offline".utf8), service: service, key: key, timeout: 2)
            fatalError("Connected after shutdown")
        } catch { print("Stopped listener rejects requests") }
        let cancelled = Task {
            try await PeerTransport.request(Data("cancel".utf8), service: UUID(), key: key, timeout: 5)
        }
        cancelled.cancel()
        do {
            _ = try await cancelled.value
            fatalError("Cancelled request completed")
        } catch { print("Cancelled request returned") }
        print("Authenticated and reconnected")
    }
}
