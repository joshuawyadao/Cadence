import SwiftUI

struct CardSettings: Equatable {
    static let defaults = ["weight", "steps", "sleep", "resting_hr"]
    static let supported: Set<String> = [
        "weight", "steps", "sleep", "resting_hr", "expenditure", "calories", "protein",
        "body_fat", "waist", "carbs", "fat", "fiber", "active_energy", "basal_energy",
        "distance", "hrv", "vo2_max", "run_duration", "run_distance", "soccer_duration"
    ]

    var pins: [String]
    var targets: [String: MetricTarget]

    private struct Stored: Codable {
        var pins: [String]
        // Older installations stored a single minimum for steps.
        var stepGoal: Int?
        var targets: [String: MetricTarget]?
    }

    init(raw: String) {
        guard let data = raw.data(using: .utf8),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.pins.count == 4,
              Set(stored.pins).count == 4,
              stored.pins.allSatisfy({ Self.supported.contains($0) }) else {
            pins = Self.defaults
            targets = [:]
            return
        }
        pins = stored.pins
        targets = (stored.targets ?? [:]).filter { Self.supported.contains($0.key) && $0.value.isValid }
        if stored.targets == nil, let steps = stored.stepGoal, (1...100_000).contains(steps) {
            targets["steps"] = MetricTarget(mode: .atLeast, value: Double(steps), unit: "count")
        }
    }

    var raw: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(Stored(pins: pins, targets: targets)),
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

    // Commit only fields the user edited, keeping targets from other reviews intact.
    func applying(_ edits: [String: TargetDraft], metrics: [String: Trend]) -> Self? {
        var result = self
        for (key, edit) in edits {
            guard let trend = metrics[key], Self.supported.contains(key) else { continue }
            if edit.mode == .off {
                result.targets.removeValue(forKey: key)
            } else if let target = edit.target(unit: trend.unit) {
                result.targets[key] = target
            } else {
                return nil
            }
        }
        return result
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
    @State private var editingTargets: Bool
    @State private var inputs: [String: TargetDraft] = [:]
    private let firstTarget: String?
    let metrics: [String: Trend]
    let save: (CardSettings) -> Void

    init(settings: CardSettings, metrics: [String: Trend], editingTarget: String? = nil,
         save: @escaping (CardSettings) -> Void) {
        _draft = State(initialValue: settings)
        _editingTargets = State(initialValue: editingTarget != nil)
        firstTarget = editingTarget
        self.metrics = metrics
        self.save = save
    }

    private var choices: [String] {
        let available = Set(metrics.keys).intersection(CardSettings.supported).union(draft.pins)
        return available.sorted {
            CardSettings.title($0, trend: metrics[$0]) < CardSettings.title($1, trend: metrics[$1])
        }
    }

    private var targetKeys: [String] {
        let order = draft.pins + draft.secondary(choices)
        let available = order.filter { metrics[$0] != nil }
        guard let firstTarget, available.contains(firstTarget) else { return available }
        return [firstTarget] + available.filter { $0 != firstTarget }
    }

    private var invalidKey: String? {
        targetKeys.first { key in
            guard let input = inputs[key], let trend = metrics[key] else { return false }
            return input.error(unit: trend.unit) != nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Customize your overview").font(.title2.bold())
            Picker("Customize", selection: $editingTargets) {
                Text("Cards").tag(false)
                Text("Targets").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if editingTargets {
                        Text("Set a minimum, maximum or range for each card’s displayed average. Choose No target to clear it.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        ForEach(targetKeys, id: \.self) { key in
                            if let trend = metrics[key] {
                                TargetRow(key: key, trend: trend, input: Binding(
                                    get: { inputs[key] ?? TargetDraft(draft.targets[key]) },
                                    set: { inputs[key] = $0 }
                                ))
                            }
                        }
                        if targetKeys.isEmpty { Text("No measures available in this review.") }
                    } else {
                        Text("Choose and arrange the four measures you want to see first.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        cardRows
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            .id(editingTargets)
            Divider()
            if let key = invalidKey {
                Text("Check the \(CardSettings.title(key, trend: metrics[key])) target before saving.")
                    .font(.caption).foregroundStyle(.red)
            }
            ViewThatFits(in: .horizontal) {
                HStack { resetButton.fixedSize(); Spacer(); cancelButton.fixedSize(); saveButton.fixedSize() }
                VStack(alignment: .leading, spacing: 8) {
                    resetButton
                    HStack { Spacer(); cancelButton; saveButton }
                }
            }
        }
        .padding(20)
        .background(Color.surface)
        #if os(macOS)
        .frame(width: 500, height: 520)
        #endif
    }

    private var cardRows: some View {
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
        Button(editingTargets ? "Clear targets" : "Reset cards") {
            if editingTargets {
                inputs = Dictionary(uniqueKeysWithValues: targetKeys.map { ($0, TargetDraft()) })
            } else {
                draft.pins = CardSettings.defaults
            }
        }
    }

    private var cancelButton: some View {
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
    }

    private var saveButton: some View {
        Button("Save") {
            guard let result = draft.applying(inputs, metrics: metrics) else { return }
            save(result)
            dismiss()
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
        .disabled(invalidKey != nil)
    }
}

private struct TargetRow: View {
    let key: String
    let trend: Trend
    @Binding var input: TargetDraft
    @Environment(\.dynamicTypeSize) private var typeSize

    private var title: String { CardSettings.title(key, trend: trend) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ViewThatFits(in: .horizontal) {
                HStack { name.fixedSize(); Spacer(); mode.fixedSize() }
                VStack(alignment: .leading) { name; mode }
            }
            if input.mode != .off {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) :
                                                            AnyLayout(HStackLayout(spacing: 8))
                layout {
                    field(input.mode == .range ? "Minimum" : "Target", value: $input.value)
                    if input.mode == .range {
                        Text("to").font(.callout).foregroundStyle(.secondary)
                        field("Maximum", value: $input.upper)
                    }
                    Text(trend.unitLabel).font(.callout).foregroundStyle(.secondary)
                }
                if trend.unit == "h" {
                    Text("Use hours and minutes (7:30) or decimal hours (7.5).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let message = input.error(unit: trend.unit) {
                    Text(message).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .padding(12)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }

    private var name: some View {
        Label {
            Text(title).font(.headline)
        } icon: {
            let style = MetricStyle.forKey(key)
            Image(systemName: style.icon).foregroundStyle(style.color)
        }
    }

    private var mode: some View {
        Picker("\(title) target", selection: $input.mode) {
            ForEach(TargetMode.allCases, id: \.self) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
    }

    private func field(_ label: String, value: Binding<String>) -> some View {
        TextField(label, text: value)
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel("\(title) \(label), \(trend.unitLabel)")
            #if os(iOS)
            .keyboardType(trend.unit == "h" ? .numbersAndPunctuation : .decimalPad)
            #endif
    }
}
