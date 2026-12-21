#if os(macOS)
import AppKit
import ApplicationServices
import CoreGraphics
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
    @Published private(set) var waitingForUnlock = false
    @Published private(set) var exporting = false
    @Published private(set) var navigating = false
    @Published private(set) var navigationIssue: String?
    @Published private(set) var exportScreenReady = false
    @Published private(set) var exportLatest: String?
    @Published private(set) var setup = ExportSetup(installed: false, accessibility: false, companionScheduled: false)

    private static let exportPreference = "workoutBridgeExports"
    private let now: () -> Date
    private let readSetup: @MainActor () -> ExportSetup
    private let sessionAvailable: @MainActor () -> Bool
    private let exporter: @MainActor (URL) async throws -> WorkoutResult
    private let openExportScreen: @MainActor () async throws -> Void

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
         openExportScreen: @escaping @MainActor () async throws -> Void = { try await WorkoutExport.openExportScreen() },
         refresh: @escaping @Sendable (URL) async throws -> WorkoutResult = { try await HistoryEngine.refreshWorkouts(at: $0) }) {
        self.defaults = defaults
        self.discover = discover
        self.refresh = refresh
        self.sleep = sleep
        self.now = now
        self.readSetup = setup
        self.sessionAvailable = sessionAvailable
        self.exporter = exporter
        self.openExportScreen = openExportScreen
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
        if schedule.weekly { checkSetup() }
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
        guard workspace == nil, !working, !navigating else { return }
        generation += 1
        let token = generation
        discovery = nil
        problem = nil
        let suggestion = await discover()
        guard !Task.isCancelled, token == generation, workspace == nil, !working else { return }
        discovery = suggestion
    }

    func finishSetup() {
        guard !working, !navigating else { return }
        clearNavigation()
        guard workspace == nil else { return }
        generation += 1
        discovery = nil
        problem = nil
    }

    func choose(_ folder: URL) {
        guard workspace == nil, !working, !navigating else { return }
        generation += 1
        discovery = WorkoutDiscovery.selected(folder)
        problem = discovery == .unavailable
            ? "Choose a managed Workout Bridge folder or the folder containing its local-data directory." : nil
    }

    func connectSuggested(test: Bool) async {
        guard workspace == nil, !working, !navigating, let folder = discovery?.folder else { return }
        if test {
            checkSetup()
            guard setup.ready else { return }
        }
        await connect(folder)
        guard test, !Task.isCancelled, workspace?.path == folder.path else { return }
        await exportWorkouts()
    }

    var canTest: Bool {
        guard !working, !navigating, setup.ready else { return false }
        if workspace == nil { return discovery?.folder != nil }
        return problem == nil || emptyWorkspace
    }

    func connect(_ folder: URL) async {
        guard !working, !navigating else { return }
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
            waitingForUnlock = false
            exportLatest = nil
            defaults.removeObject(forKey: Self.exportPreference)
        }
        discovery = nil
        emptyWorkspace = initial == nil
        workspace = candidate
        defaults.set(candidate.path, forKey: Self.preference)
        result = initial
        lastCheck = initial == nil ? nil : now()
        problem = initial == nil ? "No workouts yet. Test a MacroFactor export here or archive a log in Workout Bridge." : nil
        if initial != nil { refreshed += 1 }
        generation += 1
        startChecks(checkImmediately: false)
    }

    func check() async {
        guard let workspace, !working, !navigating else { return }
        let token = generation
        working = true
        defer { working = false }
        do {
            let next = try await refresh(workspace)
            guard token == generation else { return }
            let shouldReload = next.changed || lastCheck == nil || problem != nil
            result = next
            emptyWorkspace = false
            lastCheck = now()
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
        if !setup.ready || setup.companionScheduled { waitingForUnlock = false }
    }

    private func clearNavigation() {
        navigationIssue = nil
        exportScreenReady = false
    }

    func showExportScreen() async {
        guard !working, !navigating else { return }
        checkSetup()
        guard setup.ready else { return }
        navigating = true
        clearNavigation()
        defer { navigating = false }
        do {
            try await openExportScreen()
            exportScreenReady = true
        } catch {
            navigationIssue = error.localizedDescription
        }
    }

    private func saveSchedule() {
        defaults.set(try? JSONEncoder().encode(schedule), forKey: Self.exportPreference)
    }

    func setWeekly(_ enabled: Bool) {
        guard let workspace, schedule.workspace == workspace.path, !exporting, !navigating,
              enabled != schedule.weekly else { return }
        checkSetup()
        if enabled {
            guard problem == nil, schedule.lastSuccess != nil, schedule.issue == nil, setup.ready, !setup.companionScheduled else { return }
        }
        schedule.weekly = enabled
        schedule.weeklySince = enabled ? now() : nil
        waitingForUnlock = false
        saveSchedule()
    }

    func automaticCheck() async {
        guard workspace != nil, !working, !navigating, !Task.isCancelled else { return }
        if schedule.weekly && schedule.weeklySince == nil {
            schedule.startCatchUpIfNeeded(at: now())
            saveSchedule()
        }
        await check()
        guard !Task.isCancelled, !working, !navigating, schedule.weekly else { return }
        await exportWorkouts(scheduled: true)
    }

    func exportWorkouts(scheduled: Bool = false) async {
        guard let workspace, schedule.workspace == workspace.path, !working else { return }
        checkSetup()
        let start = now()
        if scheduled {
            guard problem == nil, canTest, !setup.companionScheduled, schedule.due(at: start) else {
                waitingForUnlock = false
                return
            }
            // A locked or sleeping desktop has not consumed the weekly attempt.
            guard sessionAvailable() else {
                waitingForUnlock = true
                return
            }
        } else {
            guard canTest else { return }
        }
        waitingForUnlock = false
        clearNavigation()
        working = true
        exporting = true
        // Record the attempt before activating another app. Failed exports require a
        // manual retry so a changed control cannot repeatedly steal focus.
        schedule.lastAttempt = start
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
            schedule.issue = "Use the workout log in pounds with valid dates and at least one completed rep. Check each set for reps, duration or distance."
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
        guard !working, !navigating else { return }
        clearNavigation()
        schedule = ExportSchedule(workspace: "")
        waitingForUnlock = false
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
    @State private var confirmSchedule = false

    private var folder: URL? { bridge.workspace ?? bridge.discovery?.folder }
    private var connected: Bool { bridge.workspace != nil }
    private var tested: Bool { bridge.schedule.lastSuccess != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("MacroFactor Workouts", systemImage: "dumbbell").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                    .disabled(bridge.working || bridge.navigating)
            }
            ViewThatFits(in: .vertical) {
                content.fixedSize(horizontal: false, vertical: true)
                ScrollView { content }
            }
            .frame(maxHeight: 540)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 470)
        .task {
            bridge.checkSetup()
            if bridge.discovery == nil { await bridge.findWorkspace() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            bridge.checkSetup()
        }
        .confirmationDialog("Disconnect Workout Bridge?", isPresented: $confirmDisconnect) {
            Button("Disconnect", role: .destructive) { bridge.disconnect() }
        } message: {
            Text("This stops Saturday exports. Cadence keeps your imported workout history.")
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !connected {
                Text("Add workouts to your weekly review. A successful test lets you turn on Saturday exports.")
            }
            VStack(alignment: .leading, spacing: 10) {
                workspaceRow
                Divider()
                HStack {
                    status(bridge.setup.installed, "MacroFactor Workouts")
                    Spacer()
                    if bridge.setup.installed {
                        Button("Open Workouts") {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MacroFactorExport.bundleID) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    } else {
                        Button("Get the app") {
                            NSWorkspace.shared.open(URL(string: "https://apps.apple.com/us/app/macrofactor-workouts-tracker/id6737156524")!)
                        }
                    }
                }
                HStack {
                    status(bridge.setup.accessibility, "Accessibility access")
                    Spacer()
                    if !bridge.setup.accessibility {
                        Button("Open settings…") { openSettings() }
                    }
                }
                if bridge.setup.ready {
                    HStack {
                        status(bridge.setup.screenAccess, "Find More on Dashboard")
                        Spacer()
                        if !bridge.setup.screenAccess {
                            Button("Allow screen access…") { requestScreenAccess() }
                        }
                    }
                }
            }
            .controlSize(.small)
            .disabled(bridge.working || bridge.navigating)
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))

            if let problem = bridge.problem, !bridge.emptyWorkspace {
                warning(problem)
            }
            if connected, let result = bridge.result {
                history(result)
            }

            if !bridge.working {
                if folder != nil && !bridge.setup.accessibility {
                    Text("Allow Cadence in System Settings to export workouts. You can import history without Accessibility access.")
                        .foregroundStyle(.secondary)
                }
                if bridge.setup.ready && (!tested || bridge.schedule.issue != nil) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Cadence opens Granular Export from the Workouts dashboard.")
                            .fontWeight(.medium)
                        Text("The test uses your selected date range. For full history, check that Workout Log is set to All Time and use pounds.")
                    }
                }
            }
            if bridge.setup.ready && !bridge.setup.screenAccess {
                Text("Optional screen access lets Cadence find More when Accessibility can’t. Cadence reads the Workouts sidebar on this Mac and saves no images.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if bridge.setup.installed {
                HStack {
                    Button("Open export screen") { Task { await bridge.showExportScreen() } }
                        .disabled(bridge.working || bridge.navigating || !bridge.setup.ready)
                    if bridge.navigating { ProgressView().controlSize(.small) }
                }
                if bridge.exportScreenReady {
                    Text("Workout Log is ready. No file was exported.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let issue = bridge.navigationIssue { warning(issue) }
            }
            if folder != nil {
                syncActions.disabled(bridge.navigating)
            }
            if connected {
                if let issue = bridge.schedule.issue, bridge.navigationIssue == nil, !bridge.exportScreenReady,
                   !bridge.waitingForUnlock {
                    // A previous release stored the manual-export advice as the last error.
                    if issue.hasPrefix("MacroFactor stopped at More.") || issue.hasPrefix("Open More in the Workouts sidebar") {
                        warning("The last export stopped at More. Retry from Dashboard with screen access or click More in Workouts.")
                    } else {
                        warning(issue)
                    }
                }
                if tested {
                    schedule
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        if let checked = bridge.lastCheck {
                            Text("Checked \(checked.formatted(date: .abbreviated, time: .shortened))")
                        }
                        Text("Checks every two minutes")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Refresh now") { Task { await bridge.check() } }
                    Button("Disconnect", role: .destructive) { confirmDisconnect = true }
                }
                .controlSize(.small)
                .disabled(bridge.working)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var workspaceRow: some View {
        if let folder {
            HStack {
                let available = bridge.problem == nil || bridge.emptyWorkspace
                if connected {
                    status(available, available ? "Workout Bridge connected" : "Check Workout Bridge")
                } else {
                    status(available, "Workout Bridge detected")
                }
                Spacer()
                if !connected { Button("Choose another folder…") { chooseFolder() } }
            }
            Text((folder.path as NSString).abbreviatingWithTildeInPath)
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle).help(folder.path)
            if connected && bridge.emptyWorkspace {
                Text("Ready for your first workout export.").font(.callout)
            }
        } else if let discovery = bridge.discovery {
            HStack {
                status(false, "Workout Bridge folder")
                Spacer()
                Button("Choose folder…") { chooseFolder() }
            }
            if bridge.problem == nil {
                switch discovery {
                case .ambiguous: Text("Several workspaces were found. Choose the one you use in Workout Bridge.")
                case .unavailable: Text("Bridge’s saved folder is unavailable. Restore it or choose its new location.")
                default: Text("Choose your Workout Bridge folder or its local-data folder.")
                }
            }
            Button("Look again") { Task { await bridge.findWorkspace() } }
        } else {
            ProgressView("Looking for Workout Bridge…")
        }
    }

    private var syncActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            if bridge.working {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(bridge.exporting ? "Exporting workouts…" : "Checking workout history…")
                }
            } else {
                HStack {
                    if connected {
                        Button(tested ? "Export now" : "Test export") {
                            Task { await bridge.exportWorkouts() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!bridge.canTest)
                    } else {
                        Button("Connect & Test Sync") { Task { await bridge.connectSuggested(test: true) } }
                            .buttonStyle(.borderedProminent)
                            .disabled(!bridge.canTest)
                        Button("Connect history only") { Task { await bridge.connectSuggested(test: false) } }
                    }
                    if !bridge.setup.ready {
                        Spacer()
                        Button("Check setup") { bridge.checkSetup() }.controlSize(.small)
                    }
                }
                if !tested {
                    Text(connected
                         ? "The test saves a verified workout log to Bridge and updates your review."
                         : "Both options verify and import archived workouts. The test also saves a new workout log to Bridge.")
                        .font(.callout).foregroundStyle(.secondary)
                } else if let success = bridge.schedule.lastSuccess {
                    Text("Last successful export \(success.formatted())").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func history(_ result: WorkoutResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            let latest = bridge.exportLatest ?? result.latest
            HStack {
                Text(bridge.exportLatest == nil ? "Latest workout" : "Latest completed workout")
                Spacer()
                Text(Day.iso.date(from: latest).map(Day.long.string(from:)) ?? latest).fontWeight(.medium)
            }
            Text("\(result.days) \(result.days == 1 ? "training day" : "training days") · \(result.sets) \(result.sets == 1 ? "set" : "sets") · \(result.exports) \(result.exports == 1 ? "verified archive" : "verified archives")")
                .font(.callout).foregroundStyle(.secondary)
            if result.conflicts > 0 {
                warning("\(result.conflicts) \(result.conflicts == 1 ? "day has" : "days have") conflicting sets. Cadence kept one version per day. Check Source status in Workout Bridge.")
            }
        }
    }

    private var schedule: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider().padding(.bottom, 4)
            Toggle("Automatically export Saturdays at 8 AM", isOn: Binding(
                get: { bridge.schedule.weekly },
                set: { if $0 { confirmSchedule = true } else { bridge.setWeekly(false) } }
            ))
            .disabled(bridge.working || bridge.navigating || (!bridge.schedule.weekly && (bridge.problem != nil ||
                      bridge.schedule.issue != nil || !bridge.setup.ready || bridge.setup.companionScheduled)))
            .confirmationDialog("Have you checked the exported workouts?", isPresented: $confirmSchedule) {
                Button("Enable Saturday exports") { bridge.setWeekly(true) }
            } message: {
                Text("Check the workout date and range. Cadence brings Workouts to the front at 8 AM on Saturdays or after you unlock your Mac, even days later.")
            }
            if bridge.setup.companionScheduled {
                warning("Turn off weekly sync in Workout Sync before using Saturday exports in Cadence.")
            } else if bridge.schedule.weekly && (!bridge.setup.ready || bridge.problem != nil) {
                warning("Saturday exports are paused. Check the setup above.")
            } else if bridge.waitingForUnlock {
                Label("Waiting for Mac to unlock", systemImage: "clock")
                    .font(.callout.weight(.medium))
                Text("Cadence will open Workouts on its next check after you unlock your Mac.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("If your Mac is locked or asleep, Cadence catches up once after you unlock it. If Cadence was closed, it checks when you reopen it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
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

    private func warning(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.callout).foregroundStyle(.primary)
            .symbolRenderingMode(.multicolor)
    }

    private func openSettings() {
        // Only ask for Accessibility access in direct response to this action.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func requestScreenAccess() {
        // macOS shows its permission prompt only for this explicit setup action.
        if !CGRequestScreenCaptureAccess() {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
        bridge.checkSetup()
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose your Workout Bridge folder or its local-data folder."
        if let folder { panel.directoryURL = folder.deletingLastPathComponent() }
        if panel.runModal() == .OK, let selected = panel.url {
            bridge.choose(selected)
        }
    }
}
#endif
