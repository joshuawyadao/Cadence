import Foundation
import CryptoKit

private final class TestStore: PairingStore {
    var link: SyncLink?
    func load() throws -> SyncLink? { link }
    func save(_ link: SyncLink) throws { self.link = link }
    func remove() throws { link = nil }
}

private actor TestEngine {
    let bundle: URL
    let home: URL
    var loseReceipt = false

    init(bundle: URL, home: URL) {
        self.bundle = bundle
        self.home = home
    }

    func loseNextReceipt() { loseReceipt = true }

    func importWorkouts(on date: String) throws {
        let workspace = home.appending(path: "Workout Bridge/local-data")
        for name in ["manifests", "archive/macrofactor", "inbox/macrofactor"] {
            try FileManager.default.createDirectory(at: workspace.appending(path: name),
                                                    withIntermediateDirectories: true)
        }
        let path = workspace.appending(path: "archive/macrofactor/example.csv")
        let csv = Data(("Date,Workout,Exercise,Set Type,Weight (lb),Reps,RIR,Exercise Base Weight (lb)\n" +
                        "\(date),Synthetic,Squat,Standard Set,100,5,1,45\n").utf8)
        try csv.write(to: path)
        let digest = SHA256.hash(data: csv).map { String(format: "%02x", $0) }.joined()
        let entry: [String: Any] = [
            "kind": "macrofactor", "archive": path.path, "sha256": digest,
            "source_modified_at": "2024-03-30T00:00:00Z",
            "validation": ["first_workout": date, "last_workout": date, "row_count": 1]
        ]
        try JSONSerialization.data(withJSONObject: ["entries": [entry]])
            .write(to: workspace.appending(path: "manifests/example--ingest.json"))
        let response = try HistoryEngine.perform(Data(workspace.path.utf8), bundleRoot: bundle,
                                                 testHome: home, operation: .refresh)
        let result = try JSONDecoder().decode(WorkoutResult.self, from: response)
        precondition(result.changed && result.sets == 1 && result.days == 1 && result.latest == date)
    }

    func exportWorkouts(on date: String) throws {
        let workspace = home.appending(path: "Workout Bridge/local-data")
        let log = home.appending(path: "Workout Log.csv")
        let row = "\(date),Synthetic,Squat,Standard Set,100,5,1,45,\n"
        let hold = "\(date),Synthetic,Hold,Standard Set,,,,,30\n"
        try Data(("Date,Workout,Exercise,Set Type,Weight (lb),Reps,RIR,Exercise Base Weight (lb),Duration\n" +
                  row + hold + row).utf8).write(to: log)
        let request = try JSONEncoder().encode(["workspace": workspace.path, "file": log.path])
        // A paired client cannot turn a HealthKit request into a local file operation.
        let disallowed = try? run(request)
        precondition(disallowed == nil)
        for first in [true, false] {
            let data = try HistoryEngine.perform(request, bundleRoot: bundle, testHome: home, operation: .export)
            let result = try JSONDecoder().decode(WorkoutResult.self, from: data)
            precondition(result.changed == first && result.sets == 3 && result.days == 2)
            precondition(result.exports == 2 && result.exportLatest == date)
        }
    }

    func run(_ body: Data) throws -> Data {
        let result = try HistoryEngine.perform(body, bundleRoot: bundle, testHome: home)
        if !body.isEmpty && loseReceipt {
            loseReceipt = false
            return Data("{}".utf8)
        }
        return result
    }
}

@main
struct CheckPairedSync {
    @MainActor
    static func checkScheduling() async {
        var checks = 0
        var delays: [Duration] = []
        await SyncSchedule.run(check: {
            checks += 1
            return checks > 1
        }, sleep: { interval in
            delays.append(interval)
            if checks == 2 { throw CancellationError() }
        })
        precondition(checks == 2 && delays == [.seconds(30), .seconds(120)])

        var reads = 0
        var completed = 0
        var duringRead: (() -> Void)?
        let queue = HealthUpdateQueue {
            reads += 1
            if reads == 1 { duringRead?() }
        }
        await withCheckedContinuation { (finished: CheckedContinuation<Void, Never>) in
            duringRead = {
                queue.enqueue {
                    precondition(reads == 2 && completed == 2)
                    completed += 1
                    finished.resume()
                }
            }
            queue.enqueue { completed += 1 }
            queue.enqueue { completed += 1 }
        }
        duringRead = nil
        queue.enqueue { completed += 1 }
        queue.stop()
        await Task.yield()
        precondition(reads == 2 && completed == 4)

        var unblock: CheckedContinuation<Void, Never>?
        let stalled = HealthUpdateQueue(timeout: .milliseconds(50)) {
            await withCheckedContinuation { unblock = $0 }
        }
        await withCheckedContinuation { (finished: CheckedContinuation<Void, Never>) in
            stalled.enqueue { finished.resume() }
        }
        precondition(unblock != nil)
        unblock?.resume()
        await Task.yield()
        stalled.stop()
        print("Checked retry intervals, overlapping Health notifications, timeout and disconnect.")
    }

    @MainActor
    static func main() async throws {
        await checkScheduling()
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: temp) }
        let engine = TestEngine(bundle: URL(fileURLWithPath: CommandLine.arguments[1]), home: temp)
        let progress = temp.appending(path: "progress")
        let store = TestStore()
        let first = MacSync(store: store) { try await engine.run($0) }
        await first.restore()
        precondition(!first.ready && first.invitation == nil)
        await first.beginPairing()
        guard let original = first.invitation else { fatalError("Test Mac could not start pairing") }
        let invitation = try SyncInvitation(code: original.code)
        precondition((try? SyncInvitation(code: original.code + "|extra")) == nil)
        precondition((try? SyncInvitation(code: "saturday1|invalid")) == nil)
        let trusted = try await invitation.enroll()
        precondition(first.ready && first.paired && first.invitation == nil)
        precondition(store.link == trusted && trusted.key != original.bootstrap.key)
        precondition(!invitation.code.contains(trusted.key.base64EncodedString()))
        do {
            _ = try await invitation.bootstrap.request(JSONEncoder().encode(SyncLink()), timeout: 2)
            fatalError("An invitation enrolled a second device")
        } catch {}
        precondition(store.link == trusted)

        let sampleID = UUID()
        let day = Day.iso.string(from: Day.adding(-8, to: Date()))
        func record(_ value: Double) -> HealthSample {
            HealthSample(id: sampleID, metric: "steps", source: "Synthetic Watch",
                         start: day + "T08:00:00Z", end: day + "T08:20:00Z",
                         zone: "UTC", unit: "count", value: value)
        }
        let phone = HealthSync()
        let initial = try await phone.update(trusted, journalURL: progress) { anchors, _ in
            precondition(anchors.isEmpty)
            return HealthChanges(samples: [record(300)], deleted: [], anchors: ["steps": Data([1])])
        }
        precondition(initial.periods[1].metrics["steps"]?.recent.average == 300)
        let revision = try await trusted.revision()
        precondition(revision != "-")
        first.stopListening()
        let cached = try HealthSync.cachedReview(in: temp)
        precondition(cached.periods[1].metrics["steps"]?.recent.average == 300)
        precondition(cached.calendarReviews?.count == 4)
        precondition(cached.calendarReviews?.allSatisfy {
            $0.metrics["steps"]?.overall.average == 300 && $0.training.isEmpty
        } == true)
        let persisted = try Data(contentsOf: temp.appending(path: "latest"))
        precondition(!String(decoding: persisted, as: UTF8.self).contains(sampleID.uuidString))
        print("Paired once, rejected reuse and restored the offline review.")

        let restarted = MacSync(store: store) { try await engine.run($0) }
        await restarted.restore()
        precondition(restarted.ready && restarted.invitation == nil)
        let resumed = HealthSync()
        _ = try await resumed.update(trusted, journalURL: progress) { anchors, _ in
            precondition(anchors["steps"] == Data([1]))
            return HealthChanges(samples: [], deleted: [], anchors: anchors)
        }
        let unchanged = try await trusted.revision()
        precondition(unchanged == revision && restarted.lastSync != nil)
        await engine.loseNextReceipt()
        do {
            _ = try await resumed.update(trusted, journalURL: progress) { _, _ in
                HealthChanges(samples: [record(450)], deleted: [], anchors: ["steps": Data([2])])
            }
            fatalError("Invalid receipt replaced the cached review")
        } catch is DecodingError {}
        let safe = try Data(contentsOf: temp.appending(path: "latest"))
        precondition(safe == persisted)
        let recovered = try await resumed.update(trusted, journalURL: progress) { anchors, _ in
            precondition(anchors["steps"] == Data([2]))
            return HealthChanges(samples: [], deleted: [], anchors: anchors)
        }
        precondition(recovered.periods[1].metrics["steps"]?.recent.average == 450)
        print("Reconnected without a code, kept an unchanged revision and recovered a lost receipt.")
        let beforeWorkouts = try await trusted.revision()
        try await engine.importWorkouts(on: day)
        let refreshed = try await resumed.update(trusted, journalURL: progress) { anchors, _ in
            precondition(anchors["steps"] == Data([2]))
            return HealthChanges(samples: [], deleted: [], anchors: anchors)
        }
        let afterWorkouts = try await trusted.revision()
        let offline = try HealthSync.cachedReview(in: temp)
        precondition(beforeWorkouts == afterWorkouts)
        precondition(refreshed.periods[1].metrics["steps"]?.recent.average == 450)
        precondition(refreshed.periods[1].training.reduce(0, +) == 1)
        precondition(offline.periods[1].training == refreshed.periods[1].training)
        precondition(recovered.sources?.workouts.latest == nil)
        precondition(refreshed.sources?.workouts.latest == Day.iso.date(from: day))
        precondition(refreshed.sources?.workouts.imported != nil)
        precondition(offline.sources?.workouts == refreshed.sources?.workouts)
        precondition(offline.sources?.apple == recovered.sources?.apple)
        precondition(offline.calendarReviews?.count == 4)
        precondition(offline.calendarReviews?.allSatisfy {
            $0.training == [Day.iso.date(from: day)!] && $0.metrics["steps"]?.overall.average == 450
        } == true)
        print("Imported a verified Bridge archive and delivered it to the offline phone cache without new Health data.")
        try await engine.exportWorkouts(on: Day.iso.string(from: Day.adding(-7, to: Date())))
        let exported = try await resumed.update(trusted, journalURL: progress) { anchors, _ in
            precondition(anchors["steps"] == Data([2]))
            return HealthChanges(samples: [], deleted: [], anchors: anchors)
        }
        let afterExport = try await trusted.revision()
        let offlineExport = try HealthSync.cachedReview(in: temp)
        precondition(afterWorkouts == afterExport)
        precondition(exported.periods[1].training.reduce(0, +) == 2)
        precondition(offlineExport.periods[1].training == exported.periods[1].training)
        print("A local export reached the paired review once. Remote file requests were rejected.")
        restarted.disconnect()
        precondition(!restarted.ready && store.link == nil)
        do {
            _ = try await trusted.request(Data(), timeout: 2)
            fatalError("Revoked device still has access.")
        } catch {}
        print("Revoked device can no longer read the Mac revision.")
    }
}
