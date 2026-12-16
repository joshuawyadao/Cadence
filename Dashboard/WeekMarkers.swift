import SwiftUI

enum WeekTag: String, CaseIterable, Codable {
    case cut = "Cut"
    case deload = "Deload"
    case training = "New training block"
    case travel = "Travel"
}

/// Store week-ending calendar dates so a marker follows its week across ranges and imports.
struct WeekMarkers {
    private var entries: [String: [WeekTag]]

    init(raw: String) {
        entries = (try? JSONDecoder().decode([String: [WeekTag]].self, from: Data(raw.utf8))) ?? [:]
    }

    var raw: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(entries) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func tags(ending date: Date) -> [WeekTag] {
        entries[Day.iso.string(from: date)] ?? []
    }

    mutating func toggle(_ tag: WeekTag, ending date: Date) {
        let key = Day.iso.string(from: date)
        var tags = Set(entries[key] ?? [])
        if !tags.insert(tag).inserted { tags.remove(tag) }
        entries[key] = tags.isEmpty ? nil : WeekTag.allCases.filter(tags.contains)
    }

    func inPeriod(_ period: ReviewPeriod) -> [Int: [WeekTag]] {
        var result = [Int: [WeekTag]]()
        for (key, tags) in entries {
            guard let date = Day.iso.date(from: key), date >= period.start, date <= period.end,
                  Day.calendar.component(.weekday, from: date) == 7, !tags.isEmpty else { continue }
            result[Int(date.timeIntervalSince(period.start) / (7 * 86400))] = tags
        }
        return result
    }
}

struct WeekMarkersSheet: View {
    let period: ReviewPeriod
    @State var draft: WeekMarkers
    let save: (WeekMarkers) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Week markers").font(.title2.bold())
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(draft); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            Text("Mark a week on every chart. Select a checked marker to remove it. Markers stay on this device and apply to any review that includes the date.")
                .font(.subheadline).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(period.training.indices.reversed(), id: \.self) { index in
                        row(ending: Day.adding(index * 7 + 6, to: period.start))
                        Divider()
                    }
                }
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 490, height: 510)
        #endif
    }

    private func row(ending date: Date) -> some View {
        let tags = draft.tags(ending: date)
        let range = Day.range(Day.adding(-6, to: date), date)
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(range).font(.headline)
                if !tags.isEmpty {
                    Label(tags.map(\.rawValue).joined(separator: " · "), systemImage: "flag.fill")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Menu(tags.isEmpty ? "Add" : "Edit") {
                ForEach(WeekTag.allCases, id: \.self) { tag in
                    Toggle(tag.rawValue, isOn: Binding(
                        get: { draft.tags(ending: date).contains(tag) },
                        set: { selected in
                            if draft.tags(ending: date).contains(tag) != selected {
                                draft.toggle(tag, ending: date)
                            }
                        }
                    ))
                }
            }
            .fixedSize()
            .accessibilityLabel("Edit markers for \(range)")
        }
        .frame(minHeight: 44)
    }
}
