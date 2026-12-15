import SwiftUI

struct DashboardView: View {
    let snapshot: DashboardSnapshot
    @State private var selection = "12"
    @State private var expanded = false

    var body: some View {
        GeometryReader { geo in
            let width = min(1100, geo.size.width)
            if let period = snapshot.periods.first(where: { $0.id == selection }) {
                ScrollView {
                    DashboardContent(period: period, periods: snapshot.periods, width: width,
                                     selection: $selection, expanded: $expanded)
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

struct DashboardContent: View {
    let period: ReviewPeriod
    let periods: [ReviewPeriod]
    let width: CGFloat
    @Binding var selection: String
    @Binding var expanded: Bool
    @Environment(\.dynamicTypeSize) private var size
    @State private var evidence: String?

    private let primary = ["weight", "steps", "calories", "protein"]
    private var tight: Bool { width < 720 }
    private var columns: Int {
        if size.isAccessibilitySize || width < 345 { return 1 }
        return width >= 870 ? 4 : 2
    }

    var body: some View {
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
            Text("Health & nutrition").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            grid(primary)
            DisclosureGroup(isExpanded: $expanded) {
                grid(period.metrics.keys.filter { !primary.contains($0) }.sorted())
                    .padding(.top, 8)
            } label: {
                Label("Activity, nutrition & recovery", systemImage: "waveform.path.ecg")
                    .font(.headline).frame(minHeight: 36)
            }
            .disabled(period.metrics.keys.allSatisfy { primary.contains($0) })
            StrengthSection(period: period, compact: tight || size.isAccessibilitySize)
                .id(period.id)
            Label("Private summary  ·  Through " + Day.long.string(from: period.end),
                  systemImage: "lock").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, tight ? 14 : 26)
        .padding(.vertical, 18)
        .sheet(isPresented: Binding(get: { evidence != nil }, set: { if !$0 { evidence = nil } })) {
            if let key = evidence, let trend = period.metrics[key] {
                Evidence(trend: trend, period: period)
            }
        }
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

    private func grid(_ keys: [String]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(keys, id: \.self) { key in
                Button { evidence = key } label: {
                    TrendCard(key: key, trend: period.metrics[key], period: period, compact: tight)
                }
                .buttonStyle(.plain)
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
