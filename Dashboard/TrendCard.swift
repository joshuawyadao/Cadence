import SwiftUI

extension Trend {
    var precision: Int {
        switch unit {
        case "count", "kcal": return 0
        case "lb", "mi", "h": return 2
        default: return 1
        }
    }
    var unitLabel: String { unit == "count" ? "steps" : unit }
    func formatted(_ value: Double) -> String {
        value.display(precision) + " " + unitLabel
    }
}

struct TrendCard: View {
    let key: String
    let trend: Trend?
    let period: ReviewPeriod
    let compact: Bool

    private var style: (String, Color) {
        switch key {
        case "weight": return ("scalemass", .teal)
        case "steps": return ("figure.walk", .blue)
        case "calories": return ("flame.fill", .orange)
        case "protein": return ("fork.knife", .purple)
        case "sleep": return ("moon.fill", .indigo)
        case "resting_hr", "hrv": return ("heart.fill", .pink)
        default: return ("chart.xyaxis.line", .teal)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 9) {
            HStack(spacing: 5) {
                Image(systemName: style.0).foregroundStyle(style.1)
                Text(trend?.title ?? key.capitalized).font(.subheadline.bold())
                Spacer(minLength: 0)
                if trend != nil {
                    Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
            if let trend, let last = trend.weeks.lastIndex(where: { $0.average != nil }) {
                let current = trend.compare ? trend.recent : trend.weeks[last]
                if let value = current.average {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(value.display(trend.precision)).font(.system(.title, design: .rounded).bold())
                        Text(trend.unitLabel).font(.caption).foregroundStyle(.secondary)
                    }.lineLimit(1).minimumScaleFactor(0.68)
                    WeeklyPlot(weeks: trend.weeks, color: style.1)
                        .frame(height: compact ? 34 : 46)
                    VStack(alignment: .leading, spacing: 3) {
                        if trend.compare, let prior = trend.prior.average {
                            let delta = (value-prior).display(trend.precision, signed: true)
                            let unit = trend.unit == "%" ? "pp" : trend.unitLabel
                            Text("\(delta) \(unit) · was \(prior.display(trend.precision))")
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
        .monospacedDigit()
        .padding(compact ? 12 : 16)
        .frame(maxWidth: .infinity, minHeight: compact ? 156 : 178, alignment: .topLeading)
        .panel()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct WeeklyPlot: View {
    let weeks: [Summary]
    let color: Color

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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(trend.title).font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            Text(trend.source).font(.headline)
            Text(period.interval + " · \(trend.dates.count)/\(period.weeks*7) days")
            if trend.compare {
                Text("First \(period.half) weeks · \(trend.prior.days) days logged\nLast \(period.half) weeks · \(trend.recent.days) days logged")
            } else {
                Text("Showing the latest logged week. There aren’t enough weeks with data in both halves to compare.")
            }
            if trend.withheld > 0 {
                Text("\(trend.withheld) days excluded due to conflicting or overlapping samples.")
            }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(trend.weeks.indices.reversed(), id: \.self) { i in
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
            if let value = item.average {
                Text(trend.formatted(value) + " · \(item.days)/7 days" + (item.days < 7 ? " · Partial" : ""))
                Text(days.map(Day.short.string).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No logged days").foregroundStyle(.secondary)
            }
            if period.weeks > 1 && period.weeks % 2 == 1 && i == period.half {
                Text("Middle week · excluded from comparison").font(.caption)
            }
        }
    }
}
