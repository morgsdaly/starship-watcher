import SwiftUI

struct FlightsView: View {
    let repository: FlightRepository
    let usesUTC: Bool

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .blackScreen()
                .navigationTitle("FLIGHTS")
                .refreshingToolbar(isLoading: repository.isLoading)
        }
    }

    @ViewBuilder
    private var content: some View {
        if repository.isFirstLoad {
            FirstLoadView()
        } else if repository.flights.isEmpty {
            NoDataView(isLoading: repository.isLoading) {
                await repository.refresh(minInterval: 0)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ProgrammeStatsView(stats: ProgrammeStats(flights: repository.flights))
                        .padding(.top, 24)
                    FlightSection(title: "Upcoming", flights: repository.flights.filter(\.isUpcoming), allFlights: repository.flights, usesUTC: usesUTC)
                    FlightSection(title: "Previous", flights: repository.pastFlights, allFlights: repository.flights, usesUTC: usesUTC, showsYear: true)
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 24)
            }
            .refreshable {
                await repository.refresh(minInterval: 60)
            }
        }
    }
}

private struct FlightSection: View {
    let title: String
    let flights: [StarshipFlight]
    let allFlights: [StarshipFlight]
    let usesUTC: Bool
    var showsYear = false

    var body: some View {
        if !flights.isEmpty {
            Text(title)
                .caps(.caption, color: Theme.tertiary)
                .padding(.top, 24)
                .padding(.bottom, 6)

            ForEach(flights) { flight in
                NavigationLink {
                    FlightDetailView(flight: flight, allFlights: allFlights, usesUTC: usesUTC)
                } label: {
                    FlightRow(flight: flight, usesUTC: usesUTC, showsYear: showsYear)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct FlightRow: View {
    let flight: StarshipFlight
    let usesUTC: Bool
    let showsYear: Bool

    var body: some View {
        AdaptiveRow {
            VStack(alignment: .leading, spacing: 5) {
                Text(flight.shortName)
                    .caps(.subheadline.weight(.light), tracking: 1.5)
                    .multilineTextAlignment(.leading)
                Text(flight.dateText(usesUTC: usesUTC, year: showsYear))
                    .caps(.caption2, color: Theme.secondary, tracking: 1)
                if let vehicles = flight.vehicles, !vehicles.isEmpty {
                    Text(vehicles.map(\.name).joined(separator: " · "))
                        .caps(.caption2, color: Theme.tertiary, tracking: 1)
                }
            }
            Spacer(minLength: 0)
            Text(flight.status.shortName)
                .caps(.caption2, color: flight.status.isAlert ? Theme.alert : Theme.secondary, tracking: 1)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
        .contentShape(Rectangle())
    }
}

struct FlightDetailView: View {
    let flight: StarshipFlight
    let allFlights: [StarshipFlight]
    let usesUTC: Bool

    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let imageURL = flight.imageURL {
                    // Clear until it loads, so a missing photo leaves no grey box.
                    Color.clear
                        .frame(height: 210)
                        .overlay {
                            AsyncImage(url: imageURL) { phase in
                                if let image = phase.image {
                                    image
                                        .resizable()
                                        .scaledToFill()
                                }
                            }
                        }
                        .clipped()
                        .padding(.horizontal, -Theme.gutter)
                        .accessibilityHidden(true)
                    if let credit = flight.imageCredit {
                        Text("Photo: \(credit)")
                            .font(.caption2.weight(.light))
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, -20)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(flight.shortName)
                        .caps(.title2.weight(.light), tracking: 3)
                    Text(flight.status.displayName)
                        .caps(color: flight.status.color)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(flight.dateText(usesUTC: usesUTC, year: true))
                    Text(flight.placeText)
                    Text(flight.vehicle)
                }
                .caps(.caption, color: Theme.secondary, tracking: 1.5)

                if flight.status.isFinal {
                    MissionBriefSection(brief: MissionBrief(flight: flight))
                    DisclosureGroup("Original mission plan") {
                        missionDescription
                            .padding(.top, 8)
                    }
                    .tint(.white)
                } else {
                    missionDescription

                    if let webcastURL = flight.mainStreamURL {
                        // Matches Mission Brief's Watch replay.
                        Button { openURL(webcastURL) } label: {
                            Label(flight.isUpcoming ? "Webcast" : "Watch replay", systemImage: "play.fill")
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.white)
                    }
                }

                FlightFacts(flight: flight, usesUTC: usesUTC, allFlights: allFlights,
                            showsFailureReason: !flight.status.isFinal)
            }
            .padding(Theme.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .blackScreen()
        .navigationBarTitleDisplayMode(.inline)
    }

    private var missionDescription: some View {
        Text(flight.summary)
            .font(.body.weight(.light))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
    }
}
