#if os(iOS)
import Foundation
import HealthKit

/// Reads selected HealthKit changes. Callers commit returned anchors only after the Mac
/// acknowledges the complete batch and the refreshed review has been validated.
struct HealthKitReader {
    private let store = HKHealthStore()
    private let pageSize = 500
    private let maximumChanges = 200_000

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private struct Measure {
        let metric: String
        let type: HKSampleType
        let unit: HKUnit?
        let outputUnit: String
    }

    private var measures: [Measure] {
        [
            Measure(metric: "weight", type: HKObjectType.quantityType(forIdentifier: .bodyMass)!,
                    unit: .pound(), outputUnit: "lb"),
            Measure(metric: "steps", type: HKObjectType.quantityType(forIdentifier: .stepCount)!,
                    unit: .count(), outputUnit: "count"),
            Measure(metric: "resting_hr", type: HKObjectType.quantityType(forIdentifier: .restingHeartRate)!,
                    unit: HKUnit.count().unitDivided(by: .minute()), outputUnit: "bpm"),
            Measure(metric: "sleep", type: HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!,
                    unit: nil, outputUnit: "h")
        ]
    }

    var observedTypes: [HKSampleType] { measures.map { $0.type } }

    func authorize() async throws {
        guard Self.isAvailable else { throw ReaderError.unavailable }
        let types = Set(observedTypes.map { $0 as HKObjectType })
        // HealthKit intentionally does not reveal which read permissions were denied.
        // Empty results remain unknown and are never reported as authorization success.
        try await store.requestAuthorization(toShare: [], read: types)
    }

    func read(from anchors: [String: Data], since: Date,
              requestAccess: Bool = true) async throws -> HealthChanges {
        guard Self.isAvailable else { throw ReaderError.unavailable }
        if requestAccess { try await authorize() }
        var samples: [HealthSample] = []
        var deleted: [HealthDeletion] = []
        var nextAnchors: [String: Data] = [:]
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        for measure in measures {
            let previous = try anchors[measure.metric].map(Self.decodeAnchor)
            var cursor = previous
            var usable = false
            let predicate = HKQuery.predicateForSamples(
                withStart: since, end: nil,
                options: measure.metric == "sleep" ? .strictEndDate : .strictStartDate)
            while true {
                let page = try await query(measure.type, predicate: predicate, anchor: cursor)
                if samples.count + deleted.count + page.samples.count + page.deleted.count > maximumChanges {
                    throw ReaderError.tooManyChanges
                }
                for sample in page.samples {
                    if let value = convert(sample, measure: measure, formatter: formatter) {
                        samples.append(value)
                        usable = true
                    }
                }
                for removal in page.deleted {
                    deleted.append(HealthDeletion(id: removal.uuid, metric: measure.metric))
                    usable = true
                }
                if page.samples.isEmpty && page.deleted.isEmpty { break }
                guard let anchor = page.anchor else { throw ReaderError.missingAnchor }
                if let cursor, try Self.encodeAnchor(anchor) == Self.encodeAnchor(cursor) {
                    throw ReaderError.stalledAnchor
                }
                cursor = anchor
            }
            if usable, let cursor {
                nextAnchors[measure.metric] = try Self.encodeAnchor(cursor)
            } else if let old = anchors[measure.metric] {
                nextAnchors[measure.metric] = old
            }
        }
        let removed = Set(deleted.map { ChangeKey(metric: $0.metric, id: $0.id) })
        let retained = samples.filter { !removed.contains(ChangeKey(metric: $0.metric, id: $0.id)) }
        let uniqueDeletions = Dictionary(deleted.map { (ChangeKey(metric: $0.metric, id: $0.id), $0) },
                                         uniquingKeysWith: { first, _ in first })
        return HealthChanges(samples: retained, deleted: Array(uniqueDeletions.values),
                             anchors: nextAnchors)
    }

    private struct ChangeKey: Hashable {
        let metric: String
        let id: UUID
    }

    private func query(_ type: HKSampleType, predicate: NSPredicate?, anchor: HKQueryAnchor?) async throws
        -> (samples: [HKSample], deleted: [HKDeletedObject], anchor: HKQueryAnchor?) {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKAnchoredObjectQuery(type: type, predicate: predicate, anchor: anchor,
                                              limit: pageSize) { _, found, removed, next, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: (found ?? [], removed ?? [], next)) }
            }
            store.execute(query)
        }
    }

    private func convert(_ sample: HKSample, measure: Measure,
                         formatter: ISO8601DateFormatter) -> HealthSample? {
        let value: Double
        if let quantity = sample as? HKQuantitySample, let unit = measure.unit {
            value = quantity.quantity.doubleValue(for: unit)
        } else if let category = sample as? HKCategorySample, measure.metric == "sleep" {
            guard [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                   HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                   HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                   HKCategoryValueSleepAnalysis.asleepREM.rawValue].contains(category.value) else {
                return nil
            }
            value = category.endDate.timeIntervalSince(category.startDate) / 3600
        } else { return nil }
        guard value.isFinite, value >= 0, sample.endDate >= sample.startDate else { return nil }
        let zoneName = sample.metadata?[HKMetadataKeyTimeZone] as? String
        let zone = zoneName.flatMap(TimeZone.init(identifier:)) ?? .current
        let source = sample.sourceRevision.source.name
        formatter.timeZone = zone
        return HealthSample(id: sample.uuid, metric: measure.metric, source: source,
                            start: formatter.string(from: sample.startDate),
                            end: formatter.string(from: sample.endDate),
                            zone: zone.identifier, unit: measure.outputUnit, value: value)
    }

    private static func decodeAnchor(_ data: Data) throws -> HKQueryAnchor {
        guard let anchor = try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data) else {
            throw ReaderError.invalidAnchor
        }
        return anchor
    }

    private static func encodeAnchor(_ anchor: HKQueryAnchor) throws -> Data {
        try NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
    }

    enum ReaderError: Error {
        case unavailable, invalidAnchor, missingAnchor, stalledAnchor, tooManyChanges
    }
}
#endif
