#if os(iOS) || SYNC_TESTING
import Foundation

/// Coalesce notifications already waiting when a read starts. A notification
/// arriving during that read needs another pass before we acknowledge it.
@MainActor
final class HealthUpdateQueue {
    private let update: @MainActor () async -> Void
    private let timeout: Duration
    private var pending: [Int: () -> Void] = [:]
    private var nextID = 0
    private var processing: Task<Void, Never>?

    init(timeout: Duration = .seconds(20), update: @escaping @MainActor () async -> Void) {
        self.timeout = timeout
        self.update = update
    }

    func enqueue(_ completion: @escaping () -> Void) {
        nextID += 1
        let id = nextID
        // Release HealthKit even if the Mac becomes unreachable during a transfer.
        let expiry = Task { [weak self, timeout] in
            do { try await Task.sleep(for: timeout) } catch { return }
            self?.pending.removeValue(forKey: id)?()
        }
        pending[id] = {
            expiry.cancel()
            completion()
        }
        guard processing == nil else { return }
        processing = Task {
            while !Task.isCancelled {
                let through = nextID
                await update()
                for key in pending.keys where key <= through {
                    pending.removeValue(forKey: key)?()
                }
                if nextID == through { break }
            }
            processing = nil
        }
    }

    func stop() {
        processing?.cancel()
        let callbacks = pending.values
        pending.removeAll()
        for completion in callbacks { completion() }
    }
}
#endif

#if os(iOS)
import HealthKit

@MainActor
final class HealthObservation {
    private let store = HKHealthStore()
    private var queries: [HKObserverQuery] = []
    private var queue: HealthUpdateQueue?

    func start(onUnavailable: @escaping @MainActor () -> Void,
               onUpdate: @escaping @MainActor () async -> Void) {
        guard queries.isEmpty else { return }
        guard HKHealthStore.isHealthDataAvailable() else { onUnavailable(); return }
        let active = HealthUpdateQueue(update: onUpdate)
        queue = active
        for type in HealthKitReader().observedTypes {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, error in
                Task { @MainActor [weak self] in
                    guard self?.queue === active, error == nil else {
                        completion()
                        return
                    }
                    active.enqueue(completion)
                }
            }
            queries.append(query)
            store.execute(query)
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { [weak self] enabled, error in
                if !enabled || error != nil {
                    Task { @MainActor [weak self] in
                        guard self?.queue === active else { return }
                        onUnavailable()
                    }
                }
            }
        }
    }

    func stop() {
        queue?.stop()
        queue = nil
        for query in queries {
            store.stop(query)
            if let type = query.objectType {
                store.disableBackgroundDelivery(for: type) { _, _ in }
            }
        }
        queries.removeAll()
    }
}
#endif
