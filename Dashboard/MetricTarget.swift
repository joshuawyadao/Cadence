import Foundation

enum TargetMode: String, Codable, CaseIterable {
    case off, atLeast, atMost, range

    var title: String {
        switch self {
        case .off: "No target"
        case .atLeast: "At least"
        case .atMost: "At most"
        case .range: "Range"
        }
    }
}

struct MetricTarget: Codable, Equatable {
    let mode: TargetMode
    let value: Double
    let upper: Double?
    let unit: String

    init(mode: TargetMode, value: Double, upper: Double? = nil, unit: String) {
        self.mode = mode
        self.value = value
        self.upper = upper
        self.unit = unit
    }

    var isValid: Bool {
        guard mode != .off, Self.valid(value, unit: unit) else { return false }
        if mode == .range {
            return upper.map { $0 > value && Self.valid($0, unit: unit) } ?? false
        }
        return upper == nil
    }

    var label: String {
        guard isValid else { return "No target" }
        let lower = Self.text(value, unit: unit)
        let suffix = unit == "count" ? "steps" : unit
        switch mode {
        case .atLeast: return "≥ \(lower) \(suffix)"
        case .atMost: return "≤ \(lower) \(suffix)"
        case .range:
            guard let upper else { return "No target" }
            return "\(lower)–\(Self.text(upper, unit: unit)) \(suffix)"
        case .off: return "No target"
        }
    }

    static func valid(_ amount: Double, unit: String) -> Bool {
        guard amount.isFinite, amount >= 0 else { return false }
        switch unit {
        case "count":
            return amount >= 1 && amount <= 100_000 && amount.rounded() == amount
        case "%":
            guard amount <= 100 else { return false }
        case "h":
            guard amount <= 24 else { return false }
        default: break
        }
        // Reject more precision than the card displays, allowing for floating point noise.
        let scaled = amount * Trend.displayScale(for: unit)
        return scaled.isFinite && scaled < 1e15 && abs(scaled - scaled.rounded()) <= scaled.ulp * 2
    }

    static func text(_ amount: Double, unit: String) -> String {
        if unit == "h" {
            let minutes = Int((amount * 60).rounded())
            return String(format: "%d:%02d", minutes / 60, minutes % 60)
        }
        return amount.display(Trend.precision(for: unit))
    }

    static func editableText(_ amount: Double, unit: String) -> String {
        if unit == "h" { return text(amount, unit: unit) }
        return amount.formatted(.number.grouping(.never)
            .precision(.fractionLength(0...Trend.precision(for: unit))))
    }
}

enum TargetStatus: Equatable {
    case unset, met, below, above, limited
}

extension Trend {
    static func precision(for unit: String) -> Int {
        switch unit {
        case "count", "kcal": return 0
        case "lb", "mi", "h": return 2
        default: return 1
        }
    }

    static func displayScale(for unit: String) -> Double {
        unit == "h" ? 60 : pow(10, Double(precision(for: unit)))
    }

    func displayValue(_ value: Double) -> Double {
        let scale = Self.displayScale(for: unit)
        return (value * scale).rounded() / scale
    }

    func targetStatus(_ target: MetricTarget?, period: ReviewPeriod) -> TargetStatus {
        guard let target, target.isValid else { return .unset }
        guard target.unit == unit, period.partial != true, !weeks.isEmpty,
              let final = weeks.last, final.average != nil else { return .limited }
        let displayed = compare ? recent : final
        let weekCount = compare ? max(period.half, 1) : 1
        guard displayed.days >= 5 * weekCount,
              let value = displayed.average, value.isFinite else { return .limited }
        let visible = displayValue(value)
        switch target.mode {
        case .atLeast: return visible >= displayValue(target.value) ? .met : .below
        case .atMost: return visible <= displayValue(target.value) ? .met : .above
        case .range:
            guard let upper = target.upper else { return .unset }
            if visible < displayValue(target.value) { return .below }
            if visible > displayValue(upper) { return .above }
            return .met
        case .off: return .unset
        }
    }
}

struct TargetDraft {
    var mode: TargetMode
    var value: String
    var upper: String

    init(_ target: MetricTarget? = nil) {
        mode = target?.mode ?? .off
        value = target.map { MetricTarget.editableText($0.value, unit: $0.unit) } ?? ""
        upper = target.flatMap { goal in
            goal.upper.map { MetricTarget.editableText($0, unit: goal.unit) }
        } ?? ""
    }

    func target(unit: String) -> MetricTarget? {
        guard mode != .off, let lower = Self.parse(value, unit: unit) else { return nil }
        let high = mode == .range ? Self.parse(upper, unit: unit) : nil
        let candidate = MetricTarget(mode: mode, value: lower, upper: high, unit: unit)
        return candidate.isValid ? candidate : nil
    }

    func error(unit: String) -> String? {
        guard mode != .off else { return nil }
        guard let lower = Self.parse(value, unit: unit),
              MetricTarget.valid(lower, unit: unit) else {
            switch unit {
            case "h": return "Enter a duration from 0:00 to 24:00 in whole minutes."
            case "count": return "Enter a whole number from 1 to 100,000 steps."
            case "%": return "Enter 0 to 100 with up to one decimal place."
            case "kcal": return "Enter a whole number of calories, zero or more."
            case "mi", "lb": return "Enter zero or more with up to two decimal places."
            default: return "Enter zero or more with up to one decimal place."
            }
        }
        if mode == .range {
            guard let high = Self.parse(upper, unit: unit),
                  MetricTarget.valid(high, unit: unit), high > lower else {
                return "Enter an upper value greater than the lower value."
            }
        }
        return nil
    }

    private static func parse(_ input: String, unit: String) -> Double? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if unit == "h" && text.contains(":") {
            let parts = text.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, parts[1].count == 2,
                  parts.allSatisfy({ $0.allSatisfy(\.isNumber) }),
                  let hours = Int(parts[0]), let minutes = Int(parts[1]),
                  minutes < 60 else { return nil }
            return (Double(hours) * 60 + Double(minutes)) / 60
        }
        // Accept grouped whole step counts only when the separators are in the right places.
        if unit == "count", let separator = Locale.current.groupingSeparator,
           !separator.isEmpty, text.contains(separator) {
            let groups = text.components(separatedBy: separator)
            guard groups.count == 2, (1...3).contains(groups[0].count), groups[1].count == 3,
                  groups.joined().allSatisfy(\.isNumber) else { return nil }
            return Double(groups.joined())
        }
        let decimal = Locale.current.decimalSeparator ?? "."
        let normalized = decimal == "." ? text : text.replacingOccurrences(of: decimal, with: ".")
        let parts = normalized.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), !parts[0].isEmpty,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let amount = Double(normalized) else { return nil }
        return amount
    }
}
