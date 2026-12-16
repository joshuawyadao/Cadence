import SwiftUI

enum CadenceBrand {
    static let tagline = "See the rhythm in your routine."
    static let ink = Color(red: 0.046, green: 0.105, blue: 0.216)
    static let dawn = Color(red: 1.00, green: 0.76, blue: 0.43)
}

/// Seven beats inside an open C, one for each day of the review.
struct CadenceMark: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.scaleBy(x: scale, y: scale)
            var arc = Path()
            arc.addArc(center: CGPoint(x: 47, y: 50), radius: 39,
                       startAngle: .degrees(47), endAngle: .degrees(313), clockwise: false)
            context.stroke(arc, with: .color(.white), style: StrokeStyle(lineWidth: 14, lineCap: .round))

            let heights: [CGFloat] = [11, 25, 43, 23, 11, 24, 10]
            let warm = Gradient(colors: [Color(red: 1, green: 0.87, blue: 0.52), CadenceBrand.dawn,
                                         Color(red: 1, green: 0.52, blue: 0.40)])
            for (day, height) in heights.enumerated() {
                let rect = CGRect(x: 28 + CGFloat(day) * 10.6, y: 50 - height / 2, width: 7.7, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 4),
                             with: .linearGradient(warm, startPoint: CGPoint(x: 28, y: 50),
                                                   endPoint: CGPoint(x: 99, y: 50)))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct CadenceIcon: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                LinearGradient(colors: [Color(red: 0.13, green: 0.36, blue: 0.49), CadenceBrand.ink,
                                        Color(red: 0.09, green: 0.11, blue: 0.25)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(red: 0.90, green: 0.36, blue: 0.26).opacity(0.43), .clear],
                               center: UnitPoint(x: 1, y: 0.88), startRadius: 0, endRadius: side * 0.68)
                CadenceMark()
                    .frame(width: side * 0.71, height: side * 0.71)
                    .shadow(color: .black.opacity(0.14), radius: side * 0.032, y: side * 0.012)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct CadenceHeader: View {
    let period: ReviewPeriod
    let compact: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .title) private var nameSize: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: compact ? 8 : 11) {
                CadenceMark().frame(width: compact ? 32 : 40)
                Text("Cadence")
                    .font(.system(size: min(compact ? nameSize * 0.82 : nameSize, 49),
                                  weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.72)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(CadenceBrand.tagline)
                .font(.system(compact ? .subheadline : .title3, design: .rounded, weight: .medium))
            Text(period.interval)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color(red: 0.79, green: 0.91, blue: 0.96))
                .padding(.top, compact ? 7 : 12)
        }
        .foregroundStyle(.white)
        .padding(compact ? 18 : 28)
        .frame(maxWidth: .infinity, minHeight: compact ? 136 : 170, alignment: .leading)
        .background {
            CadenceLandscape(night: scheme == .dark, compact: compact)
                .overlay(CadenceBrand.ink.opacity(textSize.isAccessibilitySize ? 0.62 : 0))
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
}

/// The seven contour lines are decorative, independent of the health charts.
private struct CadenceLandscape: View {
    let night: Bool
    let compact: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let bounds = Path(CGRect(origin: .zero, size: size))
            let center = CGPoint(x: w * (compact ? 0.83 : 0.78), y: h * 0.42)
            let radius = min(h * 0.23, w * 0.068)
            let sky = Gradient(colors: night
                ? [Color(red: 0.08, green: 0.14, blue: 0.31), .indigo, .orange]
                : [Color(red: 0.18, green: 0.45, blue: 0.57), Color(red: 0.96, green: 0.60, blue: 0.49),
                   CadenceBrand.dawn])
            context.fill(bounds, with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            context.fill(bounds, with: .radialGradient(Gradient(colors: [CadenceBrand.dawn, .clear]),
                                                        center: center, startRadius: 0, endRadius: radius * 4))
            for index in 1...3 {
                let size = radius * (1 + 0.44 * CGFloat(index))
                let rect = CGRect(x: center.x - size, y: center.y - size, width: size * 2, height: size * 2)
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.20)), lineWidth: 0.8)
            }
            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                width: radius * 2, height: radius * 2)),
                         with: .color(Color(red: 1, green: 0.95, blue: 0.79)))

            // Each ridge follows a pair of smooth waves descending towards the sunrise.
            let ridges: [(CGFloat, CGFloat, CGFloat, Color)] = [
                (0.43, 0.05, 0.28, Color(red: 0.50, green: 0.39, blue: 0.50)),
                (0.58, 0.14, 0.41, Color(red: 0.23, green: 0.34, blue: 0.48)),
                (0.81, 0.26, 0.57, Color(red: 0.10, green: 0.25, blue: 0.37)),
                (1.05, 0.47, 0.75, Color(red: 0.05, green: 0.15, blue: 0.26))
            ]
            for (start, crest, end, color) in ridges {
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h * start))
                ridge.addCurve(to: CGPoint(x: w * 0.61, y: h * (crest + 0.27)),
                               control1: CGPoint(x: w * 0.35, y: h * 1.16),
                               control2: CGPoint(x: w * 0.42, y: h * crest))
                ridge.addCurve(to: CGPoint(x: w, y: h * end),
                               control1: CGPoint(x: w * 0.80, y: h * (crest + 0.54)),
                               control2: CGPoint(x: w * 0.84, y: h * (end + 0.02)))
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.addLine(to: CGPoint(x: 0, y: h))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(color))
            }
            let shade = Gradient(stops: [
                .init(color: CadenceBrand.ink, location: 0),
                .init(color: CadenceBrand.ink.opacity(0.91), location: compact ? 0.41 : 0.26),
                .init(color: CadenceBrand.ink.opacity(0.72), location: compact ? 0.61 : 0.40),
                .init(color: .clear, location: compact ? 0.87 : 0.74)
            ])
            context.fill(bounds, with: .linearGradient(shade, startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
            for index in 0..<7 {
                let delta = CGFloat(index) * h * 0.054
                var line = Path()
                line.move(to: CGPoint(x: w * 0.28, y: h * 1.21 + delta))
                line.addCurve(to: CGPoint(x: w, y: h * 0.64 + delta),
                              control1: CGPoint(x: w * 0.63, y: -h * 0.17 + delta),
                              control2: CGPoint(x: w * 0.62, y: h * 1.54 + delta))
                context.stroke(line, with: .color(.white.opacity(0.18)), lineWidth: 0.7)
            }
        }
        .accessibilityHidden(true)
    }
}
