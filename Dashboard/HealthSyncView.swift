#if os(iOS)
import SwiftUI

struct HealthSyncView: View {
    let onReview: (DashboardSnapshot) -> Void
    @ObservedObject private var sync = PhoneSync.shared
    @Environment(\.dismiss) private var dismiss
    @State private var scanning = false
    @State private var code = ""
    @State private var manual = false
    @State private var manualError: String?
    @State private var confirmRemoval = false

    private var invitation: SyncInvitation? { try? SyncInvitation(code: code) }
    private var oneTime: HealthPairing? { try? HealthPairing(code) }
    private var busy: Bool { sync.working || manual }

    var body: some View {
        NavigationStack {
            Form {
                if sync.paired {
                    connection
                } else if HealthKitReader.isAvailable {
                    pairing
                } else {
                    Text("Apple Health is unavailable on this device. You can still choose a summary from Files.")
                }
                if let problem = manualError ?? sync.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.callout)
                }
            }
            .navigationTitle("Apple Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.disabled(manual || (!sync.paired && sync.working))
                }
            }
            .sheet(isPresented: $scanning) {
                PairingScanner { code = $0 }
            }
            .interactiveDismissDisabled(manual || (!sync.paired && sync.working))
            .confirmationDialog("Disconnect this Mac?", isPresented: $confirmRemoval) {
                Button("Disconnect", role: .destructive) { sync.disconnect(); code = "" }
            } message: {
                Text("This stops automatic sync and removes the saved review on this iPhone. Mac history stays intact. Disconnect in Cadence on your Mac to remove its key too.")
            }
        }
    }

    private var connection: some View {
        Group {
            Section {
                Label("Paired with your Mac", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                if let last = sync.lastSync {
                    LabeledContent("Last sync", value: last.date.formatted())
                    if let change = last.change {
                        LabeledContent("Result", value: change.rawValue)
                    }
                }
                if sync.working { ProgressView("Checking for updates…") }
                else { Button("Sync now") { Task { await sync.refresh() } } }
                if let latest = sync.latest {
                    Button("Open synced review") { onReview(latest); dismiss() }
                }
            } header: {
                Text("Automatic sync")
            } footer: {
                Text("Cadence checks when you open the app and when Health sends updates. Keep your Mac awake with Cadence running on the same Wi-Fi.")
            }
            if sync.backgroundUnavailable {
                Text("Background updates are unavailable. Open Cadence to sync.")
            }
            Section {
                Button("Disconnect Mac", role: .destructive) { confirmRemoval = true }.disabled(busy)
            } footer: {
                Text("Your last review stays available offline. You can change read access in Health.")
            }
        }
    }

    private var pairing: some View {
        Group {
            Section {
                Label("Weight, steps, sleep and resting heart rate", systemImage: "heart.text.square")
                Text("Choose what Cadence can read. Your iPhone sends changes to your Mac and saves the latest review for offline use.")
            } header: {
                Text("What you’ll share")
            }
            Section {
                Text("On your Mac, open Cadence and choose iPhone sync → Pair iPhone. Keep both devices on the same Wi-Fi.")
                Button { scanning = true } label: {
                    Label("Scan code", systemImage: "qrcode.viewfinder")
                }
                SecureField("Or paste a pairing code", text: $code)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onChange(of: code) { manualError = nil }
                if let oneTime {
                    LabeledContent("One-time transfer", value: oneTime.host)
                } else if invitation == nil && !code.isEmpty {
                    Text("Use the full code shown on your Mac.").foregroundStyle(.secondary)
                }
            } header: {
                Text("Pair once")
            } footer: {
                Text("Use only a code you created on your own Mac. The first sync covers 26 weeks plus this week.")
            }
            .disabled(busy)
            Section {
                if busy { ProgressView("Connecting…") }
                else if let oneTime {
                    Button("Sync once") { syncOnce(oneTime) }
                } else {
                    Button("Pair and sync automatically") {
                        guard let invitation else { return }
                        Task {
                            await sync.pair(invitation)
                            if sync.paired { code = "" }
                            if let review = sync.latest { onReview(review); dismiss() }
                        }
                    }
                    .disabled(invitation == nil)
                }
            } footer: {
                if oneTime != nil { Text("A Terminal code works once and won’t enable automatic sync.") }
                else { Text("Future syncs can run in the background. Disconnect on either device to stop them.") }
            }
        }
    }

    private func syncOnce(_ pairing: HealthPairing) {
        manual = true
        manualError = nil
        Task {
            defer { manual = false }
            do {
                let review = try await HealthSync.shared.sync(with: pairing)
                onReview(review)
                dismiss()
            } catch { manualError = PhoneSync.message(error, pairing: true) }
        }
    }
}
#endif
