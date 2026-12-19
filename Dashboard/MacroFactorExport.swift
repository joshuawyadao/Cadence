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
            case .unavailable("More"):
                return "Return to the Workouts dashboard with its sidebar visible, or click More yourself and retry."
            case .unavailable("sidebar access"):
                return "Allow screen access in Cadence’s MacroFactor setup to find More, or click More in Workouts and retry."
            case .unavailable("Data Export"), .unavailable("Granular Export"):
                return "Open More in Workouts and check that Data Export is available in English. Then retry."
            case .unavailable("Go to Folder shortcut"), .unavailable("Go to Folder destination"),
                 .unavailable("verified Save destination"):
                return "Close the Save dialog and the export preview in Workouts. Retry with Workouts in front until saving finishes."
            case .unavailable(let stage):
                return "MacroFactor stopped at \(stage). Save the workout log manually and add it in Workout Bridge."
            }
        }
    }

    // Only exact, unambiguous workout actions are eligible.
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

    // The iPad app on Mac exposes many buttons as pressable text. Titles,
    // offscreen rows and a selected tab may have the same labels as actions.
    struct Control {
        let name: String
        let role: String
        let pressable: Bool
        let visible: Bool
        let selected: Bool
        let checked: Bool?

        init(_ name: String, role: String = "AXStaticText", pressable: Bool = true,
             visible: Bool = true, selected: Bool = false, checked: Bool? = nil) {
            self.name = name == "Granular Export\nTab 2 of 2" ? "Granular Export" : name
            self.role = role
            self.pressable = pressable
            self.visible = visible
            self.selected = selected
            self.checked = checked
        }

        var textRow: Bool { role == kAXStaticTextRole || role == "AXGenericElement" }
        var actionable: Bool {
            visible && pressable && (textRow || [kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole,
                                                 kAXMenuItemRole, kAXPopUpButtonRole].contains(role))
        }
    }

    enum Step: Equatable {
        case wait
        case readSidebar
        case ready
        case scroll(Stage)
        case press(Stage, Int)
    }

    static func navigation(_ controls: [Control], startingAt stage: Stage, preview: Bool = false) throws -> Step {
        let step = try nextAction(controls, startingAt: stage)
        // Never select a log or trigger an export from the setup preview.
        if preview, case .press(let target, _) = step, target == .workoutLog || target == .export { return .ready }
        return step
    }

    private static func hasSingleUnobstructedScrollArea(_ visible: [Control]) -> Bool {
        visible.filter { $0.role == kAXScrollAreaRole }.count == 1
            && !visible.contains { [kAXSheetRole, kAXMenuRole, kAXTextFieldRole, "AXDialog"].contains($0.role) }
    }

    // Workouts may restore the previous Data Export page when the More tab opens.
    static func sidebarDestination(_ controls: [Control]) -> Bool {
        let visible = controls.filter(\.visible)
        let titles = visible.filter(\.textRow).map(\.name)
        if titles.contains("Dashboard") {
            // In More, a Dashboard settings row can coexist with the heading.
            let settings = ["More", "Account", "Integrations", "Units", "Dashboard", "Workout", "Exercises"]
            // A mixed transition must not skip Data Export for a later action.
            let laterActions = Stage.granularExport.labels.union(Stage.export.labels)
            return hasSingleUnobstructedScrollArea(visible)
                && !visible.contains { laterActions.contains($0.name) }
                && settings.allSatisfy { item in titles.filter { $0 == item }.count == 1 }
        }
        if titles.contains("More") { return titles.filter { $0 == "More" }.count == 1 }
        return uniqueMatch(titles, for: .dataExport) != nil && uniqueMatch(titles, for: .granularExport) != nil
    }

    private static func nextAction(_ controls: [Control], startingAt stage: Stage) throws -> Step {
        let morePage = controls.contains { $0.visible && $0.textRow && $0.name == "More" }
        let dataPage = controls.contains { $0.visible && $0.textRow && $0.name == "Data Export" }
        let granular = controls.contains { $0.visible && $0.name == "Granular Export" && $0.selected }
        let inLog = (dataPage && granular) || stage == .workoutLog || stage == .export
        let names = controls.map { c -> String in
            guard c.actionable else { return "" }
            if c.name == "Granular Export" && c.selected { return "" }
            if c.textRow {
                switch c.name {
                case "Data Export" where morePage && !granular: break
                case "Granular Export" where dataPage: break
                case "Export Workout Log", "Export Exercise Log", "Export":
                    guard inLog else { return "" }
                default: return ""
                }
            }
            return c.name
        }
        if inLog && names.contains("Export") && names.contains(where: Stage.workoutLog.labels.contains)
            && !controls.contains(where: { Stage.export.labels.contains($0.name) }) {
            var choices: [Int: Bool] = [:]
            for (index, control) in controls.enumerated()
                where control.role == kAXCheckBoxRole || control.role == kAXRadioButtonRole {
                guard let value = control.checked else {
                    throw ExportError.unavailable("an unreadable export selection")
                }
                choices[index] = value
            }
            if let (step, index) = try granularAction(names: names, choices: choices, canSelect: stage != .export) {
                return .press(step, index)
            }
            return .wait
        }
        let first: Stage = inLog && stage != .export ? .workoutLog : stage
        if let (step, index) = try nextStage(names, startingAt: first) { return .press(step, index) }
        if inLog && stage != .export { return .scroll(.workoutLog) }
        if morePage && stage.rawValue <= Stage.dataExport.rawValue { return .scroll(.dataExport) }
        if stage == .more && !dataPage && !granular && !controls.contains(where: { $0.visible && $0.name == "More" }) {
            let visible = controls.filter(\.visible)
            guard visible.filter({ $0.role == kAXStaticTextRole && $0.name == "Dashboard" }).count == 1,
                  hasSingleUnobstructedScrollArea(visible),
                  visible.contains(where: { $0.role == "AXGenericElement" && $0.name.isEmpty })
            else { return .wait }
            return .readSidebar
        }
        return .wait
    }

    static func readySave(_ controls: [Control]) -> Int? {
        guard controls.filter({ $0.visible && $0.name == "Export ready" }).count == 1 else { return nil }
        let saves = controls.indices.filter { controls[$0].actionable && controls[$0].name == "Save" }
        return saves.count == 1 ? saves[0] : nil
    }

    private func control(_ element: AXUIElement) -> Control {
        let role = stringAttribute(kAXRoleAttribute, of: element) ?? ""
        let name = accessibleName(element) ?? ""
        var size = CGSize.zero
        if let value = attribute(kAXSizeAttribute, of: element), CFGetTypeID(value) == AXValueGetTypeID() {
            _ = AXValueGetValue(value as! AXValue, .cgSize, &size)
        }
        var actions: CFArray?
        let pressable = !name.isEmpty && boolAttribute(kAXEnabledAttribute, of: element) != false &&
            AXUIElementCopyActionNames(element, &actions) == .success &&
            (actions as? [String])?.contains(kAXPressAction) == true
        var checked: Bool?
        if role == kAXCheckBoxRole || role == kAXRadioButtonRole,
           let number = attribute(kAXValueAttribute, of: element) as? NSNumber, number == 0 || number == 1 {
            checked = number.boolValue
        }
        return Control(name, role: role, pressable: pressable, visible: size.width > 0 && size.height > 0,
                       selected: boolAttribute(kAXSelectedAttribute, of: element) == true, checked: checked)
    }

    static func isGoField(role: String?, prompt: String?, goCount: Int,
                          sheetID: String? = nil, fieldID: String? = nil) -> Bool {
        guard role == kAXTextFieldRole || role == kAXComboBoxRole else { return false }
        if sheetID == "GoToWindow" && fieldID == "PathTextField" { return goCount <= 1 }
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
        let (app, pid) = try navigate(preview: false)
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

    func openExportScreen() throws {
        _ = try navigate(preview: true)
    }

    private func navigate(preview: Bool) throws -> (AXUIElement, pid_t) {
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
        var awaitingMore = false
        var pending: Stage? = .more
        while let stage = pending {
            let deadline = Date().addingTimeInterval(9)
            var nextScroll = Date()
            var scrolls = 0
            var waitingFor = stage
            var pressed = false
            while !pressed && Date() < deadline {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                    throw ExportError.unavailable("foreground app changed")
                }
                guard let focused = focusedWindow(of: app) else {
                    Thread.sleep(forTimeInterval: 0.15)
                    continue
                }
                let elements = allElements(in: focused)
                let controls = elements.map(control)
                if awaitingMore {
                    guard Self.sidebarDestination(controls) else {
                        waitingFor = .more
                        Thread.sleep(forTimeInterval: 0.15)
                        continue
                    }
                    awaitingMore = false
                    waitingFor = stage
                }
                let step = try Self.navigation(controls, startingAt: stage, preview: preview)
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                      let current = focusedWindow(of: app), CFEqual(focused, current) else {
                    throw ExportError.unavailable("foreground window changed")
                }
                switch step {
                case .ready:
                    return (app, pid)
                case .readSidebar:
                    guard let area = controls.firstIndex(where: { $0.role == kAXScrollAreaRole && $0.visible })
                    else { throw ExportError.unavailable("More") }
                    try openSidebar(app: app, pid: pid, window: focused, scroll: elements[area])
                    awaitingMore = true
                    pending = .dataExport
                    pressed = true
                case .press(let matched, let index):
                    let button = elements[index]
                    let fresh = control(button)
                    guard fresh.actionable, fresh.name == controls[index].name,
                          AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else {
                        throw ExportError.unavailable(matched.description)
                    }
                    pending = Stage(rawValue: matched.rawValue + 1)
                    pressed = true
                case .scroll(let target):
                    waitingFor = target
                    let areas = controls.indices.filter { controls[$0].role == kAXScrollAreaRole && controls[$0].visible }
                    if areas.count == 1, scrolls < 8, Date() >= nextScroll {
                        _ = AXUIElementPerformAction(elements[areas[0]], "AXScrollDownByPage" as CFString)
                        scrolls += 1
                        nextScroll = Date().addingTimeInterval(0.65)
                    }
                case .wait: break
                }
                Thread.sleep(forTimeInterval: pressed ? 0.35 : 0.15)
            }
            guard pressed else { throw ExportError.unavailable(waitingFor.description) }
        }
        return (app, pid)
    }

    private func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = attribute(kAXPositionAttribute, of: element),
              let extent = attribute(kAXSizeAttribute, of: element),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private func openSidebar(app: AXUIElement, pid: pid_t, window: AXUIElement, scroll: AXUIElement) throws {
        guard CGPreflightScreenCaptureAccess() else { throw ExportError.unavailable("sidebar access") }
        guard let bounds = frame(of: window), let content = frame(of: scroll),
              let strip = WorkoutSidebar.strip(window: bounds, scroll: content),
              let id = WorkoutSidebar.windowID(pid: pid, frame: bounds),
              let point = WorkoutSidebar.locate(pid: pid, windowID: id, frame: bounds, strip: strip)
        else { throw ExportError.unavailable("More") }

        // Text recognition is asynchronous. Reject changes to the page, window, or hit target.
        let currentElements = allElements(in: window)
        guard try Self.navigation(currentElements.map(control), startingAt: .more) == .readSidebar,
              let focused = focusedWindow(of: app), CFEqual(focused, window),
              frame(of: window) == bounds, frame(of: scroll) == content,
              WorkoutSidebar.windowID(pid: pid, frame: bounds) == id else {
            throw ExportError.unavailable("foreground window changed")
        }
        var hit: AXUIElement?
        var owner = pid_t()
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
              let hit, AXUIElementGetPid(hit, &owner) == .success, owner == pid,
              let hitWindow = attribute(kAXWindowAttribute, of: hit), CFEqual(hitWindow, window),
              stringAttribute(kAXRoleAttribute, of: hit) == "AXGenericElement", accessibleName(hit) == nil,
              let hitFrame = frame(of: hit), hitFrame.contains(point), hitFrame.width >= bounds.width * 0.9,
              let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            throw ExportError.unavailable("More")
        }
        // The iPad app ignores mouse events posted directly to its process. Only
        // post a foreground click while this exact hit target is still unobstructed.
        let flags = CGEventSource.flagsState(.combinedSessionState)
        guard flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty,
              !CGEventSource.buttonState(.combinedSessionState, button: .left),
              !CGEventSource.buttonState(.combinedSessionState, button: .right),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            throw ExportError.unavailable("More")
        }
        for event in [down, up] {
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.post(tap: .cghidEventTap)
        }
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
                let elements = allElements(in: candidate)
                let labels = elements.map(control)
                if !choseLocalSave, let index = Self.readySave(labels) {
                    guard let current = focusedWindow(of: app), CFEqual(current, candidate),
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                          AXUIElementPerformAction(elements[index], kAXPressAction as CFString) == .success else {
                        throw ExportError.unavailable("Save on Export ready")
                    }
                    choseLocalSave = true
                    Thread.sleep(forTimeInterval: 0.35)
                    continue
                }
                let controls = actionableElements(in: candidate)
                if controls.contains(where: { accessibleName($0) == "Save" }),
                   elements.contains(where: { stringAttribute(kAXRoleAttribute, of: $0) == kAXTextFieldRole &&
                       ["Save As:", "Save As", "Name:"].contains(accessibleName($0) ?? "") }) {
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
        try postKey(5, flags: [.maskCommand, .maskShift], pid: pid, app: app, window: panel, field: fields[0])
        let goDeadline = Date().addingTimeInterval(4)
        var goSheet: AXUIElement?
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
                                      goCount: buttons.count,
                                      sheetID: stringAttribute(kAXIdentifierAttribute, of: current),
                                      fieldID: stringAttribute(kAXIdentifierAttribute, of: element)) {
                        goSheet = current
                        goField = element
                        goButton = buttons.first
                        break
                    }
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        guard let sheet = goSheet, let destinationField = goField, !CFEqual(destinationField, fields[0]),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              AXUIElementSetAttributeValue(destinationField, kAXValueAttribute as CFString, directory.path as CFTypeRef) == .success,
              stringAttribute(kAXValueAttribute, of: destinationField) == directory.path,
              let focused = attribute(kAXFocusedUIElementAttribute, of: app), CFEqual(focused, destinationField),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            throw ExportError.unavailable("Go to Folder destination")
        }
        // Allow the native sheet to resolve its path suggestion before confirming.
        Thread.sleep(forTimeInterval: 0.55)
        guard let current = focusedWindow(of: app), CFEqual(current, sheet),
              stringAttribute(kAXValueAttribute, of: destinationField) == directory.path,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            throw ExportError.unavailable("the selected folder")
        }
        if let go = goButton {
            guard AXUIElementPerformAction(go, kAXPressAction as CFString) == .success else {
                throw ExportError.unavailable("Go to Folder action")
            }
        } else {
            try postKey(36, flags: [], pid: pid, app: app, window: sheet, field: destinationField)
        }
        let returnDeadline = Date().addingTimeInterval(5)
        while Date() < returnDeadline {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                throw ExportError.unavailable("foreground app changed after destination selection")
            }
            if let current = focusedWindow(of: app), CFEqual(current, panel) {
                let buttons = actionableElements(in: current).filter { accessibleName($0) == "Save" }
                let folders = allElements(in: current).filter {
                    stringAttribute(kAXRoleAttribute, of: $0) == kAXPopUpButtonRole
                }.flatMap { Array(Set([accessibleName($0), stringAttribute(kAXValueAttribute, of: $0)].compactMap { $0 })) }
                if Self.canConfirmSave(buttons: buttons.compactMap(accessibleName),
                                       folders: folders, target: directory.lastPathComponent) {
                    guard stringAttribute(kAXValueAttribute, of: fields[0]) == filename,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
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

    private func postKey(_ key: CGKeyCode, flags: CGEventFlags, pid: pid_t,
                         app: AXUIElement, window: AXUIElement, field: AXUIElement) throws {
        // The sheet appears before macOS moves keyboard focus to its text field.
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  let current = focusedWindow(of: app), CFEqual(current, window) else {
                throw ExportError.unavailable("foreground window changed")
            }
            if let focused = attribute(kAXFocusedUIElementAttribute, of: app), CFEqual(focused, field) { break }
            Thread.sleep(forTimeInterval: 0.08)
        }
        guard let focused = attribute(kAXFocusedUIElementAttribute, of: app), CFEqual(focused, field),
              let current = focusedWindow(of: app), CFEqual(current, window),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false) else {
            throw ExportError.unavailable("Go to Folder shortcut")
        }
        down.flags = flags
        up.flags = flags
        // The iPad app routes these shortcuts through the foreground Mac sheet.
        // Never type paths or filenames with keyboard events.
        down.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.08)
        up.post(tap: .cghidEventTap)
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
