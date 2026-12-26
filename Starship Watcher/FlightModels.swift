import Foundation

struct StarshipFlight: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let missionName: String
    let summary: String
    let vehicle: String
    var status: LaunchStatus
    var launchDate: Date?
    let windowStart: Date?
    let windowEnd: Date?
    let launchSite: String
    let padName: String
    let probability: Int?
    let imageURL: URL?
    let webcastLive: Bool
    let sourceURL: URL?
    /// Best stream from Launch Library. Nil until a stream is listed.
    var webcastURL: URL? = nil
    /// False when Launch Library marks the date or time as a placeholder. Nil means unknown.
    var hasExactTime: Bool? = nil
    /// Launch Library's sequence for this flight. Nil until one is listed.
    var publishedMilestones: [FlightMilestone]? = nil
    /// How far to trust `launchDate`, as Launch Library's abbreviation: "MIN", "M", "Q2", "Y".
    var netPrecision: String? = nil
    /// Booster, then ship. Empty until assigned.
    var vehicles: [FlightVehicle]? = nil
    /// Editors' notes on this flight, newest first.
    var updates: [FlightUpdate]? = nil
    var failureReason: String? = nil
    /// Every stream Launch Library lists, best first.
    var streams: [FlightStream]? = nil
    /// Where the pad is, for the forecast. Nil when Launch Library doesn't say.
    var padLatitude: Double? = nil
    var padLongitude: Double? = nil
    /// Who took or owns `imageURL`, as Launch Library credits it. Nil when it doesn't say.
    var imageCredit: String? = nil

    /// Still the current flight: not long past NET, or still flying. A ship catch can be a day out.
    var isUpcoming: Bool {
        guard let launchDate else { return true }
        let now = Date.now
        return launchDate >= now.addingTimeInterval(-6 * 60 * 60) || isFlying(now: now)
    }

    /// Lifted off, no result yet, and not long past the last planned event. Launch Library only
    /// gives a result once the whole flight is over, which can be T+22h for a ship catch.
    func isFlying(now: Date) -> Bool {
        guard hasLiftedOff(now: now), !status.isFinal, let plannedEnd else { return false }
        return now <= plannedEnd.addingTimeInterval(2 * 60 * 60)
    }

    /// The last planned event, capped at T+48h so a bad offset in the feed can't keep a flight
    /// live (polling, screen awake) for weeks.
    var plannedEnd: Date? {
        guard let launchDate else { return nil }
        let lastEvent = timeline.compactMap(\.targetDate).max() ?? launchDate
        return min(max(lastEvent, launchDate), launchDate.addingTimeInterval(Self.maxFlightDuration))
    }

    static let maxFlightDuration: TimeInterval = 48 * 60 * 60

    /// Worth a ticking clock: confirmed Go, already flown, or an exact time with a date set.
    /// "To Be Confirmed" ticks only with a minute-precise time: SpaceX counts down to that target
    /// well before Launch Library moves to Go. Otherwise the date is a placeholder
    /// (e.g. "To Be Determined", NET midnight UTC).
    var hasFirmDate: Bool {
        guard launchDate != nil else { return false }
        if status.isGo || status.confirmsLiftoff { return true }
        if status.isTBC { return hasExactTime == true }
        return !status.isTBD && hasExactTime != false
    }

    var hasPublishedTimeline: Bool {
        publishedMilestones != nil
    }

    /// The published sequence when there is one, else the template. Published sequences start at
    /// propellant load, so the template's earlier watch markers stay in front.
    var timeline: [FlightEvent] {
        let template = FlightEvent.standardTemplate(relativeTo: launchDate)
        guard let milestones = publishedMilestones, let first = milestones.first else { return template }
        return template.filter { $0.offset < first.offset } + milestones.map { milestone in
            FlightEvent(
                title: milestone.title,
                targetDate: launchDate?.addingTimeInterval(milestone.offset),
                offset: milestone.offset,
                phase: milestone.phase
            )
        }
    }

    /// Liftoff confirmed by Launch Library's status or the viewer's own mark (`ManualLiftoff`).
    /// NET passing proves nothing: Starship often holds in the last minute and the status lags,
    /// so the timeline waits at the last pre-launch event instead of running on the device clock.
    func hasLiftedOff(now: Date) -> Bool {
        status.confirmsLiftoff
    }

    /// The latest event reached: past its target time and, after T0, only once liftoff is confirmed.
    func currentEventIndex(in events: [FlightEvent], now: Date) -> Int? {
        let liftedOff = hasLiftedOff(now: now)
        return events.lastIndex { event in
            guard let targetDate = event.targetDate, targetDate <= now else { return false }
            return event.phase == .preflight || liftedOff
        }
    }

    func currentEvent(now: Date) -> FlightEvent? {
        let events = timeline
        return currentEventIndex(in: events, now: now).map { events[$0] }
    }
}

extension Array where Element == StarshipFlight {
    var nextFlight: StarshipFlight? {
        filter(\.isUpcoming)
            .sorted { ($0.launchDate ?? .distantFuture) < ($1.launchDate ?? .distantFuture) }
            .first?
            .applyingManualLiftoff()
    }
}

struct LaunchStatus: Codable, Hashable {
    let name: String

    /// Launch Library: "Launch in Flight", "Payload Deployed", "Launch Successful", "Launch Failure",
    /// "Launch was a Partial Failure".
    var confirmsLiftoff: Bool {
        isInFlight || isFinal
    }

    /// Launch Library: "Launch in Flight", or "Payload Deployed": payload out, but the flight
    /// goes on (a ship catch can follow a day later).
    var isInFlight: Bool {
        let value = name.lowercased()
        return value.contains("flight") || value.contains("progress") || value.contains("deployed")
    }

    /// Launch Library: "Go for Launch".
    var isGo: Bool {
        name.lowercased().hasPrefix("go")
    }

    /// Launch Library: "To Be Determined".
    var isTBD: Bool {
        let value = name.lowercased()
        return value.contains("determined") || value.contains("tbd")
    }

    /// Launch Library: "To Be Confirmed". A target date, but not an official one.
    var isTBC: Bool {
        let value = name.lowercased()
        return value.contains("to be confirmed") || value == "tbc"
    }

    /// Launch Library: "On Hold".
    var isHold: Bool {
        name.lowercased().contains("hold")
    }

    /// Launch Library: "On Hold", "To Be Determined", "To Be Confirmed".
    var isHoldOrTBD: Bool {
        isTBD || isTBC || isHold
    }

    /// Launch Library: "Launch Successful". Not "Payload Deployed", which comes mid-flight.
    var isSuccess: Bool {
        name.lowercased().contains("success")
    }

    /// The flight is over, one way or the other.
    var isFinal: Bool {
        isSuccess || name.lowercased().contains("fail")
    }

    /// Any scrub or failure. Holds stay white.
    var isAlert: Bool {
        let value = name.lowercased()
        return value.contains("fail") || value.contains("scrub") || value.contains("abort")
    }
}

struct FlightVehicle: Codable, Hashable {
    /// "Booster 22", "Ship 42".
    let name: String
    /// This vehicle's nth flight. Boosters only.
    let flightNumber: Int?
    let details: String?
    let landingSummary: String?
    /// Nil until a landing attempt has an outcome.
    let landingSucceeded: Bool?
    /// "Booster" or "Ship". Nil in caches from older builds.
    var role: String? = nil
    /// How and where it is meant to come down: "Tower catch · Starbase". Nil when unlisted.
    var landingPlan: String? = nil
}

/// Something on the road to a launch: a static fire, a rollout, a wet dress rehearsal.
struct CampaignEvent: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    /// "Static Fire", "Rollout". Nil when Launch Library gives no type.
    let kind: String?
    let date: Date
    let summary: String?
}

struct FlightStream: Codable, Hashable {
    /// "SpaceX", "NASASpaceflight", or the site when no publisher is listed.
    let name: String
    let url: URL
}

struct FlightUpdate: Codable, Hashable {
    let date: Date
    let text: String
}

struct FlightMilestone: Codable, Hashable {
    let title: String
    /// Seconds from liftoff.
    let offset: TimeInterval
    let phase: FlightPhase
}

struct FlightEvent: Identifiable, Codable, Hashable {
    let id: UUID
    let title: String
    let targetDate: Date?
    /// Seconds from liftoff. Holds even when the date slips.
    let offset: TimeInterval
    let phase: FlightPhase

    init(id: UUID = UUID(), title: String, targetDate: Date?, offset: TimeInterval, phase: FlightPhase) {
        self.id = id
        self.title = title
        self.targetDate = targetDate
        self.offset = offset
        self.phase = phase
    }

    static func standardTemplate(relativeTo launchDate: Date?) -> [FlightEvent] {
        // Offsets follow SpaceX's published timelines for Starship V3 (Flights 12 and 13, 2026).
        // Post-SECO events assume the suborbital profile; orbital flights run much longer.
        let milestones: [(TimeInterval, String, FlightPhase)] = [
            (-24 * 60 * 60, "Launch watch", .preflight),
            (-8 * 60 * 60, "Road and pad clear", .preflight),
            (-60 * 60, "Livestream watch", .preflight),
            (-50 * 60, "Flight director poll", .preflight),
            (-39 * 60, "Propellant load", .preflight),
            (-21 * 60 - 30, "Engine chill", .preflight),
            (-30, "Go for launch", .preflight),
            (0, "Liftoff", .ascent),
            (45, "Max Q", .ascent),
            (2 * 60 + 22, "Booster engine cutoff", .ascent),
            (2 * 60 + 24, "Hot staging", .ascent),
            (2 * 60 + 30, "Boostback burn", .booster),
            (6 * 60 + 34, "Booster landing burn", .booster),
            // Catch or splashdown, so the booster lane ends on its outcome rather than a burn starting.
            (6 * 60 + 54, "Booster landing", .booster),
            (8 * 60 + 11, "Ship engine cutoff", .ship),
            (47 * 60 + 47, "Ship reentry", .ship),
            (65 * 60 + 8, "Landing flip", .ship),
            (65 * 60 + 26, "Ship splashdown", .ship)
        ]

        return milestones.map { offset, title, phase in
            FlightEvent(title: title, targetDate: launchDate?.addingTimeInterval(offset), offset: offset, phase: phase)
        }
    }
}

enum FlightPhase: String, Codable, CaseIterable {
    case preflight = "Preflight"
    case ascent = "Ascent"
    case booster = "Booster"
    case ship = "Ship"
}
