import SwiftUI

/// The map reports movement comparisons. A named picker and list in the parent view
/// offer an equivalent way to inspect every group.
struct MuscleMap: View {
    let statuses: [String: String]
    @Binding var selection: String

    private let groups = [
        "Chest", "Back", "Shoulders", "Biceps", "Triceps", "Forearms",
        "Abs", "Quads", "Hamstrings", "Glutes", "Adductors", "Calves"
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            figure(.front)
            figure(.back)
        }
        .frame(maxWidth: 350)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Muscle map")
    }

    private func figure(_ side: BodySide) -> some View {
        VStack(spacing: 6) {
            GeometryReader { geometry in
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color.primary.opacity(0.035))
                    BodyOutline()
                        .fill(Color.primary.opacity(0.075))
                    BodyOutline()
                        .stroke(Color.primary.opacity(0.28), lineWidth: 1.2)
                    ForEach(groups.filter { MuscleShape.has($0, on: side) }, id: \.self) { group in
                        let state = statuses[group] ?? "No match"
                        let shape = MuscleShape(group: group, side: side)
                        Button {
                            selection = group
                        } label: {
                            shape
                                .fill(tint(state).opacity(selection == group ? 0.94 : 0.72))
                                .overlay {
                                    shape.stroke(
                                        selection == group ? Color.primary : Color.primary.opacity(0.22),
                                        lineWidth: selection == group ? 2.4 : 0.85
                                    )
                                }
                                .contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(group), \(state)")
                        .accessibilityAddTraits(selection == group ? .isSelected : [])
                    }
                    ForEach(groups.filter { MuscleShape.marker($0, on: side) != nil }, id: \.self) { group in
                        if let marker = MuscleShape.marker(group, on: side) {
                            Text(symbol(statuses[group] ?? "No match"))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(tint(statuses[group] ?? "No match")))
                                .overlay(Circle().stroke(.background, lineWidth: 1.5))
                                .position(
                                    x: (marker.x + 124) * geometry.size.width / 248,
                                    y: marker.y * geometry.size.height / 500
                                )
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .aspectRatio(248.0 / 500.0, contentMode: .fit)
            Text(side == .front ? "FRONT" : "BACK")
                .font(.caption2.weight(.semibold))
                .tracking(1.4)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func symbol(_ status: String) -> String {
        switch status {
        case "Higher": "↑"
        case "Same": "="
        case "Lower": "↓"
        case "Mixed": "±"
        default: "·"
        }
    }

    private func tint(_ status: String) -> Color {
        switch status {
        case "Higher": Color(red: 0.13, green: 0.58, blue: 0.48)
        case "Same": Color(red: 0.25, green: 0.48, blue: 0.70)
        case "Lower": Color(red: 0.82, green: 0.43, blue: 0.24)
        case "Mixed": Color(red: 0.56, green: 0.39, blue: 0.66)
        default: Color.gray
        }
    }
}

private enum BodySide {
    case front
    case back
}

private struct BodyOutline: Shape {
    func path(in rect: CGRect) -> Path {
        var half = Path()
        half.move(to: CGPoint(x: 0, y: 42))
        half.addLine(to: CGPoint(x: 13, y: 43))
        half.addQuadCurve(to: CGPoint(x: 17, y: 63), control: CGPoint(x: 12, y: 61))
        half.addLine(to: CGPoint(x: 38, y: 72))
        half.addCurve(to: CGPoint(x: 65, y: 81),
                      control1: CGPoint(x: 48, y: 74), control2: CGPoint(x: 57, y: 72))
        half.addQuadCurve(to: CGPoint(x: 76, y: 110), control: CGPoint(x: 77, y: 89))
        half.addQuadCurve(to: CGPoint(x: 82, y: 147), control: CGPoint(x: 82, y: 128))
        half.addLine(to: CGPoint(x: 97, y: 191))
        half.addLine(to: CGPoint(x: 119, y: 246))
        half.addLine(to: CGPoint(x: 111, y: 241))
        half.addLine(to: CGPoint(x: 109, y: 267))
        half.addLine(to: CGPoint(x: 105, y: 251))
        half.addLine(to: CGPoint(x: 103, y: 273))
        half.addLine(to: CGPoint(x: 99, y: 252))
        half.addLine(to: CGPoint(x: 94, y: 271))
        half.addLine(to: CGPoint(x: 94, y: 251))
        half.addLine(to: CGPoint(x: 87, y: 264))
        half.addLine(to: CGPoint(x: 91, y: 226))
        half.addQuadCurve(to: CGPoint(x: 63, y: 169), control: CGPoint(x: 66, y: 193))
        half.addLine(to: CGPoint(x: 51, y: 126))
        half.addQuadCurve(to: CGPoint(x: 37, y: 172), control: CGPoint(x: 42, y: 154))
        half.addQuadCurve(to: CGPoint(x: 41, y: 201), control: CGPoint(x: 36, y: 185))
        half.addQuadCurve(to: CGPoint(x: 51, y: 245), control: CGPoint(x: 49, y: 222))
        half.addQuadCurve(to: CGPoint(x: 43, y: 336), control: CGPoint(x: 56, y: 292))
        half.addQuadCurve(to: CGPoint(x: 42, y: 367), control: CGPoint(x: 47, y: 351))
        half.addQuadCurve(to: CGPoint(x: 36, y: 455), control: CGPoint(x: 48, y: 414))
        half.addLine(to: CGPoint(x: 38, y: 467))
        half.addLine(to: CGPoint(x: 50, y: 482))
        half.addQuadCurve(to: CGPoint(x: 44, y: 491), control: CGPoint(x: 55, y: 491))
        half.addLine(to: CGPoint(x: 22, y: 491))
        half.addQuadCurve(to: CGPoint(x: 16, y: 481), control: CGPoint(x: 15, y: 489))
        half.addLine(to: CGPoint(x: 19, y: 462))
        half.addQuadCurve(to: CGPoint(x: 13, y: 412), control: CGPoint(x: 23, y: 435))
        half.addQuadCurve(to: CGPoint(x: 13, y: 367), control: CGPoint(x: 6, y: 392))
        half.addQuadCurve(to: CGPoint(x: 9, y: 340), control: CGPoint(x: 6, y: 355))
        half.addLine(to: CGPoint(x: 3, y: 302))
        half.addQuadCurve(to: CGPoint(x: 0, y: 252), control: CGPoint(x: 1, y: 278))
        half.closeSubpath()

        var result = half
        result.addPath(half.applying(CGAffineTransform(scaleX: -1, y: 1)))
        result.addEllipse(in: CGRect(x: -19, y: 3, width: 38, height: 52))
        return result.scaled(to: rect)
    }
}

private struct MuscleShape: Shape {
    let group: String
    let side: BodySide

    static func has(_ group: String, on side: BodySide) -> Bool {
        polygons(group, side).isEmpty == false
    }

    static func marker(_ group: String, on side: BodySide) -> CGPoint? {
        let markers: [String: (BodySide, CGFloat, CGFloat)] = [
            "Chest": (.front, 25, 104), "Back": (.back, 32, 133),
            "Shoulders": (.front, 64, 91), "Biceps": (.front, 66, 137),
            "Triceps": (.back, 68, 135), "Forearms": (.front, 83, 189),
            "Abs": (.front, 10, 164), "Quads": (.front, 32, 298),
            "Hamstrings": (.back, 28, 295), "Glutes": (.back, 23, 231),
            "Adductors": (.front, 10, 262), "Calves": (.back, 27, 397)
        ]
        guard let marker = markers[group], marker.0 == side else { return nil }
        return CGPoint(x: marker.1, y: marker.2)
    }

    func path(in rect: CGRect) -> Path {
        var half = Path()
        for polygon in Self.polygons(group, side) {
            guard let start = polygon.first else { continue }
            half.move(to: start)
            for point in polygon.dropFirst() { half.addLine(to: point) }
            half.closeSubpath()
        }
        var full = half
        full.addPath(half.applying(CGAffineTransform(scaleX: -1, y: 1)))
        return full.scaled(to: rect)
    }

    private static func polygons(_ name: String, _ side: BodySide) -> [[CGPoint]] {
        // Points follow the local design reference's positive half of a 248 × 500 body.
        let raw: [[(CGFloat, CGFloat)]]
        switch (side, name) {
        case (.front, "Chest"):
            raw = [[(2, 88), (13, 79), (40, 80), (49, 98), (57, 103),
                    (48, 113), (24, 127), (9, 123), (2, 114)]]
        case (.front, "Shoulders"), (.back, "Shoulders"):
            raw = [[(42, 78), (58, 73), (74, 88), (76, 107), (66, 115),
                    (55, 105), (48, 96)]]
        case (.front, "Biceps"):
            raw = [[(57, 107), (72, 114), (77, 132), (72, 149),
                    (65, 158), (57, 145), (53, 126)]]
        case (.back, "Triceps"):
            raw = [[(56, 108), (65, 113), (75, 116), (81, 137),
                    (77, 156), (65, 128), (63, 154), (55, 136)]]
        case (.front, "Forearms"), (.back, "Forearms"):
            raw = [[(73, 160), (84, 160), (94, 187), (102, 222),
                    (96, 227), (82, 195), (72, 178)]]
        case (.front, "Abs"):
            raw = [[(2, 129), (17, 129), (20, 145), (19, 163), (18, 180),
                    (15, 199), (3, 222), (2, 181)]]
        case (.front, "Adductors"), (.back, "Adductors"):
            raw = [[(3, 252), (13, 231), (19, 244), (14, 278), (9, 302),
                    (4, 284)]]
        case (.front, "Quads"):
            raw = [[(39, 212), (48, 231), (52, 272), (46, 313),
                    (37, 339), (17, 340), (10, 324), (16, 285),
                    (20, 252), (32, 223)]]
        case (.back, "Back"):
            raw = [[(2, 54), (12, 49), (15, 65), (44, 78),
                    (49, 101), (44, 116), (48, 140), (31, 168),
                    (37, 201), (3, 216), (2, 137)]]
        case (.back, "Glutes"):
            raw = [[(2, 219), (18, 211), (37, 204), (48, 223),
                    (49, 245), (42, 256), (20, 260), (3, 250)]]
        case (.back, "Hamstrings"):
            raw = [[(15, 258), (31, 258), (34, 277), (28, 313),
                    (19, 340), (8, 306)],
                   [(34, 258), (49, 249), (51, 273), (45, 319),
                    (37, 341), (29, 311)]]
        case (.front, "Calves"), (.back, "Calves"):
            raw = [[(14, 365), (24, 373), (28, 410), (23, 446),
                    (15, 415), (10, 389)],
                   [(35, 365), (43, 380), (41, 410), (34, 449),
                    (29, 411)]]
        default:
            raw = []
        }
        return raw.map { $0.map { CGPoint(x: $0.0, y: $0.1) } }
    }
}

private extension Path {
    func scaled(to rect: CGRect) -> Path {
        let width = rect.width / 248
        let height = rect.height / 500
        return applying(CGAffineTransform(
            a: width, b: 0, c: 0, d: height,
            tx: rect.minX + 124 * width, ty: rect.minY
        ))
    }
}
