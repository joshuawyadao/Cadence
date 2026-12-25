import SwiftUI

struct DashboardView: View {
    let snapshot: DashboardSnapshot
    let activity: SyncActivity?
    let openSettings: (DataSource) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = min(1100, geo.size.width)
            ScrollView {
                DashboardOverview(snapshot: snapshot, width: width, activity: activity, openSettings: openSettings)
                    .frame(width: width)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(Color.surface.ignoresSafeArea())
    }
}

struct DashboardOverview: View {
    let snapshot: DashboardSnapshot
    let width: CGFloat
    let activity: SyncActivity?
    let openSettings: (DataSource) -> Void
    @AppStorage("dashboardRange") private var savedRange = "12"
    @AppStorage("dashboardActivityExpanded") private var expanded = false
    @AppStorage("overviewSettings") private var settingsRaw = ""
    @AppStorage("weekMarkers") private var markersRaw = ""

    static func selectedPeriod(_ id: String, in periods: [ReviewPeriod]) -> ReviewPeriod? {
        periods.first { $0.id == id } ?? periods.first { $0.id == "12" }
    }

    var body: some View {
        if let period = Self.selectedPeriod(savedRange, in: snapshot.periods) {
            DashboardContent(period: period, periods: snapshot.periods, bests: snapshot.weeklyBests ?? [],
                             width: width, selection: Binding(get: { period.id }, set: { savedRange = $0 }),
                             expanded: $expanded, settingsRaw: $settingsRaw, markersRaw: $markersRaw,
                             sources: snapshot.sources, activity: activity, openSettings: openSettings,
                             calendarReviews: snapshot.calendarReviews)
        }
    }
}

extension Color {
    #if os(macOS)
    static let surface = Color(nsColor: .windowBackgroundColor)
    static let panel = Color(nsColor: .controlBackgroundColor)
    #else
    static let surface = Color(uiColor: .systemGroupedBackground)
    static let panel = Color(uiColor: .secondarySystemGroupedBackground)
    #endif
}

extension View {
    func panel() -> some View {
        self.background(Color.panel, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.primary.opacity(0.075)))
    }
}

struct ChoiceBar<Value: Hashable>: View {
    let label: String
    let choices: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 3)) :
                                               AnyLayout(HStackLayout(spacing: 3))
        layout {
            ForEach(choices, id: \.self) { key in
                let selected = selection == key
                Button {
                    selection = key
                } label: {
                    Text(title(key))
                        .font(.subheadline.weight(selected ? .bold : .medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 3)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(selected ? Color.panel : .clear, in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct ExpansionRow: View {
    let title: String
    let icon: String
    @Binding var expanded: Bool
    var preview: String?

    private var label: some View {
        Text(title).font(.headline)
    }

    private var detail: String? { expanded ? nil : preview }

    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(.secondary)
                if let detail {
                    let summary = Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack { label.fixedSize(); Spacer(); summary.fixedSize() }
                        VStack(alignment: .leading, spacing: 4) { label; summary }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    label
                    Spacer(minLength: 0)
                }
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.subheadline.bold()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([title, detail].compactMap { $0 }.joined(separator: ". "))
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint(expanded ? "Hide details" : "Show details")
    }
}

struct DashboardContent: View {
    let period: ReviewPeriod
    let periods: [ReviewPeriod]
    let bests: [WeeklyBest]
    let width: CGFloat
    @Binding var selection: String
    @Binding var expanded: Bool
    @Binding var settingsRaw: String
    @Binding var markersRaw: String
    let sources: SourceHistory?
    let activity: SyncActivity?
    let openSettings: (DataSource) -> Void
    let calendarReviews: [CalendarReview]?
    @AppStorage("dashboardSourcesExpanded") private var showingSources = false
    @Environment(\.dynamicTypeSize) private var size
    private enum Sheet: Hashable, Identifiable {
        case settings(String?), markers, evidence(String), recap, calendar
        var id: Self { self }
    }
    @State private var sheet: Sheet?

    private var available: [String: Trend] {
        periods.reduce(into: [:]) { $0.merge($1.metrics) { first, _ in first } }
    }
    private var tight: Bool { width < 720 }
    private var columns: Int {
        if size.isAccessibilitySize || width < 345 { return 1 }
        return width >= 870 ? 4 : 2
    }

    var body: some View {
        let settings = CardSettings(raw: settingsRaw)
        let markers = WeekMarkers(raw: markersRaw)
        let marked = markers.inPeriod(period)
        let secondary = settings.secondary(Array(period.metrics.keys))
        let recap = periods.last.flatMap {
            WeeklyRecap(period: period, history: $0, bests: bests, pins: settings.pins)
        }
        VStack(alignment: .leading, spacing: tight ? 12 : 16) {
            CadenceHeader(period: period, compact: tight)
            TimelineView(.everyMinute) { context in
                SourceStatusView(overview: SourceOverview(history: sources, reviewEnd: period.end,
                                                          activity: activity, now: context.date),
                                 wide: width >= 960, expanded: $showingSources, openSettings: openSettings)
            }
            if let calendarReviews, !calendarReviews.isEmpty {
                Button { sheet = .calendar } label: {
                    HStack(spacing: 10) {
                        Label("Calendar reviews", systemImage: "calendar.badge.clock").font(.headline)
                        Spacer(minLength: 0)
                        if !tight && !size.isAccessibilitySize {
                            Text("Month · Quarter · Half-year · Year").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Browse months, quarters, half-years and years")
            }
            ViewThatFits(in: .horizontal) {
                HStack {
                    periodLabel.fixedSize()
                    Spacer()
                    picker.frame(width: 345)
                }
                VStack(alignment: .leading, spacing: 8) {
                    picker
                    periodLabel
                }
            }
            if period.partial == true {
                Text("Partial week · Exported before the end of Saturday.").font(.caption)
            }
            if period.weeks > 1 && !period.weeks.isMultiple(of: 2) {
                Text("Middle week shown on charts only.").font(.caption).foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack {
                    title.fixedSize()
                    Spacer()
                    controls.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) { title; controls }
            }
            if let recap { observation(recap) }
            grid(settings.pins, targets: settings.targets, marked: marked)
            if !secondary.isEmpty {
                ExpansionRow(title: "Activity, nutrition & recovery", icon: "waveform.path.ecg",
                             expanded: $expanded, preview: period.expenditurePreview(pins: settings.pins))
                if expanded { grid(secondary, targets: settings.targets, marked: marked) }
            }
            StrengthSection(period: period, compact: tight || size.isAccessibilitySize)
                .id(period.id)
            Label("Private summary  ·  Through " + Day.long.string(from: period.end),
                  systemImage: "lock").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, tight ? 14 : 26)
        .padding(.vertical, 18)
        .sheet(item: $sheet) { item in
            switch item {
            case .calendar:
                CalendarReviewsSheet(reviews: calendarReviews ?? [], settings: settings, markers: markers)
            case .settings(let key):
                CardSettingsSheet(settings: settings, metrics: available, editingTarget: key) { settingsRaw = $0.raw }
            case .markers:
                WeekMarkersSheet(period: period, draft: markers) { markersRaw = $0.raw }
            case .evidence(let key):
                if let trend = period.metrics[key] {
                    Evidence(trend: trend, period: period, marked: marked)
                }
            case .recap:
                if let recap {
                    WeeklyRecapSheet(recap: recap, period: period, markers: markers)
                }
            }
        }
    }

    private var title: some View {
        Text("Health & recovery").font(.title2.bold()).accessibilityAddTraits(.isHeader)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button { sheet = .markers } label: { Label("Week markers", systemImage: "flag") }
            Button { sheet = .settings(nil) } label: { Label("Customize", systemImage: "slider.horizontal.3") }
        }
        .buttonStyle(.bordered)
        .font(.subheadline)
    }

    private func observation(_ recap: WeeklyRecap) -> some View {
        Button { sheet = .recap } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar").font(.title2).foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly recap").font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
                    Text(recap.headline).font(.headline)
                    Text(recap.detail).font(.caption).foregroundStyle(.secondary)
                    if let preview = recap.preview {
                        Text(preview).font(.subheadline.weight(.medium)).padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Show the weekly recap, dates and sources")
    }

    private var picker: some View {
        ChoiceBar(label: "Time range", choices: periods.map(\.id), selection: $selection) { key in
            key == "all" ? "All (\(periods.last?.weeks ?? 0)w)" : "\(key) weeks"
        }
    }

    private var periodLabel: some View {
        Text(period.half == 0 ? "One-week snapshot" : "First \(period.half) weeks  →  Last \(period.half) weeks")
            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
    }

    private func grid(_ keys: [String], targets: [String: MetricTarget], marked: [Int: [WeekTag]]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(keys, id: \.self) { key in
                TrendCard(key: key, trend: period.metrics[key], period: period, compact: tight,
                          target: targets[key], marked: marked,
                          showEvidence: { sheet = .evidence(key) },
                          editTarget: { sheet = .settings(key) })
            }
        }
    }
}
