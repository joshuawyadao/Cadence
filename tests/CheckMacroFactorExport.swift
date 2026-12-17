import Foundation

@main
struct MacroFactorExportTests {
    static func checkWorkoutsOnMac() throws {
        typealias C = MacroFactorExport.Control
        typealias Step = MacroFactorExport.Step
        func check(_ controls: [C], _ expected: Step, startingAt stage: MacroFactorExport.Stage = .more) throws {
            let actual = try MacroFactorExport.navigation(controls, startingAt: stage)
            precondition(actual == expected, "Unexpected navigation action: \(actual)")
        }
        let more = C("More", role: "AXStaticText")
        let data = C("Data Export", role: "AXStaticText")
        let tab = "Granular Export\nTab 2 of 2"
        let granular = C(tab, role: "AXGenericElement", selected: true)
        let workout = C("Export Workout Log", role: "AXStaticText")
        let other = [C("Export Food Log"), C("Workout Log Notes"), C("Export")]
        try check([C("Dashboard"), C("", role: "AXGenericElement")], .wait)
        try check([more], .scroll(.dataExport))
        try check([more, data], .press(.dataExport, 1))
        try check([more, C("Data Export", pressable: false)], .scroll(.dataExport))
        try check([data, C(tab), C("Export")], .press(.granularExport, 1))
        try check([data, C("Granular Export\nTab 2 of 3")], .wait)
        try check([data, granular, C("Export Workout Log", visible: false)] + other, .scroll(.workoutLog))
        try check([data, granular] + other + [workout], .press(.export, 5))
        try check([data, granular, workout], .press(.export, 2), startingAt: .workoutLog)
        try check([data, granular] + other, .scroll(.workoutLog))
        try check([C("Export Workout Log", role: "AXStaticText")], .wait)
        try check([C("More", role: "AXButton")], .press(.more, 0))
        do {
            _ = try MacroFactorExport.navigation([data, granular, workout, workout], startingAt: .more)
            preconditionFailure("Ambiguous workout export must stop")
        } catch is MacroFactorExport.ExportError {}
        assert(MacroFactorExport.readySave([C("Export ready"), C("Save"), C("Share")]) == 1)
        assert(MacroFactorExport.readySave([C("Save"), C("Share")]) == nil)
        assert(MacroFactorExport.readySave([C("Export ready"), C("Save"), C("Save")]) == nil)
        assert(MacroFactorExport.readySave([C("Export ready"), C("Save", visible: false)]) == nil)
        assert(MacroFactorExport.isGoField(role: "AXTextField", prompt: nil, goCount: 0,
                                           sheetID: "GoToWindow", fieldID: "PathTextField"))
        assert(!MacroFactorExport.isGoField(role: "AXTextField", prompt: nil, goCount: 0,
                                            sheetID: "save-panel", fieldID: "PathTextField"))
    }

    static func main() throws {
        try checkWorkoutsOnMac()
        assert(MacroFactorExport.bundleID == "com.sbs.train")
        let stages = MacroFactorExport.Stage.allCases
        assert(stages.count == 5)
        for stage in stages {
            for label in stage.labels {
                assert(MacroFactorExport.uniqueMatch(["Other", label], for: stage) == 1)
                assert(MacroFactorExport.uniqueMatch([label, label], for: stage) == nil)
            }
            assert(MacroFactorExport.uniqueMatch(["Other"], for: stage) == nil)
        }
        assert(MacroFactorExport.Stage.workoutLog.labels.contains("Workout Log"))
        assert(MacroFactorExport.Stage.workoutLog.labels.contains("Exercise Log"))
        let resumed = try MacroFactorExport.nextStage(["More", "Granular Export", "Export Workout Log"], startingAt: .more)
        assert(resumed?.0 == .export && resumed?.1 == 2)
        let heading = try MacroFactorExport.nextStage(["Workout Log", "Export Workout Log"], startingAt: .workoutLog)
        assert(heading?.0 == .export && heading?.1 == 1)
        let picker = ["Workout Log", "Food Log", "Export"]
        let select = try MacroFactorExport.granularAction(names: picker, choices: [0: false, 1: false], canSelect: true)
        assert(select?.0 == .workoutLog && select?.1 == 0)
        let confirmed = try MacroFactorExport.granularAction(names: picker, choices: [0: true, 1: false], canSelect: false)
        assert(confirmed?.0 == .export && confirmed?.1 == 2)
        let changed = try MacroFactorExport.granularAction(names: picker, choices: [0: false], canSelect: false)
        assert(changed == nil)
        for choices in [[0: true, 1: true], [1: true], [:]] {
            do {
                _ = try MacroFactorExport.granularAction(names: picker, choices: choices, canSelect: true)
                assertionFailure("Never accept a mixed or unverified export")
            } catch is MacroFactorExport.ExportError {}
        }
        let unexpected = try MacroFactorExport.nextStage(["More", "Export", "Export Food Log"], startingAt: .workoutLog)
        assert(unexpected == nil)
        do {
            _ = try MacroFactorExport.nextStage(["More", "Export Workout Log", "Export Exercise Log"], startingAt: .more)
            assertionFailure("Ambiguous export actions must stop navigation")
        } catch is MacroFactorExport.ExportError {}
        assert(MacroFactorExport.isGoField(role: "AXTextField", prompt: nil, goCount: 1))
        assert(MacroFactorExport.isGoField(role: "AXComboBox", prompt: "Go to Folder", goCount: 0))
        assert(!MacroFactorExport.isGoField(role: "AXTextField", prompt: "Save As:", goCount: 0))
        assert(!MacroFactorExport.isGoField(role: "AXTextField", prompt: "Go to Folder", goCount: 2))
        assert(!MacroFactorExport.isGoField(role: "AXButton", prompt: "Go to Folder", goCount: 1))
        assert(MacroFactorExport.canConfirmSave(buttons: ["Cancel", "Save"], folders: ["staging"], target: "staging"))
        assert(!MacroFactorExport.canConfirmSave(buttons: ["Save", "Save"], folders: ["staging"], target: "staging"))
        assert(!MacroFactorExport.canConfirmSave(buttons: ["Save"], folders: ["Downloads"], target: "staging"))
        assert(!MacroFactorExport.canConfirmSave(buttons: ["Save"], folders: ["staging", "staging"], target: "staging"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("existing".utf8).write(to: folder.appendingPathComponent("existing.txt"))
        do {
            _ = try MacroFactorExport().export(to: folder)
            assertionFailure("Export must refuse an occupied staging folder")
        } catch let error as MacroFactorExport.ExportError {
            assert(error.localizedDescription.contains("empty export folder"))
        }
        let exportFolder = folder.appendingPathComponent("stage")
        try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: false)
        let none = try MacroFactorExport.candidateExportFile(in: exportFolder)
        assert(none == nil)
        let linked = exportFolder.appendingPathComponent("workout.csv")
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: folder.appendingPathComponent("existing.txt"))
        do {
            _ = try MacroFactorExport.candidateExportFile(in: exportFolder)
            assertionFailure("Symbolic link must stop export")
        } catch is MacroFactorExport.ExportError {}
        try FileManager.default.removeItem(at: linked)
        try Data().write(to: linked)
        let empty = try MacroFactorExport.candidateExportFile(in: exportFolder)
        assert(empty == nil)
        try Data("x".utf8).write(to: linked)
        let candidate = try MacroFactorExport.candidateExportFile(in: exportFolder)
        assert(candidate?.lastPathComponent == linked.lastPathComponent)
        try Data("x".utf8).write(to: exportFolder.appendingPathComponent("second.csv"))
        do {
            _ = try MacroFactorExport.candidateExportFile(in: exportFolder)
            assertionFailure("Multiple files must stop export")
        } catch is MacroFactorExport.ExportError {}
        print("MacroFactor export guard tests passed")
    }
}
