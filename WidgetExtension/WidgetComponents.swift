import SwiftUI
import WidgetKit

// Shared by the Home Screen widgets and the Live Activity. Everything stays white on black,
// red only for bad news, but with some depth: the app icon's glowing ship, a horizon, a lit rail.

/// The app icon's Starship V3 upper stage, from the icon's own artwork, with a faint halo
/// like the icon's glass edge. Size it by height.
struct StarshipMark: View {
    var color: Color = .white
    var glows = true

    var body: some View {
        // Template asset cropped tight to the ship, so it tints and sizes like a shape.
        Image("StarshipSilhouette")
            .resizable()
            .renderingMode(.template)
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(color)
            .shadow(color: color.opacity(glows ? 0.3 : 0), radius: 3)
            .accessibilityHidden(true)
    }
}

/// Black sky with a faint glow in the top corner.
struct SkyBackdrop: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                RadialGradient(
                    colors: [.white.opacity(0.09), .clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: max(geometry.size.width, geometry.size.height) * 0.8
                )
            }
        }
    }
}

/// Black sky over the curve of the Earth, as in the app icon, with a faint glow up top.
struct HorizonBackdrop: View {
    /// How far the horizon rises from the bottom edge, as a share of the height.
    var rise: CGFloat = 0.16

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let radius = max(size.width, size.height) * 1.6
            let crest = size.height * (1 - rise)

            ZStack {
                SkyBackdrop()
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.10), .white.opacity(0.02)],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.04)
                        )
                    )
                    .overlay {
                        Circle().strokeBorder(.white.opacity(0.38), lineWidth: 1)
                    }
                    .shadow(color: .white.opacity(0.28), radius: 10)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(x: size.width / 2, y: crest + radius)
            }
        }
        .clipped()
    }
}

/// The Home Screen widgets' picture: the horizon as a progress line running to the full stack
/// at its tower. Dotted with no firm date. Once there is one, it fills over the last week.
/// Drawn in the widget's content, not its background, which iOS removes in StandBy and the
/// tinted and clear Home Screen styles.
struct RoadToPad: View {
    let flight: StarshipFlight
    let now: Date
    /// Top of the horizon, as a share of the height.
    let crest: CGFloat
    /// How far the horizon drops from its top to the side edges, in points.
    let sag: CGFloat
    /// Centre of the stack, as a share of the width.
    let padX: CGFloat
    /// Ground to the tip of the tower, as a share of the height.
    let towerHeight: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let horizon = HorizonLine(crest: crest, sag: sag)
            let padCentre = size.width * padX
            let progress = flight.roadProgress(now: now)

            ZStack(alignment: .topLeading) {
                HorizonLine(crest: crest, sag: sag, isClosed: true)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.13), .white.opacity(0.03)],
                            startPoint: UnitPoint(x: 0.5, y: crest),
                            endPoint: .bottom
                        )
                    )

                if let progress {
                    // Stops just short of the launch mount until the clock runs out.
                    let end = progress < 1 ? (padCentre - max(14, size.height * towerHeight * 0.09)) * progress : padCentre
                    horizon.stroke(.white.opacity(0.28), lineWidth: 1.25)
                    horizon
                        .trim(from: 0, to: end / max(size.width, 1))
                        .stroke(flight.status.markColor, lineWidth: 2.5)
                    if progress < 1 {
                        Circle()
                            .fill(.white)
                            .frame(width: 8, height: 8)
                            .shadow(color: .white.opacity(0.7), radius: 4)
                            .position(x: end, y: horizon.y(at: end, in: size))
                    }
                } else {
                    horizon.stroke(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.25, lineCap: .round, dash: [1.5, 4.5]))
                }

                LaunchSiteMark(color: flight.status.markColor, showsStack: !flight.hasLiftedOff(now: now))
                    .frame(width: size.height * towerHeight * LaunchSiteMark.aspectRatio, height: size.height * towerHeight)
                    .position(
                        x: padCentre + size.height * towerHeight * LaunchSiteMark.aspectRatio * (0.5 - LaunchSiteMark.stackCentre),
                        y: horizon.y(at: padCentre, in: size) - size.height * towerHeight / 2 + 0.5
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

/// Ship on booster beside the launch tower. The two assets share one canvas, so they line up.
private struct LaunchSiteMark: View {
    /// Width over height of both assets.
    static let aspectRatio: CGFloat = 460 / 2052
    /// The stack's centre line, as a share of the width.
    static let stackCentre: CGFloat = 108 / 460

    let color: Color
    /// False once it has flown: an empty pad.
    let showsStack: Bool

    var body: some View {
        ZStack {
            Image("LaunchTower")
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(.white.opacity(0.55))
            if showsStack {
                Image("FullStack")
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(color)
                    .shadow(color: color.opacity(0.3), radius: 3)
            }
        }
    }
}

/// A shallow curve across the full width. Closed, it is the ground below.
private struct HorizonLine: Shape {
    let crest: CGFloat
    let sag: CGFloat
    var isClosed = false

    func path(in rect: CGRect) -> Path {
        let top = rect.height * crest
        var path = Path()
        path.move(to: CGPoint(x: 0, y: top + sag))
        // The control point sits as far above the crest as the edges sit below it.
        path.addQuadCurve(to: CGPoint(x: rect.width, y: top + sag), control: CGPoint(x: rect.width / 2, y: top - sag))
        if isClosed {
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
            path.closeSubpath()
        }
        return path
    }

    func y(at x: CGFloat, in size: CGSize) -> CGFloat {
        let fromCentre = 2 * x / max(size.width, 1) - 1
        return size.height * crest + sag * fromCentre * fromCentre
    }
}

extension StarshipFlight {
    /// 0 a week or more before launch, 1 at launch. Nil without a firm date: there's nothing to measure.
    func roadProgress(now: Date) -> Double? {
        guard hasFirmDate, let launchDate else { return nil }
        let week: TimeInterval = 7 * 24 * 60 * 60
        return min(max(1 - launchDate.timeIntervalSince(now) / week, 0), 1)
    }
}

/// Status as a capsule: solid white when all is well, solid red for bad news, outlined while unsettled.
struct StatusBadge: View {
    let status: LaunchStatus

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let style = BadgeStyle(status: status, isFullColor: renderingMode == .fullColor)
        Text(status.shortName)
            .caps(.caption2, color: style.foreground, tracking: 1.5)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background { Capsule().fill(style.fill) }
            .overlay { Capsule().strokeBorder(style.stroke, lineWidth: 1) }
            .fixedSize()
    }
}

private struct BadgeStyle {
    let foreground: Color
    let fill: Color
    let stroke: Color

    init(foreground: Color, fill: Color, stroke: Color) {
        self.foreground = foreground
        self.fill = fill
        self.stroke = stroke
    }

    init(status: LaunchStatus, isFullColor: Bool) {
        // Tinted and vibrant modes flatten colour, so a filled badge would lose its text.
        if !isFullColor {
            self.init(foreground: .white, fill: .clear, stroke: .white.opacity(0.6))
        } else if status.isAlert {
            self.init(foreground: .black, fill: Theme.alert, stroke: .clear)
        } else if status.isGo || status.isSuccess || status.confirmsLiftoff {
            self.init(foreground: .black, fill: .white, stroke: .clear)
        } else {
            self.init(foreground: .white, fill: .clear, stroke: .white.opacity(0.5))
        }
    }
}

/// Preflight, ascent, booster, ship. Lit segments glow. Equal steps, as in the app's stage tracker.
struct PhaseRailView: View {
    let fills: [FlightPhase: Double]
    var isAlert = false
    var showsLabels = true

    var body: some View {
        let tint = isAlert ? Theme.alert : Color.white
        HStack(alignment: .top, spacing: 6) {
            ForEach(FlightPhase.allCases, id: \.self) { phase in
                let fill = fills[phase] ?? 0
                VStack(alignment: .leading, spacing: 5) {
                    Capsule()
                        .fill(Theme.hairline)
                        .frame(height: 3)
                        .overlay {
                            Capsule()
                                .fill(tint)
                                .scaleEffect(x: fill, y: 1, anchor: .leading)
                                .shadow(color: tint.opacity(fill > 0 ? 0.7 : 0), radius: 3)
                        }
                    if showsLabels {
                        Text(phase.rawValue)
                            .railLabel(isLit: fill > 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// One fixed size for all four rail labels. Scaling each to fit made "Preflight" shrink
    /// beside a full-size "Ship".
    func railLabel(isLit: Bool) -> some View {
        self
            .font(.system(size: 9, weight: .medium))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(isLit ? Color.white : Theme.tertiary)
            .lineLimit(1)
            .allowsTightening(true)
    }
}

extension LaunchStatus {
    /// Ship and rail colour.
    var markColor: Color {
        isAlert ? Theme.alert : .white
    }
}
