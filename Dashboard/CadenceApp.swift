import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Login launches can restore the app without opening a window.
        Task { await MacSync.shared.restore() }
        WorkoutBridge.shared.launch()
    }
}
#endif

@main
struct CadenceApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(HealthAppDelegate.self) private var delegate
    #else
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate
    #endif
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup("Cadence") {
            DashboardWindow()
                #if os(macOS)
                .frame(minWidth: 540, minHeight: 560)
                #else
                .task(id: phase) {
                    if phase == .active { await PhoneSync.shared.foreground() }
                }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1120, height: 940)
        #endif
    }
}

struct DashboardWindow: View {
    @State private var data: DashboardSnapshot?
    @State private var choose = false
    @State private var problem = false
    @State private var help = false
    @State private var health = false
    #if os(macOS)
    @State private var workouts = false
    #endif
    @State private var manualReview = false
    #if os(iOS)
    @ObservedObject private var phone = PhoneSync.shared
    #else
    @ObservedObject private var mac = MacSync.shared
    @ObservedObject private var bridge = WorkoutBridge.shared
    #endif

    private var local: URL {
        DashboardSnapshot.localReview()
    }

    private var activity: SyncActivity? {
        guard !manualReview else { return nil }
        #if os(iOS)
        return SyncActivity(paired: phone.paired, lastSync: phone.lastSync, healthProblem: phone.problem,
                            backgroundUnavailable: phone.backgroundUnavailable)
        #else
        var status = SyncActivity(paired: mac.paired, lastSync: mac.lastSync, healthProblem: mac.problem)
        if bridge.workspace != nil {
            status.lastCheck = bridge.lastCheck
            status.lastExport = bridge.schedule.lastSuccess
            // An empty archive is expected until the first successful export.
            status.bridgeProblem = bridge.emptyWorkspace && bridge.schedule.issue != nil ? nil : bridge.problem
            status.exportProblem = bridge.schedule.issue
            status.weekly = bridge.schedule.weekly
            status.paused = !bridge.setup.ready || bridge.setup.companionScheduled
            status.waitingForUnlock = bridge.waitingForUnlock
        }
        return status
        #endif
    }

    var body: some View {
        NavigationStack {
            Group {
                if let data {
                    DashboardView(snapshot: data, activity: activity) { source in
                        if source == .health { health = true }
                        #if os(macOS)
                        if source == .workouts { workouts = true }
                        #endif
                    }
                } else {
                    ContentUnavailableView {
                        VStack(spacing: 10) {
                            CadenceIcon()
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                            Text("Cadence").font(.system(.largeTitle, design: .rounded, weight: .bold))
                            Text(CadenceBrand.tagline).font(.headline)
                        }
                    } description: {
                        #if os(iOS)
                        Text("Sync Apple Health with your Mac or open a saved review from Files.")
                        #else
                        Text("Pair your iPhone to sync Apple Health automatically or open a saved review.")
                        #endif
                    } actions: {
                        #if os(iOS)
                        Button("Sync Apple Health") { health = true }.buttonStyle(.borderedProminent)
                        Button("Choose summary") { choose = true }
                        #else
                        Button("iPhone sync") { health = true }.buttonStyle(.borderedProminent)
                        Button("MacroFactor") { workouts = true }
                        Button("Choose summary") { choose = true }
                        #endif
                    }
                }
            }
            .navigationTitle("Cadence")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                Button { choose = true } label: { Label("Open summary", systemImage: "folder") }
                    .keyboardShortcut("o")
                #if os(iOS)
                Button { health = true } label: { Label("Apple Health", systemImage: "heart.text.square") }
                #else
                Button { health = true } label: { Label("iPhone sync", systemImage: "iphone") }
                    .help("iPhone sync")
                Button { workouts = true } label: { Label("MacroFactor", systemImage: "dumbbell") }
                    .help("MacroFactor")
                Button { load(local, manual: false) } label: {
                    Label("Load latest local review", systemImage: "arrow.clockwise")
                }.keyboardShortcut("r")
                #endif
                Button { help = true } label: { Label("About comparisons", systemImage: "info.circle") }
            }
        }
        .fileImporter(isPresented: $choose, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): load(url)
            case .failure: problem = true
            }
        }
        .onOpenURL { load($0) }
        .onAppear {
            #if os(macOS)
            if data == nil && FileManager.default.fileExists(atPath: local.path) {
                load(local, manual: false)
            }
            #endif
        }
        .alert("Couldn’t read the review", isPresented: $problem) {
            Button("OK") {}
        } message: {
            Text("Open a valid Cadence.json generated by the local history tool. Any previous review is still displayed.")
        }
        .sheet(isPresented: $help) { Guide() }
        #if os(iOS)
        .onReceive(phone.$latest) { review in
            if !manualReview { data = review }
        }
        .sheet(isPresented: $health) {
            HealthSyncView {
                manualReview = !phone.paired
                data = $0
            }
        }
        #else
        .onReceive(mac.$lastSync) { status in
            if status != nil && !manualReview { load(local, manual: false) }
        }
        .onReceive(bridge.$refreshed) { count in
            if count > 0 && !manualReview { load(local, manual: false) }
        }
        .sheet(isPresented: $health) { MacSyncView(sync: mac) }
        .sheet(isPresented: $workouts, onDismiss: { bridge.finishSetup() }) { WorkoutBridgeView(bridge: bridge) }
        #endif
    }

    private func load(_ url: URL, manual: Bool = true) {
        guard url.isFileURL else { problem = true; return }
        do {
            data = try DashboardSnapshot.load(url)
            manualReview = manual
        } catch { problem = true }
    }
}

struct Guide: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Reading Cadence").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Weeks run Sunday through Saturday. All starts with your first workout, or the first health record when no workouts are available. The middle week of an odd range stays on the chart and is omitted from both averages.")
                    Text("Health & recovery").font(.headline)
                    Text("Choose Customize to pin four measures or set targets. Select the status under any graph to edit that target directly. Choose At least, At most or Range. Choose No target to remove it, then Save.")
                    Text("Chart colors identify each measure. The status compares the average shown on the card with your target. A green check means on target. A red arrow means above or below your target. Gray means no target or limited data.")
                    Text("Each measure uses a single source. A comparison needs logged days in at least half of the weeks on both sides. Otherwise you’ll see the latest logged week. A missing day stays unknown. A logged day may still be incomplete.")
                    Text("Select the weekly takeaway for a snapshot of your pinned measures, sources and dates. Changes compare the last two weeks when the latest week is finished and each has at least five logged days. Select a card for the full range.")
                    Text("Week markers add flags to the charts. Open a card to see each flag’s label. To remove one, open Week markers, choose Edit for that week and uncheck it, then Save.")
                    Text("Strength").font(.headline)
                    Text("We match the exercise, equipment base weight and reps, favoring repeat dates. Short ranges also match reps in reserve (RIR). We compare the median of each day’s heaviest matching standard set. One session means one training date.")
                    Text("Muscle groups are estimates based on exercise names. Mixed means comparable lifts moved in opposing directions. No match means too little comparable data. Coach weeks still run Monday through Sunday.")
                    Text("Apple Health").font(.headline)
                    Text("Choose iPhone sync → Pair iPhone on your Mac. Scan that code once in Cadence on your iPhone to enable automatic sync. Leave Cadence running on your Mac and keep both devices on the same Wi-Fi. Open Cadence on your iPhone to catch up after time offline.")
                    Text("Privacy").font(.headline)
                    Text("This is a local snapshot. Keep the file private. Generate a new summary after importing more history. Pins, targets and week markers are saved separately on this device and apply across reviews.")
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(24)
        #if os(macOS)
        .frame(width: 490, height: 480)
        #endif
    }
}
