import SwiftUI

struct WeeklyRecapSheet: View {
    let recap: WeeklyRecap
    let period: ReviewPeriod
    let markers: WeekMarkers
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Weekly recap").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            ScrollView {
                WeeklyRecapDetails(recap: recap, period: period, markers: markers)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 510, height: 580)
        #endif
    }
}

private struct SnapshotLine: View {
    let row: WeeklySnapshotRow

    private var measure: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.title).font(.subheadline.weight(.semibold))
            if let coverage = row.coverage {
                Text(coverage).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func values(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(row.average).font(.headline)
            Text(row.change).font(.subheadline).foregroundStyle(.secondary)
        }
        .monospacedDigit()
    }

    var body: some View {
        let style = MetricStyle.forKey(row.key)
        HStack(spacing: 10) {
            Image(systemName: style.icon).foregroundStyle(style.color)
                .frame(width: 24).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack {
                    measure.fixedSize()
                    Spacer(minLength: 8)
                    values(.trailing).fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    measure
                    values(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

struct WeeklyRecapDetails: View {
    let recap: WeeklyRecap
    let period: ReviewPeriod
    let markers: WeekMarkers

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Day.range(Day.adding(-6, to: recap.end), recap.end))
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            if !recap.snapshot.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Weekly snapshot").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Daily averages vs. last week. Changes need at least 5 logged days in each week.")
                        .font(.caption).foregroundStyle(.secondary)
                    VStack(spacing: 0) {
                        ForEach(recap.snapshot, id: \.key) { row in
                            if row.key != recap.snapshot.first?.key { Divider() }
                            SnapshotLine(row: row)
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            if let lead = recap.lead {
                Text(lead.headline).font(.headline)
                Text(lead.detail).font(.subheadline).foregroundStyle(.secondary)
                if !recap.related.isEmpty {
                    Text("Over the same two weeks").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(recap.related, id: \.key) { change in
                        let style = MetricStyle.forKey(change.key)
                        Label {
                            Text(change.headline)
                        } icon: {
                            Image(systemName: style.icon).foregroundStyle(style.color)
                        }
                    }
                    Text("Each average uses its own logged days. At least five dates each week overlap with the first measure. These changes don’t establish a cause.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            let weeks = recap.lead?.evidenceWeeks ?? (period.weeks - 1)..<period.weeks
            ForEach(weeks.reversed(), id: \.self) { index in
                let end = Day.adding(7 * index + 6, to: period.start)
                let tags = markers.tags(ending: end)
                if !tags.isEmpty {
                    Label(Day.long.string(from: end) + " · " + tags.map(\.rawValue).joined(separator: " · "),
                          systemImage: "flag.fill").font(.callout.weight(.medium))
                }
            }
            if recap.trainingDays > 0 {
                if recap.lead != nil { Divider() }
                training
            }
            if let lead = recap.lead {
                Divider()
                Text("Dates and sources").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach([lead] + recap.related, id: \.key) { item in
                    if let trend = period.metrics[item.key] {
                        readings(item, trend: trend)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
    }

    @ViewBuilder private var training: some View {
        Label("Training", systemImage: "dumbbell").font(.headline).accessibilityAddTraits(.isHeader)
        if recap.goalWeeks.count >= 2 {
            DisclosureGroup(recap.trainingSummary) {
                ForEach(recap.goalWeeks.indices, id: \.self) { index in
                    let date = Day.adding(-7 * index, to: recap.end)
                    Text("Week ending \(Day.long.string(from: date)) · \(recap.goalWeeks[index]) days")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .font(.callout).padding(.vertical, 2)
                }
            }
        } else {
            Text(recap.trainingSummary)
        }
        ForEach(recap.bests.indices, id: \.self) { index in
            let best = recap.bests[index]
            let base = best.base.map { $0.display(2) + " lb" } ?? "unreported"
            VStack(alignment: .leading, spacing: 5) {
                Label("New logged best · \(best.name)", systemImage: "trophy").font(.headline)
                Text("\(best.recent.display(2)) lb · \(Day.long.string(from: best.recentDay))")
                    .font(.title3.bold()).monospacedDigit()
                Text("Previous best · \(best.prior.display(2)) lb on \(Day.long.string(from: best.priorDay))")
                Text("\(best.reps.display()) reps · \(best.rir.display()) reps in reserve · Base \(base)")
                Text(best.priorN == 1 ? "Only one earlier matching day." : "\(best.priorN) earlier matching days")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
        }
        Text("Cadence counts distinct days in imported MacroFactor workouts and compares matching standard sets. Missing sessions can change these results.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private func readings(_ item: WeeklyTakeaway, trend: Trend) -> some View {
        let style = MetricStyle.forKey(item.key)
        return VStack(alignment: .leading, spacing: 5) {
            Label {
                Text(CardSettings.title(item.key, trend: trend)).font(.headline)
            } icon: {
                Image(systemName: style.icon).foregroundStyle(style.color)
            }
            Text(trend.source).font(.subheadline).foregroundStyle(.secondary)
            ForEach(item.evidenceWeeks.reversed(), id: \.self) { index in
                let start = Day.adding(7 * index, to: period.start)
                Text(Day.range(start, Day.adding(6, to: start))).font(.callout.bold()).padding(.top, 3)
                WeekReadings(trend: trend, index: index, start: start)
            }
            if trend.withheld > 0 {
                Text("\(trend.withheld) days excluded across the full review due to conflicting or overlapping samples.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }
}
