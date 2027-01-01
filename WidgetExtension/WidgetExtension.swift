import AppIntents
import WidgetKit
import SwiftUI

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StarshipWidgetEntry {
        StarshipWidgetEntry(date: .now, configuration: ConfigurationAppIntent(), flight: .preview)
    }

    func snapshot(for configuration: ConfigurationAppIntent, in context: Context) async -> StarshipWidgetEntry {
        StarshipWidgetEntry(date: .now, configuration: configuration, flight: FlightCache.nextFlight ?? .preview)
    }

    func timeline(for configuration: ConfigurationAppIntent, in context: Context) async -> Timeline<StarshipWidgetEntry> {
        // The app keeps the shared cache fresh (and reloads widgets when it does), so the widget
        // only hits the network itself before the app has ever loaded data.
        var flight = FlightCache.nextFlight
        if flight == nil {
            flight = (try? await LaunchLibraryClient().fetchStarshipFlights(includePrevious: false))?.nextFlight
        }

        let now = Date()
        let reloadDate = now.addingTimeInterval(60 * 60)
        // "T-1D 12H" needs a fresh entry each hour, and the timer text ticks on its own.
        // The large widget's stage changes at each event, and the pin button appears at T-4h.
        var dates = stride(from: 0, to: 60, by: 15).map { now.addingTimeInterval(TimeInterval($0 * 60)) }
        if let flight, flight.hasFirmDate, let launchDate = flight.launchDate {
            dates += flight.timeline.compactMap(\.targetDate) + [launchDate.addingTimeInterval(-4 * 60 * 60)]
        }
        let entries = dates
            .filter { $0 >= now && $0 < reloadDate }
            .sorted()
            .map { StarshipWidgetEntry(date: $0, configuration: configuration, flight: flight) }
        return Timeline(entries: entries, policy: .after(reloadDate))
    }
}

struct StarshipWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: ConfigurationAppIntent
    /// Nil only when nothing is cached and the network failed.
    let flight: StarshipFlight?
}

struct WidgetExtensionEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StarshipWidgetEntry

    var body: some View {
        Group {
            if let flight = entry.flight {
                switch family {
                case .systemSmall:
                    SmallStarshipWidget(flight: flight, now: entry.date)
                        .modifier(PadTypeLimit())
                case .systemLarge:
                    LargeStarshipWidget(flight: flight, now: entry.date)
                        .modifier(PadTypeLimit(roomyHeight: 360))
                case .accessoryInline:
                    Text("\(flight.shortName) \(clockText(for: flight, now: entry.date))")
                case .accessoryRectangular:
                    AccessoryStarshipWidget(flight: flight, now: entry.date)
                default:
                    MediumStarshipWidget(flight: flight, now: entry.date)
                        .modifier(PadTypeLimit())
                }
            } else {
                Text("No data").caps(.caption, color: Theme.secondary)
            }
        }
        .containerBackground(for: .widget) {
            switch family {
            case .systemSmall, .systemMedium, .systemLarge:
                SkyBackdrop()
            default:
                Color.black
            }
        }
    }
}

/// The Home Screen layouts are set out around the horizon, so there's only so much room for
/// text to grow, and none on phones with shorter widgets.
struct PadTypeLimit: ViewModifier {
    var roomyHeight: CGFloat = 165

    func body(content: Content) -> some View {
        GeometryReader { geometry in
            content.dynamicTypeSize(...(geometry.size.height < roomyHeight ? DynamicTypeSize.large : .xLarge))
        }
    }
}

struct SmallStarshipWidget: View {
    let flight: StarshipFlight
    let now: Date

    @ScaledMetric(relativeTo: .title) private var clockSize: CGFloat = 28

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoadToPad(flight: flight, now: now, crest: 0.585, sag: 4, padX: 0.72, towerHeight: 0.52)

            VStack(alignment: .leading, spacing: 8) {
                Text(flight.widgetName)
                    .caps(.caption2, tracking: 1)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                // The clock covers Go and TBD. Holds, scrubs and results need saying.
                if flight.showsWidgetBadge, !flight.status.isTBD {
                    StatusBadge(status: flight.status)
                }
            }
            .frame(width: 94, alignment: .leading)
            .padding([.top, .leading], 16)

            VStack(alignment: .leading, spacing: 0) {
                Text(caption)
                    .caps(.caption2, color: Theme.secondary, tracking: 0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                WidgetClock(flight: flight, now: now, font: .system(size: clockSize))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    /// The date while counting down, since the clock says the rest. Otherwise what the clock means.
    private var caption: String {
        if case .countdown = flight.clock(now: now) { return flight.widgetDateText(now: now) }
        return flight.clockTitle(now: now)
    }
}

struct MediumStarshipWidget: View {
    let flight: StarshipFlight
    let now: Date

    @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 44

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoadToPad(flight: flight, now: now, crest: 0.72, sag: 8, padX: 0.842, towerHeight: 0.66)

            VStack(alignment: .leading, spacing: 0) {
                FlightNameText(flight: flight)
                    .padding(.bottom, 6)
                ClockLabel(flight: flight, now: now)
                WidgetClock(flight: flight, now: now, font: .system(size: clockSize))
            }
            .padding(.top, 15)
            .padding(.leading, 16)
            .padding(.trailing, 76)

            HStack(spacing: 8) {
                if flight.hasFirmDate {
                    Text(flight.widgetDateText(now: now))
                        .caps(.caption2, tracking: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    SiteText(flight: flight)
                }
                Spacer(minLength: 0)
                if flight.showsWidgetBadge {
                    StatusBadge(status: flight.status)
                }
                if flight.canPinCountdown(now: now) {
                    StartCountdownButton(flight: flight, now: now)
                } else if flight.hasFirmDate, !flight.showsWidgetBadge {
                    SiteText(flight: flight)
                }
            }
            .frame(height: 24)
            .padding(.horizontal, 16)
            .padding(.bottom, 9)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

struct LargeStarshipWidget: View {
    let flight: StarshipFlight
    let now: Date

    @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 52

    private static let crest: CGFloat = 0.6
    private static let sag: CGFloat = 7

    var body: some View {
        GeometryReader { geometry in
            let ground = geometry.size.height * Self.crest + Self.sag

            RoadToPad(flight: flight, now: now, crest: Self.crest, sag: Self.sag, padX: 0.8, towerHeight: 0.54)

            sky
                .padding(.top, 20)
                .padding(.leading, 20)
                .padding(.trailing, 92)
                .frame(height: ground - Self.sag, alignment: .top)

            brief
                .padding(.horizontal, 20)
                .padding(.top, 9)
                .padding(.bottom, 14)
                .frame(height: geometry.size.height - ground, alignment: .top)
                .offset(y: ground)
        }
    }

    /// Above the horizon: what, when and where.
    private var sky: some View {
        VStack(alignment: .leading, spacing: 4) {
            FlightNameText(flight: flight)
                .padding(.bottom, 6)
            ClockLabel(flight: flight, now: now)
            WidgetClock(flight: flight, now: now, font: .system(size: clockSize), minimumScale: 0.4)
                .padding(.bottom, 4)
            if flight.hasFirmDate {
                Text(flight.widgetDateText(now: now))
                    .caps(.caption2, tracking: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            SiteText(flight: flight)
            Text(flight.padName)
                .caps(.caption2, color: Theme.tertiary, tracking: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    /// Below it: the status and what the mission is, or the stages once launch is close.
    private var brief: some View {
        let isActive = flight.isInActiveWindow(now: now)
        let progress = flight.progress(now: now)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(isActive ? progress.title ?? flight.status.displayName : flight.status.displayName)
                    .caps(.caption, color: flight.status.markColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                // The stage title takes the status's place, and the clock only speaks for Go.
                if isActive, flight.status.isTBC {
                    StatusBadge(status: flight.status)
                }
                StartCountdownButton(flight: flight, now: now)
            }
            .frame(height: 24)

            if isActive {
                PhaseRailView(fills: progress.fills, isAlert: progress.isAlert)
                WidgetStage(progress: progress)
            } else {
                Text(flight.summary)
                    .font(.footnote.weight(.light).leading(.tight))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(5)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What comes next on the large widget. System-drawn timers aside, a snapshot, so no live remaining time.
private struct WidgetStage: View {
    let progress: MissionProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(progress.upcoming) { event in
                HStack(spacing: 12) {
                    Text(event.offsetText)
                        .font(.caption.weight(.light).monospacedDigit())
                    Text(event.title)
                        .font(.caption.weight(.light))
                }
                .foregroundStyle(Theme.secondary)
            }
        }
    }
}

struct AccessoryStarshipWidget: View {
    let flight: StarshipFlight
    let now: Date

    var body: some View {
        HStack(spacing: 8) {
            StarshipMark(glows: false)
                .frame(height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(flight.shortName)
                    .font(.caption.weight(.light))
                    .textCase(.uppercase)
                    .tracking(1.5)
                    .lineLimit(1)
                clockText(for: flight, now: now)
                    .font(.headline.weight(.light).monospacedDigit())
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct FlightNameText: View {
    let flight: StarshipFlight

    var body: some View {
        Text(flight.widgetName)
            .caps(.caption, color: Theme.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// "Liftoff in" above the clock, so a bare number reads as an instrument.
private struct ClockLabel: View {
    let flight: StarshipFlight
    let now: Date

    var body: some View {
        Text(flight.clockTitle(now: now))
            .caps(.caption2, color: Theme.tertiary, tracking: 1.5)
            .lineLimit(1)
    }
}

/// "Kennedy Space Center". The pad only fits on the large widget, on its own line.
private struct SiteText: View {
    let flight: StarshipFlight

    var body: some View {
        Text(flight.siteName)
            .caps(.caption2, color: Theme.secondary, tracking: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

private struct WidgetClock: View {
    let flight: StarshipFlight
    let now: Date
    let font: Font
    /// Low enough for "Awaiting liftoff" to fit on one line.
    var minimumScale: CGFloat = 0.5

    var body: some View {
        clock
            .font(font.weight(.light).monospacedDigit())
            .textCase(.uppercase)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(minimumScale)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The label above already says "No earlier than", so a soft date drops its "NET".
    private var clock: Text {
        if case .net(let text) = flight.clock(now: now) {
            return Text(text.replacing("NET ", with: ""))
        }
        return clockText(for: flight, now: now)
    }
}

/// Starts the Live Activity in place. Only from T-4h: iOS ends an activity 8 hours after it
/// starts, and it has to outlast the flight and any holds.
private struct StartCountdownButton: View {
    let flight: StarshipFlight
    let now: Date

    var body: some View {
        if flight.canPinCountdown(now: now) {
            Button(intent: StartLaunchCountdownIntent()) {
                Label("Pin", systemImage: "pin")
                    .caps(.caption2, tracking: 2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background { Capsule().fill(.white.opacity(0.16)) }
                    .overlay { Capsule().strokeBorder(.white.opacity(0.34), lineWidth: 0.5) }
            }
            .buttonStyle(.plain)
        }
    }
}

struct WidgetExtension: Widget {
    let kind: String = "WidgetExtension"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigurationAppIntent.self, provider: Provider()) { entry in
            WidgetExtensionEntryView(entry: entry)
        }
        .configurationDisplayName("Starship Countdown")
        .description("Track the next Starship flight from your Home Screen or StandBy.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

/// Widgets are snapshots: under a day out, use system timer text so it ticks every second.
/// Further out, whole days/hours are fine since the timeline has an entry every 15 minutes.
func clockText(for flight: StarshipFlight, now: Date) -> Text {
    switch flight.clock(now: now) {
    case .net(let text):
        return Text(text)
    case .awaitingLiftoff:
        return Text("Awaiting liftoff")
    case .elapsed(let date):
        return Text("T+\(Text(date, style: .timer))")
    case .countdown(let date):
        let remaining = Int(date.timeIntervalSince(now))
        if remaining < 86_400 {
            return Text("T-\(Text(timerInterval: now...date, countsDown: true))")
        }
        return Text(String(format: "T-%dD %02dH", remaining / 86_400, remaining / 3_600 % 24))
    }
}

extension StarshipFlight {
    /// `shortName` without a trailing note in brackets, which a widget has no room for.
    var widgetName: String {
        guard shortName.hasSuffix(")"), let bracket = shortName.range(of: " (", options: .backwards) else { return shortName }
        return String(shortName[..<bracket.lowerBound])
    }

    /// What the clock is showing, so a bare number reads as an instrument.
    func clockTitle(now: Date) -> String {
        switch clock(now: now) {
        case .net: launchDate == nil ? "Target" : "No earlier than"
        case .countdown: "Liftoff in"
        case .awaitingLiftoff: "Countdown"
        case .elapsed: "Mission time"
        }
    }

    /// "Today, 8:30 AM" on the day, else "Sat, Jan 16, 8:30 AM".
    func widgetDateText(now: Date) -> String {
        guard hasFirmDate, let launchDate, Calendar.current.isDate(launchDate, inSameDayAs: now) else {
            return dateText(usesUTC: false)
        }
        return "Today, \(launchDate.formatted(date: .omitted, time: .shortened))"
    }

    /// A ticking clock already says Go, so only the other statuses get a badge.
    var showsWidgetBadge: Bool { !status.isGo }

    /// From T-4h: iOS ends a Live Activity 8 hours after it starts.
    func canPinCountdown(now: Date) -> Bool {
        guard hasFirmDate, let launchDate, launchDate > now else { return false }
        return launchDate.timeIntervalSince(now) <= 4 * 60 * 60
    }

    /// Soft date and a long name, for previews.
    fileprivate static let previewSoftDate = StarshipFlight(
        id: "preview-soft", name: "Starship | Starlink Group 30-1 (Sample)", missionName: "Starlink Group 30-1",
        summary: "Sample flight.", vehicle: "Starship",
        status: LaunchStatus(name: "To Be Determined"), launchDate: .now.addingTimeInterval(30 * 24 * 60 * 60),
        windowStart: nil, windowEnd: nil, launchSite: "Kennedy Space Center, FL, USA", padName: "Launch Complex 39A",
        probability: nil, imageURL: nil, webcastLive: false, sourceURL: nil, netPrecision: "M"
    )

    /// Sample for the widget gallery.
    static let preview = StarshipFlight(
        id: "preview", name: "Starship | Flight 15", missionName: "Flight 15",
        summary: "Next Starship flight test from Starbase.", vehicle: "Starship",
        status: LaunchStatus(name: "Go for Launch"), launchDate: .now.addingTimeInterval(26 * 60 * 60),
        windowStart: nil, windowEnd: nil, launchSite: "Starbase", padName: "Pad 2", probability: nil,
        imageURL: nil, webcastLive: false, sourceURL: nil
    )
}

extension ConfigurationAppIntent {
    fileprivate static var previewIntent: ConfigurationAppIntent {
        ConfigurationAppIntent()
    }
}

#Preview(as: .systemSmall) {
    WidgetExtension()
} timeline: {
    StarshipWidgetEntry(date: .now, configuration: .previewIntent, flight: .preview)
    StarshipWidgetEntry(date: .now, configuration: .previewIntent, flight: .previewSoftDate)
    StarshipWidgetEntry(date: .now.addingTimeInterval(25 * 60 * 60), configuration: .previewIntent, flight: .preview)
}

#Preview(as: .systemMedium) {
    WidgetExtension()
} timeline: {
    StarshipWidgetEntry(date: .now, configuration: .previewIntent, flight: .preview)
    StarshipWidgetEntry(date: .now, configuration: .previewIntent, flight: .previewSoftDate)
    StarshipWidgetEntry(date: .now.addingTimeInterval(25 * 60 * 60), configuration: .previewIntent, flight: .preview)
}

#Preview(as: .systemLarge) {
    WidgetExtension()
} timeline: {
    StarshipWidgetEntry(date: .now, configuration: .previewIntent, flight: .preview)
    StarshipWidgetEntry(date: .now, configuration: .previewIntent, flight: .previewSoftDate)
    StarshipWidgetEntry(date: .now.addingTimeInterval(25 * 60 * 60), configuration: .previewIntent, flight: .preview)
}
