import SwiftUI

/// A single disclosure keeps source problems visible without covering the review.
struct SourceStatusView: View {
    let overview: SourceOverview
    let wide: Bool
    @Binding var expanded: Bool
    let openSettings: (DataSource) -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    private var saved: Bool { overview.activity == nil }
    private var alerts: Int { overview.alertCount }
    private var title: String { saved ? "Saved review" : "Data sources" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: alerts > 0 ? "exclamationmark.triangle.fill" : "square.stack.3d.up")
                        .foregroundStyle(alerts > 0 ? Color.orange : Color.accentColor)
                    header
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption.bold()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title). \(overview.headline). \(alerts) \(alerts == 1 ? "alert" : "alerts")")
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityHint(expanded ? "Hide source details" : "Show dates and sync details")
            if expanded { details }
        }
        .background((alerts > 0 ? Color.orange : Color.primary).opacity(alerts > 0 ? 0.08 : 0.045),
                    in: RoundedRectangle(cornerRadius: 14))
    }

    private var header: some View {
        let heading = Text(title).font(.subheadline.weight(.semibold))
        let summary = Text(overview.headline + (alerts > 1 ? "  +\(alerts - 1)" : ""))
            .font(.subheadline).foregroundStyle(alerts > 0 ? Color.primary : Color.secondary)
        return ViewThatFits(in: .horizontal) {
            if !expanded && !overview.reviewBehind && !textSize.isAccessibilitySize {
                HStack(spacing: 20) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    ForEach(overview.rows) { row in
                        HStack(spacing: 5) {
                            statusIcon(row)
                            Text(row.id.title).fontWeight(.medium)
                            Text(row.warning?.title ?? row.age).foregroundStyle(.secondary)
                        }.font(.subheadline).fixedSize()
                    }
                }
            }
            HStack { heading.fixedSize(); Spacer(); summary.fixedSize() }
            VStack(alignment: .leading, spacing: 3) { heading; summary }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder private func statusIcon(_ row: SourceFreshness) -> some View {
        if row.warning != nil {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        } else if row.needsAttention {
            Image(systemName: "clock.badge.exclamationmark").foregroundStyle(.orange)
        } else if row.daysAgo == nil {
            Image(systemName: "minus.circle").foregroundStyle(.secondary)
        } else {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            if saved {
                Text("This file is a snapshot. Live sync status is hidden while you view it.")
            }
            if overview.reviewBehind {
                Label("This review ends \(Day.long.string(from: overview.reviewEnd)). Sync or import on your Mac to update it.",
                      systemImage: "calendar.badge.clock").fontWeight(.medium)
            }
            if overview.rows.first?.dates == nil {
                Text("This older review has no source dates. Generate a new review on your Mac or sync again.")
            } else if overview.rows.contains(where: { ($0.dates?.latest ?? .distantPast) > overview.reviewEnd }) {
                Text("New records after \(Day.long.string(from: overview.reviewEnd)) will appear in a later weekly review.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            let columns = wide && !textSize.isAccessibilitySize
            let layout = columns ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                                 : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            layout {
                ForEach(overview.rows) { row in
                    if row.id != .health { Divider() }
                    sourceDetails(row).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if overview.rows.first?.dates != nil {
                Text("Cadence flags Health records at least two days old and nutrition or workout records over a week old.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 14)
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func sourceDetails(_ row: SourceFreshness) -> some View {
        let name = Text(row.id == .health ? row.id.title : "MacroFactor \(row.id.title)").font(.headline)
        let status = HStack(spacing: 5) {
            statusIcon(row)
            Text(row.warning?.title ?? row.age).fontWeight(.medium)
        }
        return VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack { name.fixedSize(); Spacer(); status.fixedSize() }
                VStack(alignment: .leading, spacing: 3) { name; status }
            }
            if let date = row.dates?.latest {
                detail(row.id == .workouts ? "Latest workout" : "Latest record", Day.long.string(from: date))
            } else if row.warning != nil {
                Text(row.age).foregroundStyle(.secondary)
            }
            if let imported = row.dates?.imported {
                timestamp("Last import", imported)
            }
            if let activity = overview.activity {
                if row.id == .health && activity.paired {
                    if let sync = activity.lastSync {
                        timestamp("Last sync", sync.date)
                        if let change = sync.change {
                            detail("Result", change.rawValue)
                        }
                    } else {
                        Text("Waiting for a sync on this device.").foregroundStyle(.secondary)
                    }
                }
                if row.id == .workouts {
                    if let check = activity.lastCheck { timestamp("Bridge checked", check) }
                    if let export = activity.lastExport { timestamp("Last successful export", export) }
                }
            }
            if !saved {
                if let advice = row.advice {
                    Text(advice).foregroundStyle(row.needsAttention ? Color.primary : Color.secondary)
                }
                if row.id == .health {
                    shortcut("Apple Health sync", source: .health)
                }
                #if os(macOS)
                if row.id == .workouts {
                    shortcut("Workout setup", source: .workouts)
                }
                #endif
            }
        }
    }

    private func shortcut(_ title: String, source: DataSource) -> some View {
        Button { openSettings(source) } label: {
            HStack(spacing: 4) {
                Text(title).fontWeight(.semibold)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .foregroundStyle(Color.accentColor)
            #if os(iOS)
            .frame(minHeight: 44)
            #else
            .frame(minHeight: 26)
            #endif
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func detail(_ label: String, _ value: String) -> some View {
        let caption = Text(label).foregroundStyle(.secondary)
        return ViewThatFits(in: .horizontal) {
            HStack { caption.fixedSize(); Spacer(); Text(value).fixedSize() }
            VStack(alignment: .leading, spacing: 2) { caption; Text(value) }
        }
        .accessibilityElement(children: .combine)
    }

    private func timestamp(_ label: String, _ date: Date) -> some View {
        detail(label, date.formatted(date: .abbreviated, time: .shortened))
    }
}
