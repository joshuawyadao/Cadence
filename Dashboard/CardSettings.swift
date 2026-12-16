import SwiftUI

struct CardSettings: Equatable {
    static let defaults = ["weight", "steps", "sleep", "resting_hr"]
    static let supported: Set<String> = [
        "weight", "steps", "sleep", "resting_hr", "expenditure", "calories", "protein",
        "body_fat", "waist", "carbs", "fat", "fiber", "active_energy", "basal_energy",
        "distance", "hrv", "vo2_max", "run_duration", "run_distance", "soccer_duration"
    ]

    var pins: [String]
    var stepGoal: Int?

    private struct Stored: Codable {
        var pins: [String]
        var stepGoal: Int?
    }

    init(raw: String) {
        guard let data = raw.data(using: .utf8),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.pins.count == 4,
              Set(stored.pins).count == 4,
              stored.pins.allSatisfy({ Self.supported.contains($0) }),
              stored.stepGoal.map({ (1...100_000).contains($0) }) ?? true else {
            pins = Self.defaults
            stepGoal = nil
            return
        }
        pins = stored.pins
        stepGoal = stored.stepGoal
    }

    var raw: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(Stored(pins: pins, stepGoal: stepGoal)),
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    mutating func replace(at index: Int, with key: String) {
        guard pins.indices.contains(index), Self.supported.contains(key) else { return }
        if let other = pins.firstIndex(of: key) {
            pins.swapAt(index, other)
        } else {
            pins[index] = key
        }
    }

    func secondary(_ keys: [String]) -> [String] {
        let priority = ["expenditure", "calories", "protein"]
        return Set(keys).subtracting(pins).sorted { left, right in
            let leftRank = priority.firstIndex(of: left) ?? priority.count
            let rightRank = priority.firstIndex(of: right) ?? priority.count
            return leftRank == rightRank ? left < right : leftRank < rightRank
        }
    }

    static func title(_ key: String, trend: Trend?) -> String {
        switch key {
        case "weight": return "Weight"
        case "steps": return "Steps"
        case "sleep": return "Sleep"
        case "resting_hr": return "Resting heart rate"
        case "expenditure": return "Estimated expenditure"
        case "calories": return "Calories"
        case "protein": return "Protein"
        case "body_fat": return "Body fat estimate"
        case "hrv": return "HRV"
        case "vo2_max": return "VO₂ max"
        case "distance": return "Walking + running distance"
        case "run_duration": return "Running"
        case "run_distance": return "Running distance"
        case "soccer_duration": return "Soccer"
        case "active_energy": return "Active energy"
        case "basal_energy": return "Resting energy"
        default: return trend?.title ?? key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

struct CardSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: CardSettings
    @State private var goalText: String
    let metrics: [String: Trend]
    let save: (CardSettings) -> Void

    init(settings: CardSettings, metrics: [String: Trend], save: @escaping (CardSettings) -> Void) {
        _draft = State(initialValue: settings)
        _goalText = State(initialValue: settings.stepGoal.map(String.init) ?? "")
        self.metrics = metrics
        self.save = save
    }

    private var choices: [String] {
        let available = Set(metrics.keys).intersection(CardSettings.supported).union(draft.pins)
        return available.sorted {
            CardSettings.title($0, trend: metrics[$0]) < CardSettings.title($1, trend: metrics[$1])
        }
    }

    private var target: Int? {
        Int(goalText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var validTarget: Bool {
        goalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            target.map { (1...100_000).contains($0) } == true
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Customize your overview").font(.title2.bold())
                    Text("Choose and arrange the four measures you want to see first.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }

                VStack(spacing: 8) {
                    ForEach(draft.pins.indices, id: \.self) { index in
                        if typeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Card \(index + 1)").font(.subheadline.bold())
                                cardChoice(at: index)
                                reorderButtons(at: index)
                            }
                            .padding(10)
                            .background(Color.panel, in: RoundedRectangle(cornerRadius: 12))
                        } else {
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.subheadline.bold()).foregroundStyle(.secondary)
                                    .frame(width: 24)
                                cardChoice(at: index)
                                reorderButtons(at: index)
                            }
                            .padding(10)
                            .background(Color.panel, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Daily steps target").font(.headline)
                    TextField("No target set", text: $goalText)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                    Text("Optional. Compare your displayed daily average with this target. Leave blank to turn it off.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !validTarget {
                        Text("Enter a whole number from 1 to 100,000.")
                            .font(.caption).foregroundStyle(.red)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack {
                        resetButton
                        Spacer()
                        cancelButton
                        saveButton
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        resetButton
                        HStack {
                            Spacer()
                            cancelButton
                            saveButton
                        }
                    }
                }
            }
            .frame(maxWidth: 490)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .background(Color.surface)
        #if os(macOS)
        .frame(width: 480, height: 490)
        #endif
    }

    private func cardChoice(at index: Int) -> some View {
        Picker("Card \(index + 1)", selection: Binding(
            get: { draft.pins[index] },
            set: { draft.replace(at: index, with: $0) }
        )) {
            ForEach(choices, id: \.self) { key in
                Text(CardSettings.title(key, trend: metrics[key])).tag(key)
            }
        }
        .labelsHidden()
        .frame(maxWidth: .infinity)
    }

    private func reorderButtons(at index: Int) -> some View {
        HStack(spacing: 8) {
            Button { draft.pins.swapAt(index, index - 1) } label: {
                Image(systemName: "arrow.up")
            }
            .disabled(index == 0)
            .accessibilityLabel("Move card \(index + 1) up")
            Button { draft.pins.swapAt(index, index + 1) } label: {
                Image(systemName: "arrow.down")
            }
            .disabled(index == draft.pins.count - 1)
            .accessibilityLabel("Move card \(index + 1) down")
        }
    }

    private var resetButton: some View {
        Button("Reset to defaults") {
            draft = CardSettings(raw: "")
            goalText = ""
        }
    }

    private var cancelButton: some View {
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
    }

    private var saveButton: some View {
        Button("Save") {
            draft.stepGoal = target
            save(draft)
            dismiss()
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
        .disabled(!validTarget)
    }
}
