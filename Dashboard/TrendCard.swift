import SwiftUI

extension ReviewPeriod {
    func expenditurePreview(pins: [String]) -> String? {
        guard !pins.contains("expenditure"), let trend = metrics["expenditure"],
              trend.compare, let value = trend.recent.average else { return nil }
        let span = half == 1 ? "Last week" : "Last \(half) weeks"
        return "Estimated expenditure · \(trend.formatted(value))/day · \(span)"
    }
}

extension Trend {
    var precision: Int { Self.precision(for: unit) }
    var unitLabel: String { unit == "count" ? "steps" : unit }
    func formatted(_ value: Double) -> String {
        unit == "h" ? Self.duration(value) : value.display(precision) + " " + unitLabel
    }

    static func duration(_ hours: Double) -> String {
        guard let minutes = Int(exactly: (hours * 60).rounded()) else { return "—" }
        if minutes < 60 { return "\(minutes) min" }
        if minutes % 60 == 0 { return "\(minutes / 60) hr" }
        return "\(minutes / 60) hr \(minutes % 60) min"
    }
}

// A measure keeps its color when moved or when a target changes.
enum MetricStyle {
    static func forKey(_ key: String) -> (icon: String, color: Color) {
        switch key {
        case "weight": return ("scalemass", .teal)
        case "steps": return ("figure.walk", .indigo)
        case "sleep": return ("moon.fill", .blue)
        case "resting_hr": return ("heart.fill", .pink)
        case "expenditure": return ("bolt.fill", .orange)
        case "calories": return ("flame.fill", Color(red: 0.92, green: 0.38, blue: 0.22))
        case "protein": return ("fork.knife", .purple)
        case "body_fat": return ("percent", Color(red: 0.16, green: 0.58, blue: 0.61))
        case "waist": return ("ruler", Color(red: 0.35, green: 0.52, blue: 0.73))
        case "carbs": return ("leaf.fill", Color(red: 0.61, green: 0.59, blue: 0.18))
        case "fat": return ("drop.fill", Color(red: 0.78, green: 0.52, blue: 0.14))
        case "fiber": return ("carrot.fill", Color(red: 0.29, green: 0.63, blue: 0.44))
        case "active_energy": return ("bolt.heart.fill", Color(red: 0.91, green: 0.36, blue: 0.52))
        case "basal_energy": return ("bed.double.fill", Color(red: 0.57, green: 0.49, blue: 0.72))
        case "distance": return ("map.fill", .cyan)
        case "hrv": return ("waveform.path.ecg", Color(red: 0.75, green: 0.39, blue: 0.68))
        case "vo2_max": return ("lungs.fill", Color(red: 0.26, green: 0.60, blue: 0.90))
        case "run_duration": return ("stopwatch.fill", Color(red: 0.50, green: 0.48, blue: 0.93))
        case "run_distance": return ("figure.run", Color(red: 0.13, green: 0.49, blue: 0.68))
        case "soccer_duration": return ("soccerball", .mint)
        default: return ("chart.xyaxis.line", .secondary)
        }
    }
}

struct TrendCard: View {
    let key: String
    let trend: Trend?
    let period: ReviewPeriod
    let compact: Bool
    let target: MetricTarget?
    let marked: [Int: [WeekTag]]

    let showEvidence: () -> Void
    let editTarget: () -> Void

    private var style: (icon: String, color: Color) { MetricStyle.forKey(key) }
    private var inset: CGFloat { compact ? 12 : 16 }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: showEvidence) { chart }
                .disabled(trend == nil)
                .accessibilityHint("Show weekly averages, dates and source")
            if let trend, CardSettings.supported.contains(key) {
                Divider().padding(.horizontal, inset)
                Button(action: editTarget) {
                    TargetIndicator(status: trend.targetStatus(target, period: period), target: target)
                        .padding(.horizontal, inset)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: compact ? 44 : 40, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityHint("Edit the \(CardSettings.title(key, trend: trend)) target")
            }
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .monospacedDigit()
        .panel()
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 9) {
            HStack(spacing: 5) {
                Image(systemName: style.icon).foregroundStyle(style.color)
                Text(CardSettings.title(key, trend: trend)).font(.subheadline.bold())
                Spacer(minLength: 0)
                if trend != nil {
                    Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
            if let trend, let last = trend.weeks.lastIndex(where: { $0.average != nil }) {
                let current = trend.compare ? trend.recent : trend.weeks[last]
                if let value = current.average {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(trend.unit == "h" ? trend.formatted(value) : trend.displayValue(value).display(trend.precision))
                            .font(.system(.title, design: .rounded).bold())
                        if trend.unit != "h" {
                            Text(trend.unitLabel).font(.caption).foregroundStyle(.secondary)
                        }
                    }.lineLimit(1).minimumScaleFactor(0.68)
                    WeeklyPlot(weeks: trend.weeks, color: style.color, marked: marked)
                        .frame(height: compact ? 34 : 46)
                    VStack(alignment: .leading, spacing: 3) {
                        if trend.compare, let prior = trend.prior.average {
                            Text(comparison(trend, value: value, prior: prior))
                                .font(.caption.weight(.semibold))
                            Text("\(trend.prior.days) → \(current.days) days logged")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            let ending = Day.adding(7 * last + 6, to: period.start)
                            Text("Week ending " + Day.short.string(from: ending))
                                .font(.caption.weight(.semibold))
                            Text("Snapshot · \(current.days)/7 days").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Text("—").font(.title)
                Text("No logged days in this period").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, inset)
        .padding(.top, inset)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: compact ? 156 : 178, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func comparison(_ trend: Trend, value: Double, prior: Double) -> String {
        if trend.unit == "h" {
            let minutes = ((value - prior) * 60).rounded().display(0, signed: true)
            return "\(minutes) min · was \(trend.formatted(prior))"
        }
        let delta = (value - prior).display(trend.precision, signed: true)
        let unit = trend.unit == "%" ? "pp" : trend.unitLabel
        return "\(delta) \(unit) · was \(prior.display(trend.precision))"
    }
}

private struct TargetIndicator: View {
    let status: TargetStatus
    let target: MetricTarget?
    @Environment(\.colorScheme) private var scheme

    private var style: (title: String, icon: String, color: Color) {
        let green = scheme == .dark ? Color.green : Color(red: 0.05, green: 0.45, blue: 0.26)
        let red = scheme == .dark ? Color(red: 1, green: 0.46, blue: 0.42) :
                                    Color(red: 0.75, green: 0.15, blue: 0.18)
        switch status {
        case .unset: return ("No target set", "scope", .secondary)
        case .met: return ("On target", "checkmark.circle.fill", green)
        case .below: return ("Below target", "arrow.down.circle.fill", red)
        case .above: return ("Above target", "arrow.up.circle.fill", red)
        case .limited: return ("Limited data", "clock", .secondary)
        }
    }

    var body: some View {
        let name = HStack(spacing: 5) {
            Image(systemName: style.icon).accessibilityHidden(true)
            Text(style.title)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(style.color)
        HStack(spacing: 4) {
            if let target {
                let limit = Text(target.label).font(.caption).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) { name.fixedSize(); Spacer(minLength: 0); limit.fixedSize() }
                    VStack(alignment: .leading, spacing: 2) { name; limit }
                }
            } else {
                name
                Spacer(minLength: 0)
                Image(systemName: "plus").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct WeeklyPlot: View {
    let weeks: [Summary]
    let color: Color
    let marked: [Int: [WeekTag]]

    var body: some View {
        Canvas { context, size in
            let values = weeks.compactMap(\.average)
            guard let low = values.min(), let high = values.max() else { return }
            let stride = size.width / CGFloat(weeks.count)
            let span = max(high - low, 0.001)
            let floor = size.height - 4
            let mid = size.width / 2
            var guide = Path()
            guide.move(to: CGPoint(x: mid, y: 0))
            guide.addLine(to: CGPoint(x: mid, y: size.height))
            context.stroke(guide, with: .color(.secondary.opacity(0.5)), style: StrokeStyle(dash: [2, 3]))
            var previous: CGPoint?
            for (i, week) in weeks.enumerated() {
                let x = stride * (CGFloat(i) + 0.5)
                if marked[i] != nil {
                    var stem = Path()
                    stem.move(to: CGPoint(x: x, y: 0))
                    stem.addLine(to: CGPoint(x: x, y: size.height))
                    context.stroke(stem, with: .color(.primary.opacity(0.45)), lineWidth: 1)
                    var flag = Path()
                    flag.move(to: CGPoint(x: x, y: 0))
                    flag.addLine(to: CGPoint(x: x + (x > mid ? -6 : 6), y: 3))
                    flag.addLine(to: CGPoint(x: x, y: 6))
                    context.fill(flag, with: .color(.primary.opacity(0.75)))
                }
                guard let value = week.average else {
                    previous = nil
                    context.fill(Path(ellipseIn: CGRect(x: x-1.5, y: floor-1.5, width: 3, height: 3)),
                                 with: .color(.secondary.opacity(0.35)))
                    continue
                }
                let y = high == low ? size.height/2 : floor - (floor - 4) * CGFloat((value-low)/span)
                let point = CGPoint(x: x, y: y)
                if let prior = previous {
                    var line = Path()
                    line.move(to: prior)
                    line.addLine(to: point)
                    var fill = line
                    fill.addLine(to: CGPoint(x: x, y: size.height))
                    fill.addLine(to: CGPoint(x: prior.x, y: size.height))
                    fill.closeSubpath()
                    context.fill(fill, with: .linearGradient(Gradient(colors: [color.opacity(0.24), color.opacity(0.01)]),
                            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                let radius: CGFloat = i == weeks.count - 1 || previous == nil ? 3.5 : 1.8
                context.fill(Path(ellipseIn: CGRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2)),
                             with: .color(color))
                previous = point
            }
        }.accessibilityHidden(true)
    }
}

struct Evidence: View {
    let trend: Trend
    let period: ReviewPeriod
    let marked: [Int: [WeekTag]]
    let takeaway: WeeklyTakeaway?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(trend.title).font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    Text(trend.source).font(.headline)
                    if let takeaway {
                        Text(takeaway.headline).font(.headline)
                        Text(takeaway.detail).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text(period.interval + " · \(trend.dates.count)/\(period.weeks*7) days")
                        if trend.compare {
                            Text("First \(period.half) weeks · \(trend.prior.days) days logged\nLast \(period.half) weeks · \(trend.recent.days) days logged")
                        } else {
                            Text("Showing the latest logged week. There aren’t enough weeks with data in both halves to compare.")
                        }
                    }
                    if trend.withheld > 0 {
                        Text("\(trend.withheld) days excluded across the full review due to conflicting or overlapping samples.")
                    }
                    Divider()
                    ForEach((takeaway?.evidenceWeeks ?? trend.weeks.indices).reversed(), id: \.self) { i in
                        week(i)
                        Divider()
                    }
                }
            }
        }
        .padding(22)
        #if os(macOS)
        .frame(width: 480, height: 540)
        #endif
    }

    private func week(_ i: Int) -> some View {
        let item = trend.weeks[i]
        let start = Day.adding(7 * i, to: period.start)
        let end = Day.adding(6, to: start)
        let days = trend.dates.filter { $0 >= start && $0 <= end }
        return VStack(alignment: .leading, spacing: 4) {
            Text(Day.range(start, end)).font(.headline)
            if let tags = marked[i] {
                Label(tags.map(\.rawValue).joined(separator: " · "), systemImage: "flag.fill")
                    .font(.callout.weight(.medium))
            }
            if let value = item.average {
                Text(trend.formatted(value) + " · \(item.days)/7 days" + (item.days < 7 ? " · Partial" : ""))
                Text(days.map(Day.short.string).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No logged days").foregroundStyle(.secondary)
            }
            if takeaway == nil && period.weeks > 1 && period.weeks % 2 == 1 && i == period.half {
                Text("Middle week · excluded from comparison").font(.caption)
            }
        }
    }
}
