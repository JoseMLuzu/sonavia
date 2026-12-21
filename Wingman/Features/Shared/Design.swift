import SwiftUI
import UIKit

enum WingmanColor {
    static let background = Color(red: 0.065, green: 0.072, blue: 0.076)
    static let panel = Color(red: 0.13, green: 0.14, blue: 0.145)
    static let metal = Color(red: 0.27, green: 0.29, blue: 0.30)
    static let amber = Color(red: 0.98, green: 0.68, blue: 0.32)
    static let paper = Color(red: 0.93, green: 0.91, blue: 0.86)
    static let muted = Color(red: 0.63, green: 0.65, blue: 0.64)
}

struct AlbumCover: View {
    let album: Album
    let catalog: AlbumCatalog
    var showsTitle = true

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let url = catalog.resource(named: album.artwork), let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(WingmanColor.metal)
            }
            if showsTitle {
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 3) {
                    Text(album.artist.uppercased())
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .tracking(1.2)
                    Text(album.title)
                        .font(.system(.title2, design: .serif).weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                .foregroundColor(WingmanColor.paper)
                .padding(12)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipped()
        .accessibilityLabel("\(album.title) album artwork")
    }
}

struct StatusLight: View {
    let active: Bool
    var body: some View {
        Circle().fill(active ? WingmanColor.amber : WingmanColor.muted.opacity(0.55))
            .frame(width: 7, height: 7)
            .shadow(color: active ? WingmanColor.amber.opacity(0.65) : .clear, radius: 5)
            .accessibilityHidden(true)
    }
}

struct TransportControls: View {
    let state: PlaybackState
    let enabled: Bool
    let action: (PlaybackCommand) -> Void

    var body: some View {
        HStack(spacing: 18) {
            Button {
                action(state.phase == .playing || state.phase == .loading ? .pause : .play)
            } label: {
                Image(systemName: state.phase == .playing || state.phase == .loading ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .foregroundColor(WingmanColor.background)
                    .background(WingmanColor.amber, in: Circle())
            }
            .accessibilityLabel(state.phase == .playing || state.phase == .loading ? "Pause" : "Play")
            Button { action(.next) } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 44, height: 44)
                    .foregroundColor(WingmanColor.paper)
            }
            .accessibilityLabel("Next track")
        }
        .buttonStyle(.plain)
        .disabled(!enabled || state.albumID == nil)
        .opacity(enabled && state.albumID != nil ? 1 : 0.45)
    }
}

struct PlaybackProgress: View {
    let state: PlaybackState

    var body: some View {
        VStack(spacing: 6) {
            ProgressView(value: min(max(state.elapsed, 0), max(state.duration, 0.1)), total: max(state.duration, 0.1))
                .tint(WingmanColor.amber)
                .accessibilityLabel("Track progress")
                .accessibilityValue("\(timeLabel(state.elapsed)) of \(timeLabel(state.duration))")
            HStack {
                Text(timeLabel(state.elapsed))
                Spacer()
                Text(timeLabel(state.duration))
            }
            .font(.system(.caption2, design: .monospaced))
            .foregroundColor(WingmanColor.muted)
            .accessibilityHidden(true)
        }
    }
}

extension PlaybackPhase {
    var label: String {
        switch self {
        case .idle: return "Standby"
        case .loading: return "Cueing record"
        case .playing: return "Playing"
        case .paused: return "Paused"
        case .finished: return "Record finished"
        }
    }
}

struct AmberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .default))
            .foregroundColor(WingmanColor.background)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity)
            .background(WingmanColor.amber.opacity(configuration.isPressed ? 0.75 : 1),
                        in: RoundedRectangle(cornerRadius: 12))
    }
}
