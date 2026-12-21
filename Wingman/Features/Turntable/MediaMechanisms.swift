import SwiftUI

private let graphite = LinearGradient(colors: [Color(white: 0.23), Color(white: 0.095), Color(white: 0.15)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
private let brushedSteel = LinearGradient(colors: [Color(white: 0.40), Color(white: 0.68), Color(white: 0.33)],
                                           startPoint: .leading, endPoint: .trailing)

private struct MechanismButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    RoundedRectangle(cornerRadius: 5).fill(graphite)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.21)))
                        .shadow(color: .black.opacity(0.8), radius: 3, y: 3)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private func albumProgress(_ state: PlaybackState, album: Album?) -> Double {
    guard let album = album, let index = album.tracks.firstIndex(where: { $0.id == state.trackID }) else { return 0 }
    let fraction = min(1, max(0, state.elapsed / max(0.01, state.duration)))
    if album.tracks.allSatisfy({ $0.duration > 0 }) && album.duration > 0 {
        let before = album.tracks.prefix(index).reduce(0) { $0 + $1.duration }
        return min(1, max(0, (before + album.tracks[index].duration * fraction) / album.duration))
    }
    return (Double(index) + fraction) / Double(max(1, album.tracks.count))
}

private struct MechanicalTransport: View {
    let state: PlaybackState
    let canEject: Bool
    let send: (PlaybackCommand) -> Void
    private var active: Bool { state.phase == .playing || state.phase == .loading }

    var body: some View {
        HStack(spacing: 8) {
            MechanismButton(symbol: "backward.end.fill", label: "Deck previous track") { send(.previous) }
            MechanismButton(symbol: active ? "pause.fill" : "play.fill", label: active ? "Deck pause" : "Deck play") {
                send(active ? .pause : .play)
            }
            MechanismButton(symbol: "forward.end.fill", label: "Deck next track") { send(.next) }
                .disabled(state.phase == .finished)
            MechanismButton(symbol: "eject.fill", label: "Eject media") { send(.eject) }
                .disabled(!canEject)
        }
        .disabled(state.albumID == nil)
    }
}

struct CassetteDeck: View {
    let album: Album?
    let catalog: AlbumCatalog
    let state: PlaybackState
    let canEject: Bool
    let send: (PlaybackCommand) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11).fill(.black)
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.12), lineWidth: 2))
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [Color(white: 0.25), .black, Color(white: 0.07)],
                                         startPoint: .top, endPoint: .bottom))
                    .padding(8)
                if let album = album {
                    CassetteShell(album: album, catalog: catalog, progress: albumProgress(state, album: album),
                                  playing: state.phase == .playing)
                        .aspectRatio(1.56, contentMode: .fit)
                        .padding(24)
                        .id(album.id)
                        .transition(reduced ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "rectangle.inset.filled").font(.largeTitle)
                        Text("No cassette").font(.headline)
                    }.foregroundStyle(.secondary)
                }
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [.white.opacity(0.11), .clear, .clear, .white.opacity(0.035)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .padding(10)
                    .allowsHitTesting(false)
            }
            .aspectRatio(1.47, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 11))
            .animation(reduced ? nil : .easeInOut(duration: 0.30), value: state.albumID)

            HStack {
                Text(timeLabel(state.elapsed))
                    .font(.system(.subheadline, design: .monospaced).weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 5)
                    .background(.black, in: RoundedRectangle(cornerRadius: 3))
                Spacer()
                if let album = album,
                   let index = album.tracks.firstIndex(where: { $0.id == state.trackID }) {
                    Text("VIRTUAL SIDE " + (index < (album.tracks.count + 1) / 2 ? "A" : "B"))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.black.opacity(0.9))
                }
                Spacer()
                ScrewHead().frame(width: 12, height: 12)
            }
            .padding(9)
            .background(brushedSteel, in: RoundedRectangle(cornerRadius: 4))
            MechanicalTransport(state: state, canEject: canEject, send: send)
        }
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 19).fill(graphite)
                .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(.white.opacity(0.17), lineWidth: 1))
                .shadow(color: .black.opacity(0.7), radius: 17, y: 12)
        }
        .overlay(alignment: .topLeading) { ScrewHead().frame(width: 11, height: 11).padding(6) }
        .overlay(alignment: .topTrailing) { ScrewHead().frame(width: 11, height: 11).padding(6) }
    }
}

struct CDDeck: View {
    let album: Album?
    let catalog: AlbumCatalog
    let state: PlaybackState
    let canEject: Bool
    let send: (PlaybackCommand) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var lidOpen = true

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let side = geo.size.width
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: side * 0.075)
                        .fill(graphite)
                    Circle().fill(.black)
                        .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 2))
                        .padding(side * 0.04)
                    Circle().fill(Color(white: 0.12)).padding(side * 0.072)
                    if let album = album {
                        CompactDisc(album: album, catalog: catalog, playing: state.phase == .playing)
                            .padding(side * 0.088)
                            .id(album.id)
                            .transition(reduced ? .opacity : .scale(scale: 0.75).combined(with: .opacity))
                    }
                    Circle().fill(AngularGradient(colors: [.gray, .white, .black, .gray], center: .center))
                        .frame(width: side * 0.085, height: side * 0.085)
                        .overlay(Circle().strokeBorder(.black.opacity(0.70), lineWidth: 2))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    RoundedRectangle(cornerRadius: side * 0.075)
                        .fill(LinearGradient(colors: [.white.opacity(lidOpen ? 0.22 : 0.08), .black.opacity(lidOpen ? 0.75 : 0.12)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: side * 0.075).strokeBorder(.white.opacity(0.32), lineWidth: 2))
                        .rotation3DEffect(.degrees(lidOpen ? -82 : 0), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.27)
                        .allowsHitTesting(false)
                    HStack(spacing: side * 0.46) {
                        ForEach(0..<2) { _ in
                            RoundedRectangle(cornerRadius: 2).fill(brushedSteel)
                                .frame(width: side * 0.085, height: side * 0.023)
                        }
                    }
                }
                .animation(reduced ? nil : .easeInOut(duration: 0.28), value: state.albumID)
                .animation(reduced ? nil : .easeInOut(duration: 0.36), value: lidOpen)
            }
            .aspectRatio(1, contentMode: .fit)

            HStack(spacing: 12) {
                Button {
                    lidOpen.toggle()
                } label: {
                    Label(lidOpen ? "Close lid" : "Open lid", systemImage: lidOpen ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.medium))
                        .frame(minHeight: 44)
                }.buttonStyle(.plain)

                Spacer(minLength: 0)
                Text(counter)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .font(.system(.subheadline, design: .monospaced))
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(.black, in: RoundedRectangle(cornerRadius: 4))
            }
            .padding(.horizontal, 10)
            .background(brushedSteel.opacity(0.42), in: RoundedRectangle(cornerRadius: 6))
            MechanicalTransport(state: state, canEject: canEject, send: send)
        }
        .padding(17)
        .background {
            RoundedRectangle(cornerRadius: 22).fill(graphite)
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.17)))
                .shadow(color: .black.opacity(0.65), radius: 17, y: 12)
        }
        .task(id: state.albumID) {
            lidOpen = true
            guard state.albumID != nil else { return }
            if !reduced {
                try? await Task.sleep(nanoseconds: 450_000_000)
                if Task.isCancelled { return }
            }
            lidOpen = false
        }
    }

    private var counter: String {
        guard let album = album,
              let index = album.tracks.firstIndex(where: { $0.id == state.trackID }) else { return "-- / --   0:00" }
        return String(format: "%02d / %02d   %@", index + 1, album.tracks.count, timeLabel(state.elapsed))
    }
}
