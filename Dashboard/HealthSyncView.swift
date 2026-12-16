#if os(iOS)
import SwiftUI

struct HealthSyncView: View {
    let onReview: (DashboardSnapshot) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scanning = false
    @State private var code = ""
    @State private var working = false
    @State private var problem: String?

    private var pairing: HealthPairing? { try? HealthPairing(code) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Weight, steps, sleep and resting heart rate", systemImage: "heart.text.square")
                    Text("Choose what Saturday can read and send to your Mac. The first sync covers 26 weeks plus this week. Later syncs send changes.")
                } header: {
                    Text("What you’ll share")
                }
                if HealthKitReader.isAvailable {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("On the same Wi-Fi network, run this from the Saturday project on your Mac.")
                            Text("python3 -m saturday --receive")
                                .font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        }
                        Button { scanning = true } label: {
                            Label("Scan code", systemImage: "qrcode.viewfinder")
                        }
                        SecureField("Or paste a pairing code", text: $code)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onChange(of: code) { problem = nil }
                        if let pairing {
                            LabeledContent("Mac address", value: pairing.host)
                        } else if !code.isEmpty {
                            Text("Use the full code shown on your Mac.").foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("Pair with your Mac")
                    } footer: {
                        Text("Use only your own Mac’s code. It grants access to your review and expires in five minutes.")
                    }
                    .disabled(working)

                    Section {
                        if working {
                            ProgressView("Updating your review…")
                        } else {
                            Button("Sync with Mac") {
                                if let pairing { sync(pairing) }
                            }
                            .disabled(pairing == nil)
                        }
                        if let problem {
                            Label(problem, systemImage: "exclamationmark.triangle")
                                .font(.callout).accessibilityLabel(problem)
                        }
                    } footer: {
                        Text("Your Mac keeps the history and returns a review for this session. Saturday saves sync progress on this device. You can change read access in Health.")
                    }
                } else {
                    Text("Apple Health is unavailable on this device. You can still choose a summary from Files.")
                }
            }
            .navigationTitle("Apple Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.disabled(working)
                }
            }
            .sheet(isPresented: $scanning) {
                PairingScanner { code = $0 }
            }
            .interactiveDismissDisabled(working)
        }
    }

    private func sync(_ pairing: HealthPairing) {
        problem = nil
        working = true
        Task {
            defer { working = false }
            do {
                let review = try await HealthSync.shared.sync(with: pairing)
                onReview(review)
                dismiss()
            } catch HealthSyncError.noReadings {
                problem = "No readable records yet. Check your data and Saturday’s read access in Health."
            } catch HealthSyncError.differentHistory {
                problem = "This code doesn’t match your last sync. Get a new code from the same Mac history."
            } catch HealthSyncError.busy {
                problem = "Another window is syncing. Wait for it to finish."
            } catch HealthKitReader.ReaderError.tooManyChanges, HealthSyncError.tooLarge {
                problem = "This update is too large. Your existing review is safe. Use a manual export on your Mac."
            } catch {
                problem = "Couldn’t finish syncing. Check Health access and local network access, keep both devices unlocked and try a fresh code. Your previous review is still available."
            }
        }
    }
}
#endif
