import SwiftUI

struct DashboardView: View {
    let snapshot: DashboardSnapshot
    @State private var selection = "12"
    @State private var expanded = false
    @AppStorage("overviewSettings") private var settingsRaw = ""
    @AppStorage("weekMarkers") private var markersRaw = ""

    var body: some View {
        GeometryReader { geo in
            let width = min(1100, geo.size.width)
            if let period = snapshot.periods.first(where: { $0.id == selection }) {
                ScrollView {
                    DashboardContent(period: period, periods: snapshot.periods, width: width,
                                     selection: $selection, expanded: $expanded,
                                     settingsRaw: $settingsRaw, markersRaw: $markersRaw)
                        .frame(width: width)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .background(Color.surface.ignoresSafeArea())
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
    let width: CGFloat
    @Binding var selection: String
    @Binding var expanded: Bool
    @Binding var settingsRaw: String
    @Binding var markersRaw: String
    @Environment(\.dynamicTypeSize) private var size
    private enum Sheet: Hashable, Identifiable {
        case settings, markers, evidence(String, WeeklyTakeaway? = nil)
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
        VStack(alignment: .leading, spacing: tight ? 12 : 16) {
            Sunrise(period: period, compact: tight)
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
            if let takeaway = WeeklyTakeaway.make(period: period, pins: settings.pins) {
                observation(takeaway)
            }
            grid(settings.pins, goal: settings.stepGoal, marked: marked)
            if !secondary.isEmpty {
                ExpansionRow(title: "Activity, nutrition & recovery", icon: "waveform.path.ecg",
                             expanded: $expanded, preview: period.expenditurePreview(pins: settings.pins))
                if expanded { grid(secondary, goal: settings.stepGoal, marked: marked) }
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
            case .settings:
                CardSettingsSheet(settings: settings, metrics: available) { settingsRaw = $0.raw }
            case .markers:
                WeekMarkersSheet(period: period, draft: markers) { markersRaw = $0.raw }
            case .evidence(let key, let takeaway):
                if let trend = period.metrics[key] {
                    Evidence(trend: trend, period: period, marked: marked, takeaway: takeaway)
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
            Button { sheet = .settings } label: { Label("Customize", systemImage: "slider.horizontal.3") }
        }
        .buttonStyle(.bordered)
        .font(.subheadline)
    }

    private func observation(_ takeaway: WeeklyTakeaway) -> some View {
        Button { sheet = .evidence(takeaway.key, takeaway) } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar").font(.title2).foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text(takeaway.headline).font(.headline)
                    Text(takeaway.detail).font(.caption).foregroundStyle(.secondary)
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
        .accessibilityHint("Show weekly evidence and source")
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

    private func grid(_ keys: [String], goal: Int?, marked: [Int: [WeekTag]]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(keys, id: \.self) { key in
                Button { sheet = .evidence(key) } label: {
                    TrendCard(key: key, trend: period.metrics[key], period: period, compact: tight,
                              stepGoal: key == "steps" ? goal : nil, marked: marked)
                }
                .buttonStyle(.plain)
                .multilineTextAlignment(.leading)
                .disabled(period.metrics[key] == nil)
                .accessibilityHint("Show weekly averages, dates and source")
            }
        }
    }
}

struct Sunrise: View {
    let period: ReviewPeriod
    let compact: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("SATURDAY", systemImage: "sunrise.fill")
                .font(.caption.bold()).tracking(2)
            Text("Progress over time")
                .font(.system(size: compact ? 26 : 38, weight: .bold, design: .rounded))
                .accessibilityAddTraits(.isHeader)
            Text(period.interval).font(.subheadline.weight(.medium))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.2), radius: 4)
        .padding(compact ? 17 : 28)
        .frame(maxWidth: .infinity, minHeight: compact ? 136 : 170, alignment: .bottomLeading)
        .background {
            MountainSky(night: scheme == .dark)
                .overlay(LinearGradient(colors: [.black.opacity(0.54), .clear],
                                        startPoint: .leading, endPoint: UnitPoint(x: 0.74, y: 0.5)))
        }
        .clipShape(RoundedRectangle(cornerRadius: 21))
    }
}

struct MountainSky: View {
    let night: Bool
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let center = CGPoint(x: w * 0.76, y: h * 0.58)
            let radius = h * 0.245
            let sky: [Color] = night ? [Color(red: 0.10, green: 0.16, blue: 0.32), .indigo, .orange] :
                [Color(red: 0.45, green: 0.66, blue: 0.79), Color(red: 1, green: 0.74, blue: 0.59), .yellow]
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [.yellow.opacity(0.63), .clear]), center: center, startRadius: 0, endRadius: h))
            context.fill(Path(ellipseIn: CGRect(x: center.x-radius, y: center.y-radius,
                                               width: radius*2, height: radius*2)),
                         with: .color(Color(red: 1, green: 0.95, blue: 0.77)))
            let layers: [[CGFloat]] = [
                [38,47,31,46,41,56,53,64,52,60,53,66,62,52,60,68,57,60,41,50,31],
                [50,35,48,52,61,54,63,58,40,52,62,69,60,66,71,77,72,65,54,61,52],
                [41,55,61,45,52,63,70,64,57,60,72,79,76,72,83,88,78,75,63,53,45],
                [64,72,61,66,71,74,81,72,76,86,91,87,91,96,99,94,87,82,78,68,56]
            ]
            let colors = [Color(red: 0.59, green: 0.46, blue: 0.49),
                          Color(red: 0.35, green: 0.40, blue: 0.51),
                          Color(red: 0.19, green: 0.30, blue: 0.41),
                          Color(red: 0.09, green: 0.20, blue: 0.29)]
            for (index, heights) in layers.enumerated() {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: h))
                for (i, height) in heights.enumerated() {
                    line.addLine(to: CGPoint(x: w * CGFloat(i) / CGFloat(heights.count-1), y: h * height / 100))
                }
                line.addLine(to: CGPoint(x: w, y: h))
                line.closeSubpath()
                context.fill(line, with: .color(colors[index]))
            }
        }.accessibilityHidden(true)
    }
}
