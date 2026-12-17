#if os(macOS)
import AppKit
import ApplicationServices
import Foundation
import Darwin

// Adapted from MacroFactor Workout Bridge's Workout Sync (MIT, see cadence/_bridge/LICENSE).
protocol WorkoutLogSource: Sendable {
    func export(to directory: URL) throws -> URL
}

struct ExportFailure: LocalizedError, Sendable {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct MacroFactorExport: WorkoutLogSource {
    static let bundleID = "com.sbs.train"

    enum ExportError: LocalizedError {
        case unavailable(String)

        var errorDescription: String? {
            switch self {
            case .unavailable(let stage):
                return "MacroFactor stopped at \(stage). Save the workout log manually and add it in Workout Bridge."
            }
        }
    }

    // An exact, unique match is required at every stage. These names are based on
    // MacroFactor's documented export flow and need a signed-in field check.
    enum Stage: Int, CaseIterable {
        case more, dataExport, granularExport, workoutLog, export

        var labels: Set<String> {
            switch self {
            case .more: return ["More"]
            case .dataExport: return ["Data Export"]
            case .granularExport: return ["Granular Export"]
            case .workoutLog: return ["Workout Log", "Exercise Log"]
            case .export: return ["Export Workout Log", "Export Exercise Log"]
            }
        }

        var description: String {
            switch self {
            case .more: return "More"
            case .dataExport: return "Data Export"
            case .granularExport: return "Granular Export"
            case .workoutLog: return "Workout Log"
            case .export: return "Export Workout Log"
            }
        }
    }

    static func uniqueMatch(_ names: [String], for stage: Stage) -> Int? {
        let matches = names.indices.filter { stage.labels.contains(names[$0]) }
        return matches.count == 1 ? matches[0] : nil
    }

    // A previous sync may have left the app on its export screen. Some versions
    // expose Workout Log as a heading with only Export Workout Log actionable.
    static func nextStage(_ names: [String], startingAt first: Stage) throws -> (Stage, Int)? {
        for stage in Stage.allCases.reversed() where stage.rawValue >= first.rawValue {
            if stage == .workoutLog && first != .workoutLog { continue }
            if let index = uniqueMatch(names, for: stage) { return (stage, index) }
            if names.contains(where: stage.labels.contains) {
                throw ExportError.unavailable("ambiguous \(stage.description) controls")
            }
        }
        return nil
    }

    // Some versions label the final button simply “Export”. Only accept that
    // form when the granular picker exposes exactly one checked workout log.
    static func granularAction(names: [String], choices: [Int: Bool], canSelect: Bool) throws -> (Stage, Int)? {
        let exports = names.indices.filter { names[$0] == "Export" }
        guard !exports.isEmpty else { return nil }
        guard exports.count == 1, let index = uniqueMatch(names, for: .workoutLog),
              let selected = choices[index],
              !choices.contains(where: { $0.key != index && $0.value }) else {
            throw ExportError.unavailable("the workout-only selection in Granular Export")
        }
        if selected { return (.export, exports[0]) }
        return canSelect ? (.workoutLog, index) : nil
    }

    static func isGoField(role: String?, prompt: String?, goCount: Int) -> Bool {
        guard role == kAXTextFieldRole || role == kAXComboBoxRole else { return false }
        if goCount == 1 { return true }
        return goCount == 0 && ["Go to Folder", "Go to the folder:", "Go to the folder"].contains(prompt ?? "")
    }

    static func canConfirmSave(buttons: [String], folders: [String], target: String) -> Bool {
        buttons.filter { $0 == "Save" }.count == 1 && folders.filter { $0 == target }.count == 1
    }

    func export(to directory: URL) throws -> URL {
        let manager = FileManager.default
        let target = directory.standardizedFileURL
        var isDirectory: ObjCBool = false
        guard target.isFileURL,
              manager.fileExists(atPath: target.path, isDirectory: &isDirectory),
              isDirectory.boolValue,
              !((try target.resourceValues(forKeys: [.isSymbolicLinkKey])).isSymbolicLink ?? false),
              (try manager.contentsOfDirectory(atPath: target.path)).isEmpty else {
            throw ExportError.unavailable("the empty export folder")
        }
        guard AXIsProcessTrusted() else { throw ExportError.unavailable("Accessibility permission") }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
        let startup = Date().addingTimeInterval(8)
        while apps.count == 1, !apps[0].isActive, Date() < startup {
            Thread.sleep(forTimeInterval: 0.15)
        }
        guard apps.count == 1, apps[0].isActive,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == apps[0].processIdentifier else {
            throw ExportError.unavailable("the foreground MacroFactor Workouts app")
        }
        let pid = apps[0].processIdentifier
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        var pending: Stage? = .more
        while let stage = pending {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                throw ExportError.unavailable("foreground app changed")
            }
            let deadline = Date().addingTimeInterval(6)
            var match: (Stage, AXUIElement)?
            var nextScroll = Date().addingTimeInterval(1.2)
            var scrolls = 0
            while Date() < deadline {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                    throw ExportError.unavailable("foreground app changed")
                }
                guard let focused = focusedWindow(of: app) else {
                    Thread.sleep(forTimeInterval: 0.15)
                    continue
                }
                let controls = actionableElements(in: focused)
                let names = controls.map { accessibleName($0) ?? "" }
                let action: (Stage, Int)?
                // On a repeat run the app may still show the granular picker.
                let pickerVisible = names.contains("Export") && names.contains(where: Stage.workoutLog.labels.contains)
                if pickerVisible, !names.contains(where: Stage.export.labels.contains),
                   stage == .workoutLog || stage == .export || allElements(in: focused).contains(where: {
                       stringAttribute(kAXRoleAttribute, of: $0) == kAXStaticTextRole &&
                       (accessibleName($0) ?? stringAttribute(kAXValueAttribute, of: $0)) == "Granular Export"
                   }) {
                    var choices: [Int: Bool] = [:]
                    for (index, control) in controls.enumerated() {
                        let role = stringAttribute(kAXRoleAttribute, of: control)
                        if role == kAXCheckBoxRole || role == kAXRadioButtonRole {
                            guard let number = attribute(kAXValueAttribute, of: control) as? NSNumber,
                                  number == 0 || number == 1 else {
                                throw ExportError.unavailable("an unreadable export selection")
                            }
                            choices[index] = number.boolValue
                        }
                    }
                    action = try Self.granularAction(names: names, choices: choices, canSelect: stage != .export)
                } else {
                    action = try Self.nextStage(names, startingAt: stage)
                }
                if let (matched, index) = action {
                    match = (matched, controls[index])
                    break
                }
                if (stage == .workoutLog || stage == .dataExport), scrolls < 4, Date() >= nextScroll {
                    let scrollAreas = allElements(in: focused).filter {
                        stringAttribute(kAXRoleAttribute, of: $0) == kAXScrollAreaRole
                    }
                    if scrollAreas.count == 1, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                        _ = AXUIElementPerformAction(scrollAreas[0], "AXScrollDownByPage" as CFString)
                    }
                    scrolls += 1
                    nextScroll = Date().addingTimeInterval(0.8)
                }
                Thread.sleep(forTimeInterval: 0.15)
            }
            guard let (matched, control) = match, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  AXUIElementPerformAction(control, kAXPressAction as CFString) == .success else {
                throw ExportError.unavailable(stage.description)
            }
            pending = Stage(rawValue: matched.rawValue + 1)
            Thread.sleep(forTimeInterval: 0.3)
        }
        if (try manager.contentsOfDirectory(atPath: target.path)).isEmpty {
            try saveFromPanel(app: app, pid: pid, directory: target)
        }
        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline {
            if let file = try Self.candidateExportFile(in: target) {
                let first = try Self.regularFileStat(file)
                Thread.sleep(forTimeInterval: 0.5)
                let second = try Self.regularFileStat(file)
                if first.st_dev == second.st_dev && first.st_ino == second.st_ino &&
                    first.st_size == second.st_size && first.st_mtimespec.tv_sec == second.st_mtimespec.tv_sec &&
                    first.st_mtimespec.tv_nsec == second.st_mtimespec.tv_nsec,
                    try Self.candidateExportFile(in: target)?.lastPathComponent == file.lastPathComponent {
                    return file
                }
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        throw ExportError.unavailable("the export destination or save dialog")
    }

    static func candidateExportFile(in directory: URL) throws -> URL? {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                                 options: [.skipsHiddenFiles])
        guard files.count <= 1 else { throw ExportError.unavailable("multiple exported files") }
        guard let file = files.first else { return nil }
        guard ["csv", "xlsx"].contains(file.pathExtension.lowercased()) else {
            throw ExportError.unavailable("unexpected export file")
        }
        return try regularFileStat(file).st_size > 0 ? file : nil
    }

    private static func regularFileStat(_ file: URL) throws -> stat {
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else {
            throw ExportError.unavailable("a regular workout log file")
        }
        return info
    }

    private func saveFromPanel(app: AXUIElement, pid: pid_t, directory: URL) throws {
        let saveDeadline = Date().addingTimeInterval(10)
        var window: AXUIElement?
        var choseLocalSave = false
        while Date() < saveDeadline {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                throw ExportError.unavailable("foreground app changed before save")
            }
            if let candidate = focusedWindow(of: app) {
                let controls = actionableElements(in: candidate)
                if controls.contains(where: { accessibleName($0) == "Save" }) {
                    window = candidate
                    break
                }
                let saveToFiles = controls.filter { accessibleName($0) == "Save to Files" }
                if !choseLocalSave, saveToFiles.count == 1,
                   NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                   AXUIElementPerformAction(saveToFiles[0], kAXPressAction as CFString) == .success {
                    choseLocalSave = true
                }
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        guard let panel = window else { throw ExportError.unavailable("native Save dialog") }
        let fields = allElements(in: panel).filter {
            stringAttribute(kAXRoleAttribute, of: $0) == kAXTextFieldRole &&
            ["Save As:", "Save As", "Name:"].contains(accessibleName($0) ?? "")
        }
        let saveButtons = actionableElements(in: panel).filter { accessibleName($0) == "Save" }
        guard fields.count == 1, saveButtons.count == 1 else {
            throw ExportError.unavailable("ambiguous native Save dialog")
        }
        guard let filename = stringAttribute(kAXValueAttribute, of: fields[0]),
              !filename.isEmpty, !filename.contains("/") else {
            throw ExportError.unavailable("Save As filename")
        }
        // Command-Shift-G opens the native Go to Folder sheet for this process.
        // Keyboard events are posted to the verified MacroFactor PID only.
        try postKey(5, flags: [.maskCommand, .maskShift], pid: pid)
        let goDeadline = Date().addingTimeInterval(4)
        var goField: AXUIElement?
        var goButton: AXUIElement?
        while Date() < goDeadline {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                throw ExportError.unavailable("foreground app changed during destination selection")
            }
            if let current = focusedWindow(of: app) {
                let focused = attribute(kAXFocusedUIElementAttribute, of: app)
                let buttons = actionableElements(in: current).filter { accessibleName($0) == "Go" }
                if let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() {
                    let element = focused as! AXUIElement
                    if !CFEqual(element, fields[0]),
                       Self.isGoField(role: stringAttribute(kAXRoleAttribute, of: element),
                                      prompt: accessibleName(element) ?? stringAttribute(kAXPlaceholderValueAttribute, of: element),
                                      goCount: buttons.count) {
                        goField = element
                        goButton = buttons.first
                        break
                    }
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        guard let destinationField = goField, !CFEqual(destinationField, fields[0]),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              AXUIElementSetAttributeValue(destinationField, kAXValueAttribute as CFString, directory.path as CFTypeRef) == .success,
              stringAttribute(kAXValueAttribute, of: destinationField) == directory.path,
              let focused = attribute(kAXFocusedUIElementAttribute, of: app), CFEqual(focused, destinationField),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            throw ExportError.unavailable("Go to Folder destination")
        }
        if let go = goButton {
            guard AXUIElementPerformAction(go, kAXPressAction as CFString) == .success else {
                throw ExportError.unavailable("Go to Folder action")
            }
        } else {
            try postKey(36, flags: [], pid: pid)
        }
        let returnDeadline = Date().addingTimeInterval(5)
        while Date() < returnDeadline {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                throw ExportError.unavailable("foreground app changed after destination selection")
            }
            if let current = focusedWindow(of: app) {
                let buttons = actionableElements(in: current).filter { accessibleName($0) == "Save" }
                let folders = allElements(in: current).filter {
                    stringAttribute(kAXRoleAttribute, of: $0) == kAXPopUpButtonRole
                }.flatMap { Array(Set([accessibleName($0), stringAttribute(kAXValueAttribute, of: $0)].compactMap { $0 })) }
                if Self.canConfirmSave(buttons: buttons.compactMap(accessibleName),
                                       folders: folders, target: directory.lastPathComponent) {
                    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                          AXUIElementPerformAction(buttons[0], kAXPressAction as CFString) == .success else {
                        throw ExportError.unavailable("Save action")
                    }
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        throw ExportError.unavailable("verified Save destination")
    }

    private func postKey(_ key: CGKeyCode, flags: CGEventFlags, pid: pid_t) throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false) else {
            throw ExportError.unavailable("Go to Folder shortcut")
        }
        down.flags = flags
        up.flags = flags
        down.postToPid(pid)
        up.postToPid(pid)
    }

    private func focusedWindow(of app: AXUIElement) -> AXUIElement? {
        guard let value = attribute(kAXFocusedWindowAttribute, of: app),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func actionableElements(in root: AXUIElement) -> [AXUIElement] {
        allElements(in: root).filter { element in
            guard let role = stringAttribute(kAXRoleAttribute, of: element) else { return false }
            return [kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXMenuItemRole, kAXPopUpButtonRole].contains(role)
                && boolAttribute(kAXEnabledAttribute, of: element) != false
        }
    }

    private func allElements(in root: AXUIElement) -> [AXUIElement] {
        var pending = [root]
        var visited = 0
        var results: [AXUIElement] = []
        while !pending.isEmpty && visited < 400 {
            let element = pending.removeFirst()
            visited += 1
            results.append(element)
            if let children = attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] {
                pending.append(contentsOf: children)
            }
        }
        // An incomplete tree cannot establish that a button is unique.
        return pending.isEmpty ? results : []
    }

    private func accessibleName(_ element: AXUIElement) -> String? {
        for key in [kAXTitleAttribute, kAXDescriptionAttribute] {
            if let value = stringAttribute(key, of: element)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty { return value }
        }
        if let label = attribute(kAXTitleUIElementAttribute, of: element),
           CFGetTypeID(label) == AXUIElementGetTypeID() {
            return stringAttribute(kAXValueAttribute, of: label as! AXUIElement)
        }
        return nil
    }

    private func stringAttribute(_ name: String, of element: AXUIElement) -> String? {
        attribute(name, of: element) as? String
    }

    private func boolAttribute(_ name: String, of element: AXUIElement) -> Bool? {
        attribute(name, of: element) as? Bool
    }

    private func attribute(_ name: String, of element: AXUIElement) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
#endif
