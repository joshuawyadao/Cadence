#if os(iOS) || SYNC_TESTING
@MainActor
enum SyncSchedule {
    static func run(check: () async -> Bool,
                    sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) async {
        while !Task.isCancelled {
            let success = await check()
            do { try await sleep(.seconds(success ? 120 : 30)) } catch { return }
        }
    }
}
#endif

#if os(iOS)
import SwiftUI
import UIKit

final class HealthAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        PhoneSync.shared.launch()
        return true
    }

    func applicationProtectedDataDidBecomeAvailable(_ application: UIApplication) {
        Task { await PhoneSync.shared.resumeAfterUnlock() }
    }
}

@MainActor
final class PhoneSync: ObservableObject {
    static let shared = PhoneSync()
    // The flag scopes Keychain access to this installation. It contains no peer details.
    private static let enabled = "automaticHealthSync"
    private let store = DeviceKeychain()
    private let observer = HealthObservation()
    @Published private(set) var paired = UserDefaults.standard.bool(forKey: PhoneSync.enabled)
    @Published private(set) var working = false
    @Published private(set) var latest: DashboardSnapshot?
    @Published private(set) var lastSync: HealthSyncStatus?
    @Published private(set) var problem: String?
    private var inFlight: Task<Void, Never>?
    private var waitingForUnlock = false

    @Published private(set) var backgroundUnavailable = false

    func launch() {
        guard paired else { return }
        observe()
        restoreReview()
    }

    private func restoreReview() {
        guard paired, latest == nil, UIApplication.shared.isProtectedDataAvailable,
              let folder = try? HealthSync.storage(),
              let cached = try? HealthSync.cachedReview(in: folder) else { return }
        latest = cached
        if let date = try? folder.appending(path: "latest").resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate {
            lastSync = HealthSyncStatus(date: date, change: nil)
        }
    }

    private func observe() {
        observer.start(onUnavailable: { [weak self] in
            self?.backgroundUnavailable = true
        }) { [weak self] in
            guard let self else { return }
            // Changes can arrive after the in-flight query already read this type.
            if let running = self.inFlight { await running.value }
            await self.refresh()
        }
    }

    func pair(_ invitation: SyncInvitation) async {
        guard !paired, !working else { return }
        working = true
        problem = nil
        do {
            let progress = try HealthSync.storage().appending(path: "progress")
            _ = try HealthSync.cursor(for: invitation.revision, at: progress)
            try await HealthKitReader().authorize()
            let link = try await invitation.enroll()
            try store.save(link)
            UserDefaults.standard.set(true, forKey: Self.enabled)
            paired = true
        } catch {
            problem = Self.message(error, pairing: true)
        }
        working = false
        if paired {
            observe()
            await refresh()
        }
    }

    // Foreground checks also cover a Mac that was asleep during a HealthKit wake.
    func foreground() async {
        restoreReview()
        await SyncSchedule.run {
            if paired { await refresh() }
            return problem == nil
        }
    }

    func resumeAfterUnlock() async {
        guard paired, waitingForUnlock else { return }
        restoreReview()
        await refresh()
    }

    func refresh() async {
        guard paired else { return }
        guard UIApplication.shared.isProtectedDataAvailable else {
            waitingForUnlock = true
            return
        }
        if let inFlight { await inFlight.value; return }
        guard !working else { return }
        waitingForUnlock = false
        working = true
        let task = Task { @MainActor in
            defer {
                working = false
                inFlight = nil
            }
            do {
                guard let link = try store.load() else { throw LinkError.keychain }
                let result = try await HealthSync.shared.sync(with: link)
                latest = result.review
                lastSync = HealthSyncStatus(date: Date(), change: result.change)
                problem = nil
            } catch {
                guard UIApplication.shared.isProtectedDataAvailable else {
                    waitingForUnlock = true
                    return
                }
                problem = Self.message(error, pairing: false)
            }
        }
        inFlight = task
        await task.value
    }

    func disconnect() {
        guard !working else { return }
        do {
            try store.remove()
            observer.stop()
            waitingForUnlock = false
            backgroundUnavailable = false
            UserDefaults.standard.removeObject(forKey: Self.enabled)
            paired = false
            latest = nil
            lastSync = nil
            let cache = try HealthSync.storage().appending(path: "latest")
            if FileManager.default.fileExists(atPath: cache.path) {
                try FileManager.default.removeItem(at: cache)
            }
            problem = nil
        } catch {
            problem = "Couldn’t finish removing local pairing data. Unlock your phone and try again."
        }
    }

    static func message(_ error: Error, pairing: Bool) -> String {
        switch error {
        case HealthSyncError.noReadings:
            return "No readable records yet. Check your data and Cadence’s read access in Health."
        case HealthSyncError.differentHistory:
            return "This Mac’s history doesn’t match your last sync. Check that you’re using the original database."
        case HealthKitReader.ReaderError.tooManyChanges, HealthSyncError.tooLarge, PeerTransportError.oversized:
            return "This update is too large. Use a manual export on your Mac."
        case LinkError.keychain:
            return "Your pairing key is unavailable. Unlock your phone or disconnect both devices and pair again."
        default:
            return pairing
                ? "Couldn’t pair. Check local network and Health access, then use a current code from your Mac."
                : "Waiting for your Mac. Keep Cadence running there on the same Wi-Fi. We’ll retry automatically."
        }
    }
}
#endif
