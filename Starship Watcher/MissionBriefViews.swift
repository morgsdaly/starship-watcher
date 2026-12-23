import SwiftUI

struct MissionBriefCard: View {
    let brief: MissionBrief
    let showsPhoto: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var thumbnail: UIImage?

    private let shape = RoundedRectangle(cornerRadius: 18)
    private let thumbnailWidth: CGFloat = 86

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(flightLabel) · Mission brief")
                    .caps(.caption2, color: Theme.secondary, tracking: 1.1)
                    .lineLimit(1)
                Text(brief.headline)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondary)
                .accessibilityHidden(true)
        }
        .padding(.leading, includesThumbnail ? thumbnailWidth - 7 : 15)
        .padding(.trailing, 15)
        .padding(.vertical, 9)
        .frame(minHeight: includesThumbnail ? 76 : 52)
        .background(alignment: .leading) {
            if thumbnailURL != nil, let thumbnail {
                GeometryReader { geometry in
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
                .frame(width: thumbnailWidth)
                .mask {
                    LinearGradient(
                        stops: [.init(color: .black, location: 0.53), .init(color: .clear, location: 1)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
                .accessibilityHidden(true)
            }
        }
        .clipShape(shape)
        .contentShape(shape)
        .glassEffect(.regular.tint(.black.opacity(0.28)).interactive(), in: shape)
        .accessibilityElement(children: .combine)
        .task(id: thumbnailURL) {
            guard let url = thumbnailURL else {
                thumbnail = nil
                return
            }
            let image = await BackdropImageLoader.shared.image(for: url)
            guard !Task.isCancelled else { return }
            thumbnail = image
        }
    }

    private var includesThumbnail: Bool {
        thumbnailURL != nil && thumbnail != nil
    }

    private var thumbnailURL: URL? {
        showsPhoto && !typeSize.isAccessibilitySize ? brief.flight.imageURL : nil
    }

    private var flightLabel: String {
        let name = brief.flight.shortName
        guard let range = name.range(of: #"\bFlight [0-9]+\b"#, options: [.regularExpression, .caseInsensitive]) else {
            return name
        }
        return String(name[range])
    }
}

struct MissionBriefSection: View {
    let brief: MissionBrief

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Mission brief")
                .caps(.caption, color: Theme.secondary)
            Text(brief.headline)
                .font(.title2.weight(.light))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)

            if let summary = brief.summary {
                Text(summary)
                    .font(.body.weight(.light))
                    .foregroundStyle(Theme.secondary)
            }

            if !brief.outcomes.isEmpty {
                VStack(spacing: 0) {
                    ForEach(brief.outcomes) { outcome in
                        AdaptiveRow(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(outcome.label)
                                    .font(.subheadline)
                                if let vehicle = outcome.vehicle {
                                    Text(vehicle)
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            Text(outcome.result)
                                .font(.subheadline.weight(.medium))
                        }
                        .foregroundStyle(.white)
                        .padding(.vertical, 8)
                        .overlay(alignment: .top) {
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            if brief.replayURL != nil || brief.coverageURL != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { actions }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) { actions }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var actions: some View {
        if let replayURL = brief.replayURL {
            Link(destination: replayURL) {
                Label("Watch replay", systemImage: "play.fill")
                    .foregroundStyle(.black)
            }
            .buttonStyle(.glassProminent)
            .tint(.white)
        }
        if let coverageURL = brief.coverageURL {
            Link("Read coverage", destination: coverageURL)
                .buttonStyle(.glass)
        }
    }
}
