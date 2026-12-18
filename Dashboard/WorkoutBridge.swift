#if os(macOS)
import AppKit
import ApplicationServices
import SwiftUI

@MainActor
final class WorkoutBridge: ObservableObject {
    static let shared = WorkoutBridge()
    @Published private(set) var workspace: URL?
    @Published private(set) var discovery: WorkoutDiscovery?
    @Published private(set) var emptyWorkspace = false
    private let discover: @Sendable () async -> WorkoutDiscovery
    @Published private(set) var working = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var result: WorkoutResult?
    @Published private(set) var problem: String?
    @Published private(set) var refreshed = 0
    @Published private(set) var schedule = ExportSchedule(workspace: "")
    @Published private(set) var exporting = false
    @Published private(set) var exportLatest: String?
    @Published private(set) var setup = ExportSetup(installed: false, accessibility: false, companionScheduled: false)

    private static let exportPreference = "workoutBridgeExports"
    private let now: () -> Date
    private let readSetup: @MainActor () -> ExportSetup
    private let sessionAvailable: @MainActor () -> Bool
    private let exporter: @MainActor (URL) async throws -> WorkoutResult

    private let defaults: UserDefaults
    private let refresh: @Sendable (URL) async throws -> WorkoutResult
    private let sleep: @MainActor (Duration) async throws -> Void
    private var timer: Task<Void, Never>?
    private var generation = 0
    private static let preference = "workoutBridgeWorkspace"

    init(defaults: UserDefaults = .standard,
         discover: @escaping @Sendable () async -> WorkoutDiscovery = { WorkoutDiscovery.current() },
         sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         now: @escaping () -> Date = Date.init,
         setup: @escaping @MainActor () -> ExportSetup = { ExportSetup.current() },
         sessionAvailable: @escaping @MainActor () -> Bool = { ExportSetup.sessionAvailable() },
         exporter: @escaping @MainActor (URL) async throws -> WorkoutResult = { try await WorkoutExport.run(workspace: $0) },
         refresh: @escaping @Sendable (URL) async throws -> WorkoutResult = { try await HistoryEngine.refreshWorkouts(at: $0) }) {
        self.defaults = defaults
        self.discover = discover
        self.refresh = refresh
        self.sleep = sleep
        self.now = now
        self.readSetup = setup
        self.sessionAvailable = sessionAvailable
        self.exporter = exporter
        if let path = defaults.string(forKey: Self.preference) {
            workspace = URL(fileURLWithPath: path, isDirectory: true)
            if let data = defaults.data(forKey: Self.exportPreference),
               let saved = try? JSONDecoder().decode(ExportSchedule.self, from: data), saved.workspace == path {
                schedule = saved
            } else {
                schedule = ExportSchedule(workspace: path)
            }
        }
    }

    func launch() {
        startChecks(checkImmediately: true)
    }

    private func startChecks(checkImmediately: Bool) {
        guard workspace != nil, timer == nil else { return }
        timer = Task { [weak self, sleep] in
            if checkImmediately { await self?.automaticCheck() }
            while self != nil && !Task.isCancelled {
                do { try await sleep(.seconds(120)) } catch { break }
                await self?.automaticCheck()
            }
        }
    }

    // Suggestions are scoped to setup. Only a confirmed, verified connection may
    // start the refresh timer or change the stored workspace and its schedule.
    func findWorkspace() async {
        guard workspace == nil, !working else { return }
        generation += 1
        let token = generation
        discovery = nil
        problem = nil
        let suggestion = await discover()
        guard token == generation, workspace == nil, !working else { return }
        discovery = suggestion
    }

    func choose(_ folder: URL) {
        guard workspace == nil, !working else { return }
        generation += 1
        discovery = WorkoutDiscovery.selected(folder)
        problem = discovery == .unavailable
            ? "Choose a managed Workout Bridge folder or the folder containing its local-data directory." : nil
    }

    func connectSuggested(test: Bool) async {
        guard workspace == nil, !working, let folder = discovery?.folder else { return }
        if test {
            checkSetup()
            guard setup.ready else { return }
        }
        await connect(folder)
        guard test, !Task.isCancelled, workspace?.path == folder.path else { return }
        await exportWorkouts()
    }

    var canTest: Bool {
        guard !working, setup.ready else { return false }
        if workspace == nil { return discovery?.folder != nil }
        return problem == nil || emptyWorkspace
    }

    func connect(_ folder: URL) async {
        guard !working else { return }
        let candidate = folder.standardizedFileURL
        guard candidate.isFileURL else {
            problem = "Choose a local Workout Bridge folder."
            return
        }
        working = true
        let token = generation
        let initial: WorkoutResult?
        do {
            initial = try await refresh(candidate)
        } catch {
            guard token == generation else { working = false; return }
            if case HistoryEngine.Failure.empty = error {
                initial = nil
            } else {
                working = false
                if case HistoryEngine.Failure.missingRuntime = error {
                    problem = "Install Python 3.11 or newer on this Mac, then try connecting again."
                } else if case HistoryEngine.Failure.invalidArchive = error {
                    problem = "The Bridge folder was found, but a workout archive could not be verified. Check Source status in Workout Bridge."
                } else {
                    problem = "Couldn’t read the Bridge folder. Restore it or choose another managed workspace."
                }
                return
            }
        }
        working = false
        guard token == generation else { return }
        timer?.cancel()
        timer = nil
        if schedule.workspace != candidate.path {
            schedule = ExportSchedule(workspace: candidate.path)
            exportLatest = nil
            defaults.removeObject(forKey: Self.exportPreference)
        }
        discovery = nil
        emptyWorkspace = initial == nil
        workspace = candidate
        defaults.set(candidate.path, forKey: Self.preference)
        result = initial
        lastCheck = initial == nil ? nil : Date()
        problem = initial == nil ? "No workouts yet. Test a MacroFactor export here or archive a log in Workout Bridge." : nil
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
            emptyWorkspace = false
            lastCheck = Date()
            problem = nil
            if shouldReload { refreshed += 1 }
        } catch {
            guard token == generation else { return }
            emptyWorkspace = false
            if case HistoryEngine.Failure.empty = error {
                emptyWorkspace = true
                problem = "No workouts yet. Test a MacroFactor export here or archive a log in Workout Bridge."
            } else if case HistoryEngine.Failure.workspace = error {
                problem = "The chosen Workout Bridge folder is unavailable. Restore it or disconnect and choose it again."
            } else if case HistoryEngine.Failure.invalidArchive = error {
                problem = "Check Source status in Workout Bridge, then refresh. Your last review is unchanged."
            } else if case HistoryEngine.Failure.missingRuntime = error {
                problem = "Install Python 3.11 or newer on this Mac, then refresh workouts."
            } else {
                problem = "Couldn’t refresh workouts. Check the Bridge workspace and try again."
            }
        }
    }

    func checkSetup() {
        setup = readSetup()
    }

    private func saveSchedule() {
        defaults.set(try? JSONEncoder().encode(schedule), forKey: Self.exportPreference)
    }

    func setWeekly(_ enabled: Bool) {
        guard let workspace, schedule.workspace == workspace.path, !exporting else { return }
        checkSetup()
        if enabled {
            guard problem == nil, schedule.lastSuccess != nil, schedule.issue == nil, setup.ready, !setup.companionScheduled else { return }
        }
        schedule.weekly = enabled
        saveSchedule()
    }

    func automaticCheck() async {
        await check()
        guard !Task.isCancelled, !working, problem == nil, schedule.due(at: now()) else { return }
        await exportWorkouts(scheduled: true)
    }

    func exportWorkouts(scheduled: Bool = false) async {
        guard let workspace, schedule.workspace == workspace.path, !working else { return }
        checkSetup()
        guard canTest else { return }
        // A locked session or a missing prerequisite can recover inside the window.
        if scheduled {
            guard schedule.due(at: now()), !setup.companionScheduled, sessionAvailable() else { return }
        }
        working = true
        exporting = true
        // Record the attempt before activating another app. Failed exports require a
        // manual retry so a changed control cannot repeatedly steal focus.
        schedule.lastAttempt = now()
        schedule.issue = nil
        saveSchedule()
        defer {
            saveSchedule()
            exporting = false
            working = false
        }
        do {
            let next = try await exporter(workspace)
            guard let latest = next.exportLatest else { throw HistoryEngine.Failure.invalidLog }
            exportLatest = latest
            schedule.lastSuccess = now()
            result = next
            emptyWorkspace = false
            lastCheck = now()
            problem = nil
            refreshed += 1
        } catch let error as MacroFactorExport.ExportError {
            schedule.issue = error.localizedDescription
        } catch let error as ExportFailure {
            schedule.issue = error.localizedDescription
        } catch HistoryEngine.Failure.invalidLog {
            schedule.issue = "Export only the workout log in pounds. Check for complete sets and valid dates."
        } catch HistoryEngine.Failure.publishFailed {
            schedule.issue = "Couldn’t save the archive. Check that Cadence can write to the Bridge folder."
        } catch HistoryEngine.Failure.invalidArchive, HistoryEngine.Failure.workspace {
            schedule.issue = "Check the connected Bridge folder and its archives, then retry."
        } catch HistoryEngine.Failure.missingRuntime {
            schedule.issue = "Install Python 3.11 or newer on this Mac, then retry."
        } catch {
            schedule.issue = "Couldn’t finish the export. Check MacroFactor Workouts and refresh the Bridge folder."
        }
    }

    func disconnect() {
        guard !working else { return }
        schedule = ExportSchedule(workspace: "")
        exportLatest = nil
        defaults.removeObject(forKey: Self.exportPreference)
        generation += 1
        timer?.cancel()
        timer = nil
        defaults.removeObject(forKey: Self.preference)
        workspace = nil
        discovery = .missing
        emptyWorkspace = false
        result = nil
        lastCheck = nil
        problem = nil
    }
}

struct WorkoutBridgeView: View {
    @ObservedObject var bridge: WorkoutBridge
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDisconnect = false
    @State private var showExports = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Workout Bridge", systemImage: "dumbbell").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if showExports, bridge.workspace != nil {
                WorkoutExportView(bridge: bridge, back: { showExports = false })
            } else if let workspace = bridge.workspace {
                Label("\(workspace.deletingLastPathComponent().lastPathComponent) / \(workspace.lastPathComponent)", systemImage: "folder")
                    .foregroundStyle(.secondary).lineLimit(1).help(workspace.path)
                if bridge.working {
                    ProgressView(bridge.exporting ? "Exporting workouts…" : "Checking workout history…")
                }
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
                    Button("MacroFactor exports…") {
                        bridge.checkSetup()
                        showExports = true
                    }
                    Spacer()
                    Button("Disconnect", role: .destructive) { confirmDisconnect = true }
                        .disabled(bridge.working)
                }
                if bridge.schedule.issue != nil {
                    Label("The last export failed. Open MacroFactor exports to retry.", systemImage: "exclamationmark.triangle")
                } else if bridge.schedule.weekly {
                    if bridge.setup.companionScheduled || !bridge.setup.ready {
                        Label("Saturday exports paused. Check MacroFactor setup.", systemImage: "calendar.badge.exclamationmark")
                    } else {
                        Label("Saturday exports enabled", systemImage: "calendar")
                    }
                }
                Text("Cadence checks for new archives about every two minutes while running.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Choose the local-data folder from MacroFactor Workout Bridge. Cadence will add verified workouts to your weekly review.")
                if bridge.working {
                    ProgressView("Checking workout history…")
                } else {
                    Button("Choose Bridge folder…") { chooseFolder() }.buttonStyle(.borderedProminent)
                }
                Text("Connecting only reads verified archives. You can set up automatic exports after connecting.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !showExports, let problem = bridge.problem { Label(problem, systemImage: "exclamationmark.triangle") }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 470)
        .onAppear { if bridge.schedule.weekly { bridge.checkSetup() } }
        .confirmationDialog("Disconnect Workout Bridge?", isPresented: $confirmDisconnect) {
            Button("Disconnect", role: .destructive) { bridge.disconnect() }
        } message: {
            Text("This stops Saturday exports. Cadence keeps your imported workout history.")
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

struct WorkoutExportView: View {
    @ObservedObject var bridge: WorkoutBridge
    let back: () -> Void
    @State private var confirmSchedule = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button(action: back) { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Back to connection")
                Text("MacroFactor exports").font(.title3.bold())
            }
            Text("In Workouts, open More → Data Export → Granular Export. Scroll to Logs and set Workout Log to All Time. Use pounds, then leave this screen open for the test.")
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    status(bridge.setup.installed, "MacroFactor Workouts")
                    Spacer()
                    if !bridge.setup.installed {
                        Button("Get the app") {
                            NSWorkspace.shared.open(URL(string: "https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524")!)
                        }
                    }
                }
                HStack {
                    status(bridge.setup.accessibility, "Cadence Accessibility access")
                    Spacer()
                    if !bridge.setup.accessibility {
                        Button("Open settings…") {
                            // Request access only as a direct response to this setup action.
                            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
            }
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            if !bridge.setup.accessibility {
                Text("Accessibility lets Cadence operate the export controls. Enable Cadence in System Settings, then check again.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button(bridge.schedule.lastSuccess == nil ? "Test export" : "Export now") {
                    Task { await bridge.exportWorkouts() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(bridge.working || !bridge.setup.ready)
                if bridge.exporting {
                    ProgressView().controlSize(.small)
                    Text("Exporting…")
                } else {
                    Button("Check setup") { bridge.checkSetup() }
                }
            }
            if let failure = bridge.schedule.issue {
                Label(failure, systemImage: "exclamationmark.triangle")
            }
            if let success = bridge.schedule.lastSuccess {
                VStack(alignment: .leading, spacing: 4) {
                    if let latest = bridge.exportLatest {
                        Text("Latest completed workout   \(Day.iso.date(from: latest).map(Day.long.string(from:)) ?? latest)")
                            .fontWeight(.medium)
                    }
                    Text("Last successful export \(success.formatted())").foregroundStyle(.secondary)
                }
            } else {
                Text("The test uses Export Workout Log and saves a verified log in your Bridge archive.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            Toggle("Automatically export Saturdays at 8 AM", isOn: Binding(
                get: { bridge.schedule.weekly },
                set: { if $0 { confirmSchedule = true } else { bridge.setWeekly(false) } }
            ))
            .disabled(bridge.exporting || (!bridge.schedule.weekly && (bridge.schedule.lastSuccess == nil ||
                      bridge.schedule.issue != nil || !bridge.setup.ready || bridge.setup.companionScheduled)))
            .confirmationDialog("Have you checked the exported workouts?", isPresented: $confirmSchedule) {
                Button("Enable Saturday exports") { bridge.setWeekly(true) }
            } message: {
                Text("Confirm that the workout date and range match MacroFactor. Cadence will bring Workouts to the front each Saturday morning.")
            }
            if bridge.setup.companionScheduled {
                Label("Turn off weekly sync in Workout Sync before using Saturday exports in Cadence.", systemImage: "calendar.badge.exclamationmark")
            } else {
                Text("Keep Cadence running and the Mac awake and unlocked. Leave Workouts on Granular Export for Saturday. If it opens on Dashboard, tap More before retrying.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onAppear { bridge.checkSetup() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            bridge.checkSetup()
        }
    }

    private func status(_ ready: Bool, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: ready ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ready ? Color.green : Color.secondary)
        }
        .accessibilityValue(ready ? "Ready" : "Setup needed")
    }
}
#endif
