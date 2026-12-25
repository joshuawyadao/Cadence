import SwiftUI

struct StrengthSection: View {
    let period: ReviewPeriod
    let compact: Bool
    @State private var list = false
    @AppStorage("dashboardTrainingExpanded") private var showTraining = false
    @State private var selected = ""

    private var group: String { selected.isEmpty ? period.lifts.first?.group ?? "Chest" : selected }
    private var matches: [Lift] { period.lifts.filter { $0.group == group } }
    private var selection: Binding<String> {
        Binding(get: { group }, set: { selected = $0 })
    }
    private var method: String {
        period.effort ? "Matched reps and reps in reserve (RIR)" :
            "Matched reps only · Earlier records have inconsistent effort data."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title.fixedSize()
                    Spacer()
                    mode.frame(width: 170)
                }
                VStack(alignment: .leading) { title; mode }
            }
            if period.lifts.isEmpty {
                ContentUnavailableView("No matched lifts", systemImage: "dumbbell",
                                       description: Text("Try another range to look for matching sets in both halves."))
                    .panel()
            } else {
                HStack(spacing: 10) {
                    ForEach(["Higher", "Same", "Lower"], id: \.self) { status in
                        let count = period.lifts.filter { $0.direction == status }.count
                        HStack(spacing: 5) {
                            Text(symbol(status)).font(.headline.bold()).foregroundStyle(tint(status))
                            Text("\(count)").font(.headline)
                            Text(status).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(tint(status).opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                let layout = compact ? AnyLayout(VStackLayout(spacing: 16)) :
                                       AnyLayout(HStackLayout(alignment: .top, spacing: 22))
                layout {
                    if list {
                        muscleList
                            .frame(maxWidth: compact ? .infinity : 340)
                    } else {
                        MuscleMap(statuses: period.statuses, selection: selection)
                            .frame(maxWidth: compact ? .infinity : 350)
                    }
                    detail
                }.padding(compact ? 12 : 18).panel()
            }
            if period.training.contains(where: { $0 > 0 }) {
                ExpansionRow(title: "Training goal · \(period.training.filter { $0 >= 4 }.count) of \(period.weeks) weeks with 4+ days",
                             icon: "calendar", expanded: $showTraining)
                if showTraining {
                    ForEach(period.training.indices.reversed(), id: \.self) { i in
                        HStack {
                            Text("Week ending " + Day.short.string(from: Day.adding(i * 7 + 6, to: period.start)))
                            Spacer()
                            Text(period.training[i] == 0 ? "No logs" : "\(period.training[i]) days")
                        }.font(.callout).padding(.vertical, 3)
                    }
                    Text("An export can’t confirm every session was logged.").font(.caption)
                }
            }
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Strength").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(method).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var mode: some View {
        ChoiceBar(label: "Strength view", choices: [false, true], selection: $list) {
            $0 ? "List" : "Map"
        }
    }

    private var muscleList: some View {
        let states = period.statuses
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(period.groups, id: \.self) { name in
                let status = states[name] ?? "No match"
                Button {
                    selected = name
                } label: {
                    HStack {
                        Text(name)
                        Spacer()
                        Text(symbol(status) + " " + status).foregroundStyle(tint(status))
                    }
                    .padding(.horizontal, 10).frame(minHeight: 38)
                    .background(Color.accentColor.opacity(group == name ? 0.12 : 0),
                                in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(name == group ? .isSelected : [])
            }
        }
    }

    private var detail: some View {
        let status = period.statuses[group] ?? "No match"
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Muscle group", selection: selection) {
                    ForEach(period.groups, id: \.self) { Text($0).tag($0) }
                }.labelsHidden().pickerStyle(.menu).controlSize(.large)
                Spacer()
                Text(symbol(status) + " " + status).font(.headline).foregroundStyle(tint(status))
            }
            if matches.isEmpty {
                Text("No comparable sets for this muscle in both halves.").foregroundStyle(.secondary)
            }
            ForEach(Array(matches.enumerated()), id: \.offset) { _, lift in
                Divider()
                Text(lift.name).font(.headline).fixedSize(horizontal: false, vertical: true)
                let change = (lift.recent / lift.prior - 1) * 100
                HStack {
                    Text("\(lift.prior.display(2)) → \(lift.recent.display(2)) lb")
                        .font(.system(.title3, design: .rounded).bold())
                    Spacer()
                    Text(change.display(signed: true) + "%").foregroundStyle(tint(lift.direction)).bold()
                }.monospacedDigit()
                let effort = lift.rir.map { " · " + $0.display() + " RIR" } ?? ""
                let base = lift.base.map { $0.display(2) + " lb" } ?? "unreported"
                Text("\(lift.reps.display()) reps" + effort + " · Base " + base).font(.callout)
                Text("\(lift.priorN) → \(lift.recentN) matching sessions").foregroundStyle(.secondary)
                if lift.limited {
                    Label("Only one matching date in at least one half.", systemImage: "info.circle")
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            Divider()
            Text("Estimated primary muscle · Each lift describes one movement. ± means opposing changes. A dot means no match.")
                .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func symbol(_ status: String) -> String {
        ["Higher":"↑", "Same":"=", "Lower":"↓", "Mixed":"±"][status] ?? "·"
    }

    private func tint(_ status: String) -> Color {
        switch status {
        case "Higher": .green
        case "Same": .blue
        case "Lower": .orange
        case "Mixed": .purple
        default: .secondary
        }
    }
}
