import AVFoundation
import AVKit
import SwiftUI

/// SpaceX's X webcast, played in the app. Finding the stream relies on how x.com works today, so
/// when that fails the screen says why and offers the X app instead.
struct XLivePlayer: View {
    let link: URL

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var player: AVPlayer?
    @State private var failure: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player {
                PlayerController(player: player)
                    .ignoresSafeArea()
            } else if let failure {
                VStack(spacing: 20) {
                    Text(failure)
                        .font(.body)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Button {
                        openURL(link)
                        dismiss()
                    } label: {
                        Text("Open in X")
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.white)
                    .controlSize(.large)
                }
                .padding(Theme.gutter)
            } else {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(.white)
                    Text("Finding the stream")
                        .caps(.caption, color: Theme.secondary)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            // An embedded AVPlayerViewController has no close button of its own.
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .padding(14)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(Theme.gutter)
        }
        .task { await load() }
        .onDisappear { player?.pause() }
    }

    private func load() async {
        do {
            let stream = try await XLiveStreamResolver().streamURL(for: link)
            // Plays with the ringer switch on silent, like any video app.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            let player = AVPlayer(url: stream)
            player.play()
            self.player = player
        } catch {
            failure = (error as? LocalizedError)?.errorDescription ?? XLiveStreamError.unavailable.errorDescription
        }
    }
}

/// Apple's own player: AirPlay, full screen and scrubbing back through the live window.
private struct PlayerController: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.player = player
    }
}
