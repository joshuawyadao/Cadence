import Foundation

@main
struct CheckHealthSync {
    static func main() async throws {
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let original = UUID()
        let session = HealthSync()
        let pin = Data(repeating: 0, count: 32).base64EncodedString()
        let valid = "saturday1|192.168.1.7|51234|\(pin)|\(pin)|-"
        for bad in ["8.8.8.8", "172.32.0.1", "192.168.1.7/path", "10.0.0.01", "example.com"] {
            precondition((try? HealthPairing(valid.replacingOccurrences(of: "192.168.1.7", with: bad))) == nil)
        }
        for bad in [valid + "extra", valid.replacingOccurrences(of: pin, with: "a"),
                    valid.replacingOccurrences(of: "51234", with: "0")] {
            precondition((try? HealthPairing(bad)) == nil)
        }
        let start = try HealthPairing(valid)
        do {
            _ = try await session.update(start, journalURL: file) { _, _ in
                HealthChanges(samples: [], deleted: [], anchors: [:])
            }
            fatalError("An empty first read should not sync.")
        } catch HealthSyncError.noReadings {}
        precondition(!FileManager.default.fileExists(atPath: file.path))

        func readJournal() throws -> HealthJournal {
            try JSONDecoder().decode(HealthJournal.self, from: Data(contentsOf: file))
        }
        func changes(_ index: Int, anchors: [String: Data]) -> HealthChanges {
            let expected = index == 0 ? nil : Data([UInt8(index)])
            precondition(anchors["steps"] == expected)
            let sample = HealthSample(id: original, metric: "steps", source: "Test iPhone",
                                      start: "2024-03-30T08:00:00-07:00", end: "2024-03-30T08:10:00-07:00",
                                      zone: "America/Los_Angeles", unit: "count", value: index == 0 ? 240 : 310)
            return HealthChanges(samples: index == 2 ? [] : [sample],
                                 deleted: index == 2 ? [HealthDeletion(id: original, metric: "steps")] : [],
                                 anchors: ["steps": Data([UInt8(index + 1)])])
        }

        for index in 0...2 {
            guard let text = readLine() else { fatalError("Missing test receiver") }
            let pairing = try HealthPairing(text)
            if index == 0 {
                var wrong = text.components(separatedBy: "|")
                wrong[3] = pin
                let untrusted = try HealthPairing(wrong.joined(separator: "|"))
                do {
                    _ = try await untrusted.send(Data("{}".utf8)) {
                        fatalError("Saved progress for an untrusted peer.")
                    }
                    fatalError("Accepted a different certificate.")
                } catch is URLError {}
            }
            do {
                let snapshot = try await session.update(pairing, journalURL: file) { anchors, _ in
                    changes(index, anchors: anchors)
                }
                let trend = snapshot.periods[1].metrics["steps"]
                let journal = try readJournal()
                precondition(journal.pending == nil && journal.confirmed.revision != pairing.revision)
                precondition((try? journal.cursor(for: UUID().uuidString)) == nil)
                if index == 0 {
                    precondition(trend?.recent.average == 240 && trend?.source == "Apple Health (HealthKit) · iPhone")
                } else {
                    precondition(index == 2 && trend == nil)
                }
            } catch is DecodingError where index == 1 {
                let journal = try readJournal()
                precondition(journal.confirmed.revision == pairing.revision)
                precondition(journal.pending?.anchors["steps"] == Data([2]))
            }
            let contents = try String(contentsOf: file, encoding: .utf8)
            precondition(!contents.contains("Test iPhone") && !contents.contains(original.uuidString))
            precondition(!contents.contains(text.components(separatedBy: "|")[4]))
        }
        print("Validated pairing, TLS pin rejection, create, lost receipt, correction recovery and deletion.")
    }
}
