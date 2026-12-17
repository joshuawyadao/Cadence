#if os(macOS)
import AppKit
import SwiftUI

@MainActor
final class WorkoutBridge: ObservableObject {
    static let shared = WorkoutBridge()
    @Published private(set) var workspace: URL?
    @Published private(set) var working = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var result: WorkoutResult?
    @Published private(set) var problem: String?
    @Published private(set) var refreshed = 0

    private let defaults: UserDefaults
    private let refresh: @Sendable (URL) async throws -> WorkoutResult
    private let sleep: @MainActor (Duration) async throws -> Void
    private var timer: Task<Void, Never>?
    private var generation = 0
    private static let preference = "workoutBridgeWorkspace"

    init(defaults: UserDefaults = .standard,
         sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         refresh: @escaping @Sendable (URL) async throws -> WorkoutResult = { try await HistoryEngine.refreshWorkouts(at: $0) }) {
        self.defaults = defaults
        self.refresh = refresh
        self.sleep = sleep
        if let path = defaults.string(forKey: Self.preference) {
            workspace = URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    func launch() {
        startChecks(checkImmediately: true)
    }

    private func startChecks(checkImmediately: Bool) {
        guard workspace != nil, timer == nil else { return }
        timer = Task { [weak self, sleep] in
            if checkImmediately { await self?.check() }
            while self != nil && !Task.isCancelled {
                do { try await sleep(.seconds(120)) } catch { break }
                await self?.check()
            }
        }
    }

    func connect(_ folder: URL) async {
        guard !working else { return }
        let candidate = folder.standardizedFileURL
        guard candidate.isFileURL else {
            problem = "Choose a local Workout Bridge folder."
            return
        }
        working = true
        let initial: WorkoutResult?
        do {
            initial = try await refresh(candidate)
        } catch {
            if case HistoryEngine.Failure.empty = error {
                initial = nil
            } else {
                working = false
                if case HistoryEngine.Failure.missingRuntime = error {
                    problem = "Install Python 3.11 or newer on this Mac, then choose the Bridge folder again."
                } else {
                    problem = "Couldn’t connect to that Workout Bridge folder. Check its archives and choose the local-data folder."
                }
                return
            }
        }
        working = false
        timer?.cancel()
        timer = nil
        workspace = candidate
        defaults.set(candidate.path, forKey: Self.preference)
        result = initial
        lastCheck = initial == nil ? nil : Date()
        problem = initial == nil ? "No validated workout archives yet. Add an export in Workout Bridge and refresh." : nil
        if initial != nil { refreshed += 1 }
        generation += 1
        startChecks(checkImmediately: false)
    }

    func check() async {
        guard let workspace, !working else { return }
        let token = generation
        working = true
        defer { working = false }
        do {
            let next = try await refresh(workspace)
            guard token == generation else { return }
            let shouldReload = next.changed || lastCheck == nil || problem != nil
            result = next
            lastCheck = Date()
            problem = nil
            if shouldReload { refreshed += 1 }
        } catch {
            guard token == generation else { return }
            if case HistoryEngine.Failure.empty = error {
                problem = "No validated workout archives yet. Add an export in Workout Bridge and refresh."
            } else if case HistoryEngine.Failure.workspace = error {
                problem = "The chosen Workout Bridge folder is unavailable. Restore it or disconnect and choose it again."
            } else if case HistoryEngine.Failure.invalidArchive = error {
                problem = "A workout archive needs attention in Workout Bridge. Your last Cadence review is unchanged."
            } else if case HistoryEngine.Failure.missingRuntime = error {
                problem = "Install Python 3.11 or newer on this Mac, then refresh workouts."
            } else {
                problem = "Couldn’t refresh workouts. Check the Bridge workspace and try again."
            }
        }
    }

    func disconnect() {
        generation += 1
        timer?.cancel()
        timer = nil
        defaults.removeObject(forKey: Self.preference)
        workspace = nil
        result = nil
        lastCheck = nil
        problem = nil
    }
}

struct WorkoutBridgeView: View {
    @ObservedObject var bridge: WorkoutBridge
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDisconnect = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Workout Bridge", systemImage: "dumbbell").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if let workspace = bridge.workspace {
                Label("\(workspace.deletingLastPathComponent().lastPathComponent) / \(workspace.lastPathComponent)", systemImage: "folder")
                    .foregroundStyle(.secondary).lineLimit(1).help(workspace.path)
                if bridge.working { ProgressView("Checking workout history…") }
                if let result = bridge.result {
                    if bridge.problem == nil {
                        Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Text("Last successful refresh").font(.headline)
                    }
                    VStack(spacing: 10) {
                        detail("Latest workout", Day.iso.date(from: result.latest).map(Day.long.string(from:)) ?? result.latest)
                        detail("Training days", result.days.formatted())
                        detail("Sets in Cadence", result.sets.formatted())
                        detail("Verified archives", result.exports.formatted())
                    }
                    .padding(14)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                    if result.conflicts > 0 {
                        Label {
                            Text("\(result.conflicts) \(result.conflicts == 1 ? "day has" : "days have") conflicting sets. Cadence kept one version per day. Check Source status in Workout Bridge.")
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                    }
                }
                if let checked = bridge.lastCheck {
                    Text("Last checked \(checked.formatted())").foregroundStyle(.secondary)
                }
                HStack {
                    Button("Refresh now") { Task { await bridge.check() } }.disabled(bridge.working)
                    Button("Disconnect", role: .destructive) { confirmDisconnect = true }
                        .disabled(bridge.working)
                }
                Text("Cadence checks about every two minutes while running. Archive new exports in Workout Bridge first.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Choose the local-data folder from MacroFactor Workout Bridge. Cadence will add verified workouts to your weekly review.")
                if bridge.working {
                    ProgressView("Checking workout history…")
                } else {
                    Button("Choose Bridge folder…") { chooseFolder() }.buttonStyle(.borderedProminent)
                }
                Text("Your coach workbook stays in Workout Bridge. Cadence leaves its files unchanged.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let problem = bridge.problem { Label(problem, systemImage: "exclamationmark.triangle") }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 470)
        .confirmationDialog("Disconnect Workout Bridge?", isPresented: $confirmDisconnect) {
            Button("Disconnect", role: .destructive) { bridge.disconnect() }
        } message: {
            Text("Cadence keeps the workout history already imported. You can reconnect later.")
        }
    }

    private func detail(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose the local-data folder used by Workout Bridge."
        if panel.runModal() == .OK, let folder = panel.url {
            Task { await bridge.connect(folder) }
        }
    }
}
#endif
