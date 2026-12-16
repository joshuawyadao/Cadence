@preconcurrency import Dispatch
import Foundation
import Network
import Security

enum PeerTransportError: Error { case invalidKey, unavailable, oversized, interrupted, timedOut }

private enum PeerWire {
    static let maximum = 64 * 1024 * 1024
    static let serviceType = "_saturday._tcp"
    static let queue = DispatchQueue(label: "Saturday.peer.transport", qos: .utility)

    static func parameters(_ key: Data) throws -> NWParameters {
        guard key.count == 32 else { throw PeerTransportError.invalidKey }
        let tls = NWProtocolTLS.Options()
        let identity = Data("saturday-peer-v1".utf8)
        key.withUnsafeBytes { keyBytes in
            identity.withUnsafeBytes { identityBytes in
                sec_protocol_options_add_pre_shared_key(tls.securityProtocolOptions,
                    DispatchData(bytes: keyBytes) as __DispatchData,
                    DispatchData(bytes: identityBytes) as __DispatchData)
            }
        }
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        sec_protocol_options_append_tls_ciphersuite(tls.securityProtocolOptions,
            tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        let result = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        return result
    }

    static func authenticated(_ connection: NWConnection) -> Bool {
        guard let tls = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata
        else { return false }
        let suite = sec_protocol_metadata_get_negotiated_tls_ciphersuite(tls.securityProtocolMetadata)
        return suite.rawValue == UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256)
    }

    static func frame(_ data: Data) throws -> Data {
        guard data.count <= maximum else { throw PeerTransportError.oversized }
        var length = UInt32(data.count).bigEndian
        return withUnsafeBytes(of: &length) { Data($0) } + data
    }

    static func receive(_ connection: NWConnection, limit: Int = maximum,
                        completion: @escaping (Result<Data, Error>) -> Void) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { header, _, _, error in
            if let error { completion(.failure(error)); return }
            guard let header, header.count == 4 else { completion(.failure(PeerTransportError.interrupted)); return }
            let size = header.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            guard size <= limit else { completion(.failure(PeerTransportError.oversized)); return }
            let buffer = BodyBuffer(count: Int(size), completion: completion)
            buffer.read(from: connection)
        }
    }

    private final class BodyBuffer {
        let count: Int
        var bytes: Data
        let completion: (Result<Data, Error>) -> Void
        init(count: Int, completion: @escaping (Result<Data, Error>) -> Void) {
            self.count = count
            self.completion = completion
            self.bytes = Data(capacity: count)
        }
        func read(from connection: NWConnection) {
            if bytes.count == count { completion(.success(bytes)); return }
            connection.receive(minimumIncompleteLength: 1, maximumLength: min(64 * 1024, count - bytes.count)) {
                chunk, _, complete, error in
                if let error { self.completion(.failure(error)); return }
                guard let chunk, !chunk.isEmpty else {
                    self.completion(.failure(PeerTransportError.interrupted)); return
                }
                self.bytes.append(chunk)
                if complete && self.bytes.count != self.count {
                    self.completion(.failure(PeerTransportError.interrupted)); return
                }
                self.read(from: connection)
            }
        }
    }
}

private final class Once<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var callback: ((Result<T, Error>) -> Void)?
    init(_ callback: @escaping (Result<T, Error>) -> Void) { self.callback = callback }
    func finish(_ result: Result<T, Error>) {
        lock.lock()
        let action = callback
        callback = nil
        lock.unlock()
        action?(result)
    }
}

enum PeerTransport {
    static func request(_ body: Data, service: UUID, key: Data, timeout: TimeInterval = 30) async throws -> Data {
        let endpoint = NWEndpoint.service(name: service.uuidString.lowercased(), type: PeerWire.serviceType,
                                          domain: "local.", interface: nil)
        return try await request(body, endpoint: endpoint, key: key, timeout: timeout)
    }

    private static func request(_ body: Data, endpoint: NWEndpoint, key: Data, timeout: TimeInterval) async throws -> Data {
        let framed = try PeerWire.frame(body)
        let parameters = try PeerWire.parameters(key)
        let connection = NWConnection(to: endpoint, using: parameters)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let done = Once<Data> { result in
                    connection.stateUpdateHandler = nil
                    connection.cancel()
                    continuation.resume(with: result)
                }
                PeerWire.queue.asyncAfter(deadline: .now() + max(1, timeout)) {
                    done.finish(.failure(PeerTransportError.timedOut))
                }
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        guard PeerWire.authenticated(connection) else {
                            done.finish(.failure(PeerTransportError.invalidKey))
                            return
                        }
                        connection.send(content: framed, completion: .contentProcessed { error in
                            if let error { done.finish(.failure(error)); return }
                            PeerWire.receive(connection) { done.finish($0) }
                        })
                    case .failed(let error): done.finish(.failure(error))
                    case .cancelled: done.finish(.failure(PeerTransportError.interrupted))
                    default: break
                    }
                }
                if Task.isCancelled {
                    done.finish(.failure(CancellationError()))
                } else {
                    connection.start(queue: PeerWire.queue)
                }
            }
        } onCancel: {
            connection.cancel()
        }
    }
}

final class PeerListener {
    private let listener: NWListener
    private let handler: @Sendable (Data) async throws -> Data
    private let lock = NSLock()
    private var active: [ObjectIdentifier: NWConnection] = [:]
    private var stopped = false
    private let maximumConnections = 2

    init(service: UUID, key: Data, handler: @escaping @Sendable (Data) async throws -> Data) throws {
        self.listener = try NWListener(using: PeerWire.parameters(key))
        self.listener.service = NWListener.Service(name: service.uuidString.lowercased(), type: PeerWire.serviceType)
        self.handler = handler
    }

    func start(onFailure: @escaping @Sendable () -> Void = {}) async throws {
        try await withCheckedThrowingContinuation { continuation in
            let done = Once<Void> { continuation.resume(with: $0) }
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: done.finish(.success(()))
                case .failed(let error):
                    done.finish(.failure(error))
                    onFailure()
                case .cancelled: done.finish(.failure(PeerTransportError.interrupted))
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.start(queue: PeerWire.queue)
            PeerWire.queue.asyncAfter(deadline: .now() + 10) { done.finish(.failure(PeerTransportError.timedOut)) }
        }
    }

    func stop() {
        lock.lock()
        stopped = true
        let connections = Array(active.values)
        active.removeAll()
        lock.unlock()
        listener.cancel()
        connections.forEach { $0.cancel() }
    }

    private func accept(_ connection: NWConnection) {
        lock.lock()
        let allowed = !stopped && active.count < maximumConnections
        if allowed { active[ObjectIdentifier(connection)] = connection }
        lock.unlock()
        guard allowed else { connection.cancel(); return }
        let timer = DispatchWorkItem { connection.cancel() }
        PeerWire.queue.asyncAfter(deadline: .now() + 8, execute: timer)
        let finish = { [weak self] in
            connection.stateUpdateHandler = nil
            timer.cancel()
            connection.cancel()
            guard let self else { return }
            self.lock.lock()
            self.active.removeValue(forKey: ObjectIdentifier(connection))
            self.lock.unlock()
        }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                guard PeerWire.authenticated(connection) else { finish(); return }
                timer.cancel()
                let dataTimer = DispatchWorkItem { connection.cancel() }
                PeerWire.queue.asyncAfter(deadline: .now() + 120, execute: dataTimer)
                PeerWire.receive(connection) { result in
                    switch result {
                    case .failure:
                        dataTimer.cancel()
                        finish()
                    case .success(let data):
                        Task {
                            do {
                                let answer = try await self?.handler(data) ?? Data()
                                connection.send(content: try PeerWire.frame(answer), completion: .contentProcessed { _ in
                                    dataTimer.cancel()
                                    finish()
                                })
                            } catch {
                                dataTimer.cancel()
                                finish()
                            }
                        }
                    }
                }
            case .failed, .cancelled: finish()
            default: break
            }
        }
        connection.start(queue: PeerWire.queue)
    }
}
