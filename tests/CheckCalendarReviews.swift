import SwiftUI

extension CheckDashboard {
    @MainActor
    static func checkCalendar(_ snapshot: DashboardSnapshot, folder: URL) throws {
        let legacy = try DashboardSnapshot.load(folder.appending(path: "legacy.json"))
        precondition(legacy.calendarReviews == nil)
        let spellings = try DashboardSnapshot.load(folder.appending(path: "valid-calendar-spellings.json"))
        let namesByBytes = spellings.calendarReviews?.first?.lifts.map { Data($0.name.utf8) } ?? []
        precondition(Set(namesByBytes).count == 2, "Both exported exercise spellings must survive")
        let reviews = snapshot.calendarReviews!
        let selection = CalendarSelection()
        let months = selection.choices(in: reviews)
        precondition(months.map(\.title) == ["June 2024", "May 2024", "April 2024"])
        let may = months[selection.index(in: months)]
        precondition(may.title == "May 2024" && may.days == 31 && may.half == 15)
        precondition(Day.iso.string(from: may.firstEnd) == "2024-05-15")
        precondition(Day.iso.string(from: may.lastStart) == "2024-05-17")
        precondition(may.metrics["steps"]?.compare == true && may.metrics["weight"]?.compare == false)
        // Four Mondays with matched lifts plus three bodyweight days in the streak.
        precondition(may.training.map { Day.iso.string(from: $0) } ==
                     ["2024-05-06", "2024-05-13", "2024-05-20", "2024-05-27",
                      "2024-05-28", "2024-05-29", "2024-05-30"])
        precondition(may.lifts.count == 5)
        precondition(months[0].partial && months[0].metrics["steps"]?.compare == false)
        precondition(months[0].lifts.isEmpty)
        let names = ["May 2024", "Q2 2024", "Jan–Jun 2024", "2024"]
        for (span, name) in zip(CalendarSpan.allCases, names) {
            let selected = CalendarSelection(span: span, anchor: may.end)
            let choices = selected.choices(in: reviews)
            precondition(choices[selected.index(in: choices)].title == name)
        }
        let april = CalendarSelection(span: .month, anchor: months[2].end)
        precondition(april.index(in: months) == 2)
        for fault in ["boundary", "partial", "training", "duplicate", "count", "sparse",
                      "negative", "inflated-half", "inflated-total",
                      "lift", "effort", "shift", "duplicate-day", "withheld", "repeated-lift", "archive"] {
            do {
                _ = try DashboardSnapshot.load(folder.appending(path: "invalid-calendar-\(fault).json"))
                preconditionFailure("Accepted invalid calendar evidence: \(fault)")
            } catch CocoaError.fileReadCorruptFile {}
        }
        var settings = CardSettings(raw: "")
        settings.replace(at: 0, with: "sleep")
        var markers = WeekMarkers(raw: "")
        let marked = Day.iso.date(from: "2024-05-04")!
        markers.toggle(.deload, ending: marked)
        markers.toggle(.travel, ending: Day.adding(-7, to: marked))
        let detail = CalendarReviewDetails(review: may, settings: settings, markers: markers)
        precondition(detail.orderedMetrics.first == "sleep")
        precondition(detail.markedDates == [marked])
        for width in [320, 390, 540] {
            let view = detail.padding().frame(width: CGFloat(width)).background(Color.surface)
                .environment(\.colorScheme, width == 390 ? .dark : .light)
                .environment(\.dynamicTypeSize, width == 320 ? .accessibility5 : .large)
            let renderer = ImageRenderer(content: view)
            guard let image = renderer.cgImage,
                  let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("Cannot render calendar review") }
            precondition(image.width == width && image.height > 500)
            try bytes.write(to: folder.appending(path: "calendar-\(width).png"))
        }
        let browser = CalendarReviewsSheet(reviews: reviews, settings: settings, markers: markers)
        let host = NSHostingView(rootView: browser)
        let window = testWindow(for: host)
        defer { window.orderOut(nil) }
        precondition(host.fittingSize.width == 570)
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            fatalError("Cannot capture the offscreen calendar sheet")
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "calendar-sheet.png"))
        let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: window.windowNumber, context: nil,
                                     characters: "\r", charactersIgnoringModifiers: "\r",
                                     isARepeat: false, keyCode: 36)!
        precondition(window.performKeyEquivalent(with: enter), "Done did not handle Return")
        print("Verified calendar navigation, evidence, legacy decoding, markers, pins and review layouts.")
    }
}
