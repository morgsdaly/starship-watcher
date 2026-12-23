import Foundation

/// A completed flight's result, independent of its preflight mission description.
struct MissionBrief {
    let flight: StarshipFlight

    private static let photoCardDuration: TimeInterval = 7 * 24 * 60 * 60
    private static let flight16ID = "82873f6f-dc68-46bd-a3cb-456a3871ed27"

    static func latest(
        in flights: [StarshipFlight],
        nextFlight: StarshipFlight?,
        now: Date
    ) -> MissionBrief? {
        if let nextFlight {
            if nextFlight.isMock || (!nextFlight.status.isFinal && nextFlight.status.confirmsLiftoff) {
                return nil
            }
            if nextFlight.hasFirmDate, !nextFlight.status.isHold,
               let launchDate = nextFlight.launchDate, launchDate > now {
                return nil
            }
        }

        return flights.lazy
            .filter { $0.status.isFinal && !$0.isMock && ($0.launchDate ?? .distantFuture) <= now }
            .max { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) }
            .map(MissionBrief.init(flight:))
    }

    func showsPhoto(now: Date) -> Bool {
        guard let launchDate = flight.launchDate else { return false }
        return now.timeIntervalSince(launchDate) < Self.photoCardDuration
    }

    var headline: String {
        if isFlight16DoubleCatch { return "First double catch" }
        return flight.status.isSuccess ? "Mission complete" : flight.status.shortName
    }

    var summary: String? {
        if isFlight16DoubleCatch {
            return "SpaceX recovered both stages of an orbital launch system on the same flight for the first time."
        }
        return flight.failureReason
    }

    var replayURL: URL? {
        if isFlight16DoubleCatch {
            return URL(string: "https://x.com/i/broadcasts/2YRrVkRznZoApm")
        }
        return flight.mainStreamURL
    }

    var coverageURL: URL? {
        guard isFlight16DoubleCatch else { return nil }
        return URL(string: "https://www.teslarati.com/spacex-completes-first-ever-double-catch-starship-booster-16/")
    }

    struct Outcome: Identifiable {
        let id: String
        let label: String
        let vehicle: String?
        let result: String
    }

    var outcomes: [Outcome] {
        var results = (flight.vehicles ?? []).compactMap { vehicle -> Outcome? in
            guard let succeeded = vehicle.landingSucceeded else { return nil }
            let result: String
            if !succeeded {
                result = "Recovery unsuccessful"
            } else if isFlight16DoubleCatch, vehicle.role == "Booster" || vehicle.role == "Ship" {
                result = "Tower catch"
            } else {
                result = vehicle.landingPlan?.components(separatedBy: " · ").first ?? "Landing successful"
            }
            let role = vehicle.role
            return Outcome(id: "\(role ?? "")-\(vehicle.name)", label: role ?? vehicle.name,
                           vehicle: role == nil ? nil : vehicle.name, result: result)
        }
        if isFlight16DoubleCatch {
            results.append(Outcome(id: "payload", label: "Starlink", vehicle: "V3", result: "24 deployed"))
        }
        return results
    }

    // The landing feed records these as returns to the launch site. The linked coverage
    // confirms that they were tower catches and that this was the first double catch.
    private var isFlight16DoubleCatch: Bool {
        guard flight.id == Self.flight16ID, flight.status.isSuccess, let vehicles = flight.vehicles else { return false }
        return vehicles.contains { $0.role == "Booster" && $0.landingSucceeded == true }
            && vehicles.contains { $0.role == "Ship" && $0.landingSucceeded == true }
    }
}
