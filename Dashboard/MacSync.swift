#if os(macOS)
import SwiftUI
import ServiceManagement
import CoreImage.CIFilterBuiltins

@MainActor
final class MacSync: ObservableObject {
    static let shared = MacSync()
    @Published private(set) var invitation: SyncInvitation?
    @Published private(set) var paired = false
    @Published private(set) var starting = false
    @Published private(set) var ready = false
    @Published private(set) var working = false
    @Published private(set) var lastSync: HealthSyncStatus?
    @Published private(set) var problem: String?

    private let store: PairingStore
    private let engine: @Sendable (Data) async throws -> Data
    private var setup: PeerListener?
    private var listener: PeerListener?
    private var activeService: UUID?
    private var deadline: Date?
    private var expiry: Task<Void, Never>?
    private var pairAttempt: UUID?
    private var retry: Task<Void, Never>?

    init(store: PairingStore = DeviceKeychain(),
         engine: @escaping @Sendable (Data) async throws -> Data = { try await HistoryEngine.exchange($0) }) {
        self.store = store
        self.engine = engine
    }

    func restore() async {
        guard !starting, !ready, setup == nil else { return }
        starting = true
        defer { starting = false }
        do {
            guard let link = try store.load() else { return }
            paired = true
            try await listen(link, enrolling: false)
        } catch {
            problem = "Couldn’t start automatic sync. Check Keychain and local network access, then retry."
            scheduleRetry()
        }
    }

    private func scheduleRetry() {
        retry?.cancel()
        retry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            await self?.restore()
        }
    }

    func stopListening() {
        retry?.cancel()
        activeService = nil
        listener?.stop()
        listener = nil
        ready = false
    }

    func beginPairing() async {
        guard !paired, !starting, setup == nil else { return }
        let attempt = UUID()
        pairAttempt = attempt
        starting = true
        problem = nil
        defer { starting = false }
        do {
            guard try store.load() == nil else { throw LinkError.busy }
            let revision = try await engine(Data())
            guard pairAttempt == attempt else { return }
            try Task.checkCancellation()
            let invite = try SyncInvitation(revision: String(decoding: revision, as: UTF8.self))
            let boot = invite.bootstrap
            let server = try PeerListener(service: boot.service, key: boot.key) { [weak self] body in
                guard let self else { throw LinkError.unavailable }
                return try await self.enroll(body, service: boot.service)
            }
            setup = server
            try await server.start()
            guard setup === server, !Task.isCancelled else { throw CancellationError() }
            invitation = invite
            deadline = Date().addingTimeInterval(300)
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(300)) } catch { return }
                self?.cancelPairing()
            }
        } catch {
            cancelPairing()
            problem = Self.message(for: error)
        }
    }

    func cancelPairing() {
        pairAttempt = nil
        expiry?.cancel()
        expiry = nil
        deadline = nil
        invitation = nil
        setup?.stop()
        setup = nil
    }

    private func enroll(_ body: Data, service: UUID) async throws -> Data {
        guard !starting, !paired, let invite = invitation, invite.bootstrap.service == service,
              let deadline, deadline > Date(), body.count < 512 else { throw LinkError.expired }
        let link = try JSONDecoder().decode(SyncLink.self, from: body)
        guard link.service != service, link.key != invite.bootstrap.key,
              link.key.count == 32 else { throw LinkError.invalid }

        starting = true
        defer { starting = false }
        do {
            try await listen(link, enrolling: true)
            // Retire the invitation immediately. Allow the in-flight reply to drain.
            let retired = setup
            setup = nil
            cancelPairing()
            Task {
                try? await Task.sleep(for: .seconds(2))
                retired?.stop()
            }
            return Data("paired".utf8)
        } catch {
            problem = Self.message(for: error)
            throw error
        }
    }

    private func listen(_ link: SyncLink, enrolling: Bool) async throws {
        let server = try PeerListener(service: link.service, key: link.key) { [weak self] data in
            guard let self else { throw LinkError.unavailable }
            return try await self.handle(data, service: link.service)
        }
        do {
            try await server.start { [weak self] in
                Task { @MainActor in
                    guard let self, self.activeService == link.service else { return }
                    self.stopListening()
                    self.scheduleRetry()
                }
            }
            if enrolling {
                guard let deadline, deadline > Date(), invitation != nil else { throw LinkError.expired }
                try store.save(link)
            }
            activeService = link.service
            listener = server
            paired = true
            ready = true
            problem = nil
        } catch {
            server.stop()
            throw error
        }
    }

    // Compare the same batch and receipt, even if the listener restarted after
    // the probe. Only decode the headers, away from the main actor.
    private nonisolated static func change(for data: Data, receipt: Data) async -> HealthSyncStatus.Change? {
        struct Batch: Decodable { let id: UUID; let parent: String }
        struct Receipt: Decodable { let revision: String }
        let decoder = JSONDecoder()
        guard let batch = try? decoder.decode(Batch.self, from: data),
              let result = try? decoder.decode(Receipt.self, from: receipt),
              result.revision != "-",
              result.revision == batch.parent || result.revision == batch.id.uuidString.lowercased()
        else { return nil }
        return HealthSyncStatus.Change(previous: batch.parent, accepted: result.revision)
    }

    private func handle(_ data: Data, service: UUID) async throws -> Data {
        guard activeService == service, ready, !working else { throw LinkError.busy }
        working = true
        defer { working = false }
        do {
            let result = try await engine(data)
            let change = data.isEmpty ? nil : await Self.change(for: data, receipt: result)
            guard activeService == service else { throw LinkError.unavailable }
            if let change {
                lastSync = HealthSyncStatus(date: Date(), change: change)
                problem = nil
            }
            return result
        } catch {
            problem = Self.message(for: error)
            throw error
        }
    }

    func disconnect() {
        guard !starting else { return }
        cancelPairing()
        stopListening()
        do {
            try store.remove()
            lastSync = nil
            paired = false
            problem = nil
        } catch {
            problem = "Sync stopped. Unlock Keychain and retry disconnecting before restarting Cadence."
        }
    }

    private static func message(for error: Error) -> String {
        if case HistoryEngine.Failure.missingRuntime = error {
            return "Install Python 3.11 or later with Homebrew or the Python installer, then try again."
        }
        if error is HistoryEngine.Failure {
            return "Cadence couldn’t update local history. Check the database and your Mac’s available storage."
        }
        return "Couldn’t connect. Allow local network access and check that both devices are on the same Wi-Fi."
    }
}

struct MacSyncView: View {
    @ObservedObject var sync: MacSync
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemoval = false
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginProblem = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("iPhone sync", systemImage: "iphone.and.arrow.forward").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if sync.paired {
                Label(sync.ready ? "Paired with your iPhone" : "Receiver stopped",
                      systemImage: sync.ready ? "checkmark.circle.fill" : "pause.circle")
                    .foregroundStyle(sync.ready ? Color.green : Color.secondary)
                Text("Keep Cadence running on this Mac. Your iPhone will send Health changes and receive a refreshed review when both devices are available.")
                if sync.working { ProgressView("Updating history…").controlSize(.small) }
                else if let last = sync.lastSync {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last sync \(last.date.formatted())").foregroundStyle(.secondary)
                        if let change = last.change { Text(change.rawValue) }
                    }
                }
                else if sync.ready { Text("Waiting for your iPhone").foregroundStyle(.secondary) }
                HStack {
                    if !sync.ready { Button("Retry") { Task { await sync.restore() } } }
                    Button("Disconnect iPhone", role: .destructive) { confirmRemoval = true }
                }
                .disabled(sync.starting || sync.working)
            } else if let invitation = sync.invitation {
                Text("On your iPhone, open Cadence, choose Sync Apple Health and scan this code. Only pair your own devices.")
                if let image = qrImage(invitation.code) {
                    Image(nsImage: image).interpolation(.none).resizable().frame(width: 222, height: 222)
                        .padding(24).background(.white, in: RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: .infinity).accessibilityLabel("One-time pairing code")
                }
                DisclosureGroup("Use a text code instead") {
                    Text(invitation.code).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                }
                Text("Keep this code private. It expires in five minutes.").foregroundStyle(.secondary)
            } else {
                Text("Pair once to sync weight, steps, sleep and resting heart rate on your local network. This Mac stores your history and returns the full review, including workouts and nutrition.")
                if sync.starting { ProgressView("Preparing…").controlSize(.small) }
                else { Button("Pair iPhone") { Task { await sync.beginPairing() } }.buttonStyle(.borderedProminent) }
            }
            if let problem = sync.problem { Label(problem, systemImage: "exclamationmark.triangle") }
            Divider()
            Toggle("Open Cadence when I log in", isOn: Binding(get: { login }, set: setLogin))
            if loginProblem {
                Button("Review Login Items in System Settings") { SMAppService.openSystemSettingsLoginItems() }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 440)
        .onDisappear { sync.cancelPairing() }
        .confirmationDialog("Disconnect this iPhone?", isPresented: $confirmRemoval) {
            Button("Disconnect", role: .destructive) { sync.disconnect() }
        } message: { Text("This stops sync and removes the pairing key. Your Mac history stays in place.") }
    }

    private func qrImage(_ code: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(code.utf8)
        guard let output = filter.outputImage else { return nil }
        guard let bitmap = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: bitmap, size: output.extent.size)
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginProblem = SMAppService.mainApp.status == .requiresApproval
        } catch { loginProblem = true }
        login = SMAppService.mainApp.status == .enabled
    }
}
#endif
