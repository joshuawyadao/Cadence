// Compile with the native views and History.swift, excluding SaturdayApp.swift.
import SwiftUI

@main
struct CheckDashboard {
    @MainActor
    static func main() throws {
        let snapshot = try DashboardSnapshot.load(URL(fileURLWithPath: CommandLine.arguments[1]))
        precondition(snapshot.periods.map(\.id) == ["4", "12", "26", "all"])
        let period = snapshot.periods[1]
        precondition(period.weeks == 12 && period.half == 6 && period.effort)
        precondition(snapshot.periods[3].effort == false)
        precondition(period.groups.allSatisfy { period.statuses[$0] != nil })
        print("Decoded four periods. \(period.metrics.count) metrics and \(period.lifts.count) matched lifts in twelve weeks.")
        guard CommandLine.arguments.count == 3 else { return }
        // Only request screenshots with the synthetic fixture produced by the test script.
        precondition(period.statuses["Chest"] == "Mixed")
        precondition(period.statuses["Calves"] == "No match")
        precondition(period.statuses["Back"] == "Higher")
        precondition(period.metrics["steps"]?.compare == true)
        precondition(period.metrics["weight"]?.compare == false)
        let folder = URL(fileURLWithPath: CommandLine.arguments[2])
        _ = NSApplication.shared
        for item in snapshot.periods {
            let content = DashboardContent(period: item, periods: snapshot.periods, width: 390,
                                           selection: .constant(item.id), expanded: .constant(true))
                .frame(width: 390)
            let image = ImageRenderer(content: content).cgImage
            precondition(image?.width == 390 && (image?.height ?? 0) > 500)
        }
        for width in [1080, 390] {
            let view = DashboardContent(period: period, periods: snapshot.periods, width: CGFloat(width),
                                        selection: .constant("12"), expanded: .constant(false))
                .frame(width: CGFloat(width))
                .background(Color.surface)
                .environment(\.colorScheme, width == 1080 ? .light : .dark)
            let renderer = ImageRenderer(content: view)
            guard let image = renderer.cgImage,
                  let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("Cannot render dashboard") }
            try bytes.write(to: folder.appendingPathComponent("layout-\(width).png"))
        }
    }
}
