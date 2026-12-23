import SwiftUI

/// Keep the selected calendar date when switching between month, quarter, half-year and year.
struct CalendarSelection {
    var span: CalendarSpan = .month
    var anchor: Date?

    func choices(in reviews: [CalendarReview]) -> [CalendarReview] {
        reviews.filter { $0.months == span }.sorted { $0.start > $1.start }
    }

    func index(in choices: [CalendarReview]) -> Int {
        if let anchor, let index = choices.firstIndex(where: { $0.start <= anchor && anchor <= $0.end }) {
            return index
        }
        return choices.firstIndex { !$0.partial } ?? 0
    }
}

extension CalendarReview {
    // A sparse year may have no December records. Narrow back to a month with evidence.
    var lastRecordedDay: Date {
        max(training.last ?? start, metrics.values.compactMap { $0.dates.last }.max() ?? start)
    }
}

struct CalendarReviewsSheet: View {
    let reviews: [CalendarReview]
    let settings: CardSettings
    let markers: WeekMarkers
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Calendar reviews")
                    .font(size.isAccessibilitySize ? .headline : .title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { dismiss() } label: {
                    if size.isAccessibilitySize {
                        Image(systemName: "checkmark").font(.headline)
                            .frame(minWidth: 44, minHeight: 44)
                    } else {
                        Text("Done")
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Done")
                .keyboardShortcut(.defaultAction)
            }.padding()
            ScrollView {
                CalendarReviewBrowser(reviews: reviews, settings: settings, markers: markers)
                    .padding(.horizontal)
                    .padding(.bottom)
            }
        }
        .background(Color.surface)
        #if os(macOS)
        .frame(width: 570, height: 650)
        #endif
    }
}

struct CalendarReviewBrowser: View {
    let reviews: [CalendarReview]
    let settings: CardSettings
    let markers: WeekMarkers
    @State private var selection = CalendarSelection()

    var body: some View {
        let choices = selection.choices(in: reviews)
        let index = selection.index(in: choices)
        if choices.indices.contains(index) {
            let review = choices[index]
            VStack(spacing: 12) {
                ChoiceBar(label: "Review length", choices: CalendarSpan.allCases,
                          selection: Binding(get: { selection.span }, set: { span in
                    selection = CalendarSelection(span: span, anchor: selection.anchor ?? review.lastRecordedDay)
                }), title: { $0.title })
                navigation(choices, index)
                CalendarReviewDetails(review: review, settings: settings, markers: markers)
                    .id(review.title)
            }
        } else {
            ContentUnavailableView("No calendar reviews", systemImage: "calendar")
        }
    }

    private func navigation(_ choices: [CalendarReview], _ index: Int) -> some View {
        HStack {
            Button { selection.anchor = choices[index + 1].lastRecordedDay } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .disabled(index == choices.count - 1)
            .accessibilityLabel("Previous review")
            Spacer(minLength: 0)
            Menu {
                ForEach(choices, id: \.start) { item in
                    Button { selection.anchor = item.lastRecordedDay } label: {
                        let title = item.title + (item.partial ? " · In progress" : "")
                        if item.start == choices[index].start {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(choices[index].title).font(.title3.bold())
                    Image(systemName: "chevron.down").font(.caption.bold())
                }.frame(minHeight: 44)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(choices[index].title)
            .accessibilityHint("Choose a calendar review")
            Spacer(minLength: 0)
            Button { selection.anchor = choices[index - 1].lastRecordedDay } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(index == 0)
            .accessibilityLabel("Next review")
        }
        .buttonStyle(.plain)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct CalendarReviewDetails: View {
    let review: CalendarReview
    let settings: CardSettings
    let markers: WeekMarkers

    var orderedMetrics: [String] {
        settings.pins.filter { review.metrics[$0] != nil } + settings.secondary(Array(review.metrics.keys))
    }

    var markedDates: [Date] {
        let firstSaturday = 7 - Day.calendar.component(.weekday, from: review.start)
        return stride(from: firstSaturday, to: review.days, by: 7)
            .map { Day.adding($0, to: review.start) }
            .filter { !markers.tags(ending: $0).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            overview.fixedSize(horizontal: false, vertical: true)
            if !review.training.isEmpty {
                training
            }
            let marked = markedDates
            if !marked.isEmpty {
                DisclosureGroup("Week markers · \(marked.count)") {
                    ForEach(marked, id: \.self) { day in
                        let tags = markers.tags(ending: day).map(\.rawValue).joined(separator: " · ")
                        Text("Week ending \(Day.short.string(from: day)) · \(tags)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding().panel()
            }
            if !review.metrics.isEmpty {
                Text("Daily averages").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("Only logged days count. Gaps in each strip show days without usable records.")
                    .font(.callout).foregroundStyle(.secondary)
                ForEach(orderedMetrics, id: \.self) { key in
                    if let metric = review.metrics[key] {
                        CalendarMeasure(key: key, metric: metric, review: review)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .monospacedDigit()
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(Day.range(review.start, review.end)).font(.headline)
            if review.partial {
                Label("In progress · Snapshot through Saturday", systemImage: "clock")
            } else {
                Text("First \(review.half) days → Last \(review.half) days").font(.subheadline.bold())
                Text("Comparing averages requires logs on at least \((review.half + 1) / 2) days in each half." +
                     (review.days.isMultiple(of: 2) ? "" : " The middle day counts only in the full average."))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var training: some View {
        VStack(alignment: .leading, spacing: 10) {
            DisclosureGroup {
                CalendarDates(dates: review.training)
            } label: {
                Label("Training days logged · \(review.training.count)", systemImage: "dumbbell")
                    .font(.headline)
            }
            if !review.lifts.isEmpty {
                Divider()
                DisclosureGroup("Matched lifts · \(review.lifts.count)") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Median daily heaviest standard sets at matching reps, base weight and reps in reserve (RIR).")
                            .font(.callout).foregroundStyle(.secondary)
                        ForEach(review.lifts.indices, id: \.self) { i in
                            let lift = review.lifts[i]
                            Divider()
                            Text(lift.name).font(.headline)
                            Text("\(lift.prior.display(2)) → \(lift.recent.display(2)) lb").bold()
                            let base = lift.base.map { $0.display(2) + " lb" } ?? "unreported"
                            Text("\(lift.reps.display()) reps · \(lift.rir?.display() ?? "—") RIR · Base \(base)")
                            Text("\(lift.priorN) → \(lift.recentN) dates" + (lift.limited ? " · Limited evidence" : ""))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }.padding(.top, 8)
                }
            }
        }.padding().panel()
    }
}

private struct CalendarMeasure: View {
    let key: String
    let metric: CalendarMetric
    let review: CalendarReview

    private var unit: String { metric.unit == "count" ? "steps" : metric.unit }
    private var precision: Int { Trend.precision(for: metric.unit) }

    private func value(_ amount: Double) -> String {
        unit == "h" ? Trend.duration(amount) : amount.display(precision) + " " + unit
    }

    private func delta(from prior: Double, to recent: Double) -> String {
        if unit == "h" {
            let minutes = (recent * 60).rounded() - (prior * 60).rounded()
            return minutes.display(0, signed: true) + " min"
        }
        let scale = Trend.displayScale(for: unit)
        let change = ((recent * scale).rounded(.toNearestOrEven) - (prior * scale).rounded(.toNearestOrEven)) / scale
        return change.display(precision, signed: true) + " " + (unit == "%" ? "percentage points" : unit)
    }

    var body: some View {
        let style = MetricStyle.forKey(key)
        VStack(alignment: .leading, spacing: 8) {
            let name = CardSettings.supported.contains(key) ? CardSettings.title(key, trend: nil) : metric.title
            Label { Text(name).font(.headline) } icon: { Image(systemName: style.icon).foregroundStyle(style.color) }
            if let average = metric.overall.average {
                Text(value(average)).font(.system(.title2, design: .rounded).bold())
            }
            if metric.compare, let prior = metric.prior.average, let recent = metric.recent.average {
                Text("\(value(prior)) → \(value(recent))  ·  \(delta(from: prior, to: recent))").font(.subheadline.bold())
            } else if !review.partial {
                Text("Snapshot · Too few days to compare").font(.callout).foregroundStyle(.secondary)
            }
            Canvas { context, size in
                let width = size.width / CGFloat(review.days)
                for day in metric.dates {
                    let offset = CGFloat(day.timeIntervalSince(review.start) / 86_400)
                    let rect = CGRect(x: offset * width, y: 0, width: width, height: size.height)
                    context.fill(Path(rect), with: .color(style.color), style: FillStyle(antialiased: false))
                }
            }
            .frame(height: 6)
            .background(.primary.opacity(0.09))
            .clipShape(Capsule())
            .accessibilityHidden(true)
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 6) {
                    Text(metric.source).bold()
                    if metric.withheld > 0 { Text("Withheld days · \(metric.withheld)") }
                    if !review.partial {
                        Text("\(Day.range(review.start, review.firstEnd)) · \(metric.prior.days)/\(review.half) days")
                        Text("\(Day.range(review.lastStart, review.end)) · \(metric.recent.days)/\(review.half) days")
                    }
                    CalendarDates(dates: metric.dates)
                }.font(.callout).padding(.top, 8)
            } label: {
                Text("\(metric.overall.days)/\(review.days) days logged · Source and dates")
                    .font(.callout)
                    .accessibilityLabel("\(name) · \(metric.overall.days) of \(review.days) days logged · Source and dates")
            }
        }.padding().panel()
    }
}

private struct CalendarDates: View {
    let dates: [Date]
    private static let month = Day.formatter("MMM")

    var body: some View {
        let groups = Dictionary(grouping: dates) { Day.calendar.component(.month, from: $0) }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(groups.keys.sorted(), id: \.self) { month in
                if let days = groups[month], let first = days.first {
                    let numbers = days.map { String(Day.calendar.component(.day, from: $0)) }
                    Text(Self.month.string(from: first) + " · " + numbers.joined(separator: ", "))
                }
            }
        }.font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }
}
