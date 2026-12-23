import SwiftUI

/// Live stage of a launch: where it is, how far along, and what comes next.
struct StageTracker: View {
    let flight: StarshipFlight
    let now: Date
    /// When Launch Library was last asked. Shown near launch, where trust depends on freshness.
    var checked: Date? = nil

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let progress = flight.progress(now: now)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Stage").caps(color: Theme.secondary)
                Spacer()
                Text("Planned times").caps(.caption2, color: Theme.tertiary, tracking: 1.5)
            }

            if let title = progress.title {
                Text(title)
                    .caps(.title3.weight(.light), color: progress.isAlert ? Theme.alert : .white, tracking: 3)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.4), value: title)
            }

            PhaseRail(progress: progress, showsLabels: !typeSize.isAccessibilitySize)

            if !progress.upcoming.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(progress.upcoming) { event in
                        UpcomingEventRow(event: event, isPerVehicle: progress.upcoming.count > 1, now: now)
                    }
                }
            }

            if let checked {
                Text("Status checked \(Self.ageText(since: checked, now: now))")
                    .caps(.caption2, color: Theme.tertiary, tracking: 1.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // One tap on the wrist per event. Nothing for refreshes.
        .sensoryFeedback(.impact(weight: .medium), trigger: progress.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Estimated stage: \(progress.title ?? "Awaiting liftoff")")
        .accessibilityValue(progress.upcoming.map { "Next: \($0.title)" }.joined(separator: ". "))
    }
}

extension StageTracker {
    fileprivate static func ageText(since date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        return minutes < 1 ? "just now" : "\(minutes) min ago"
    }
}

/// Equal steps, because preflight alone spans a day. Booster and ship overlap in reality,
/// so the rows below the rail track them side by side.
private struct PhaseRail: View {
    let progress: MissionProgress
    let showsLabels: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(FlightPhase.allCases, id: \.self) { phase in
                    let fill = progress.fills[phase] ?? 0
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 2)
                        .overlay {
                            Rectangle()
                                .fill(progress.isAlert ? Theme.alert : .white)
                                .scaleEffect(x: fill, y: 1, anchor: .leading)
                                .animation(.linear(duration: 1), value: fill)
                        }
                }
            }
            if showsLabels {
                // Tightens or shrinks the row as one. Scaling each label to fit left the
                // longest smaller and higher than the rest.
                ViewThatFits(in: .horizontal) {
                    labels(tracking: 1)
                    labels(tracking: 0)
                    labels(tracking: 0).dynamicTypeSize(.large)
                }
            }
        }
    }

    private func labels(tracking: CGFloat) -> some View {
        HStack(spacing: 6) {
            ForEach(FlightPhase.allCases, id: \.self) { phase in
                // Every column is as wide as the longest label, so the row fits only if all do.
                ZStack(alignment: .leading) {
                    ForEach(FlightPhase.allCases, id: \.self) { other in
                        Text(other.rawValue)
                            .caps(.caption2, color: (progress.fills[phase] ?? 0) > 0 ? .white : Theme.tertiary, tracking: tracking)
                            .lineLimit(1)
                            .opacity(other == phase ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct UpcomingEventRow: View {
    let event: FlightEvent
    let isPerVehicle: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            AdaptiveRow(spacing: 12) {
                Text(isPerVehicle ? event.phase.rawValue : "Next")
                    .caps(.caption2, color: Theme.secondary, tracking: 1.5)
                Spacer(minLength: 0)
                if let target = event.targetDate, let remaining = Countdown.remaining(to: target, now: now) {
                    Text("In \(remaining)")
                        .caps(.caption, color: Theme.secondary, tracking: 1)
                        .monospacedDigit()
                }
            }
            // Its own line: beside the label and time, long names wrapped to four.
            Text(title)
                .caps(.caption, tracking: 1)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Ship engine cutoff" under a SHIP label reads as "Engine cutoff".
    private var title: String {
        guard isPerVehicle else { return event.title }
        let rest = event.title.replacing("\(event.phase.rawValue) ", with: "")
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }
}

#Preview {
    let flight = StarshipFlight(
        id: "preview", name: "Starship | Flight 15", missionName: "Flight 15", summary: "", vehicle: "Starship",
        status: LaunchStatus(name: "Launch in Flight"), launchDate: .now.addingTimeInterval(-150), windowStart: nil,
        windowEnd: nil, launchSite: "Starbase", padName: "Pad 2", probability: nil, imageURL: nil, webcastLive: true,
        sourceURL: nil
    )
    StageTracker(flight: flight, now: .now)
        .padding(Theme.gutter)
        .background(.black)
}
