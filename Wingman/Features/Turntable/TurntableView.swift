import SwiftUI
import UIKit

struct TurntableView: View {
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    @State private var libraryPresented = false
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var album: Album? {
        host.playback.albumID.flatMap { catalog.album(id: $0) }
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let wide = width > height * 1.12 && width >= 820 && height >= 550 && !textSize.isAccessibilitySize
            let radius = wide ? min(width * 0.315, height * 0.437) : min(width * 0.415, height * 0.32)
            if wide {
                ZStack(alignment: .top) {
                    deck(radius)
                        .position(x: width * 0.35, y: height * 0.51)
                    ScrollView {
                        panel(side: width * 0.23, compact: false)
                            .frame(minHeight: height - 80)
                    }
                    .scrollIndicators(.hidden)
                    .frame(width: width * 0.25, height: height - 80)
                    .position(x: width * 0.847, y: height * 0.5 + 28)
                    header.padding(.horizontal, width * 0.03)
                }
            } else {
                ScrollView {
                    VStack(spacing: 34) {
                        header
                        deck(radius)
                        panel(side: min(width - 48, 500), compact: true)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 24)
                }
            }
        }
        .foregroundColor(Color(white: 0.94))
        .background {
            let art = album.flatMap { catalog.resource(named: $0.artwork) }
            ZStack {
                Color(white: 0.043)
                ZStack {
                    RadialGradient(colors: [art == nil ? Color(white: 0.15) : ArtCache.tint(art).opacity(0.48), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: 820)
                    RadialGradient(colors: [art == nil ? Color(white: 0.11) : ArtCache.tint(art, sampleRight: true).opacity(0.36), .clear],
                                   center: .bottomTrailing, startRadius: 0, endRadius: 770)
                }.id(art).transition(.opacity)
            }.ignoresSafeArea().animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.35), value: art)
        }
        .statusBarHidden()
        .sheet(isPresented: $libraryPresented) {
            NavigationView {
                List {
                    ForEach(catalog.albums.filter { album in
                        query.isEmpty || ([album.title, album.artist] + album.tracks.map(\.title))
                            .contains { $0.localizedCaseInsensitiveContains(query) }
                    }) { album in
                        DisclosureGroup {
                            ForEach(album.tracks) { track in
                                Button {
                                    host.handle(.playTrack(album: album.id, track: track.id))
                                    libraryPresented = false
                                } label: {
                                    HStack {
                                        Text(track.title)
                                        Spacer()
                                        Text(timeLabel(track.duration)).foregroundStyle(.secondary)
                                    }.frame(minHeight: 44)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                GalleryCover(album: album, catalog: catalog).frame(width: 56)
                                VStack(alignment: .leading) {
                                    Text(album.title)
                                    Text(album.artist).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    host.handle(.playAlbum(album.id))
                                    libraryPresented = false
                                } label: {
                                    Image(systemName: "play.fill").frame(width: 44, height: 44)
                                }.buttonStyle(.borderless).accessibilityLabel("Play " + album.title)
                            }
                        }
                    }
                }
                .navigationTitle("Library")
                .searchable(text: $query, prompt: "Albums, artists or songs")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { libraryPresented = false }
                    }
                }
            }.navigationViewStyle(.stack).preferredColorScheme(.dark)
        }
        .alert("Pair this iPhone?", isPresented: Binding(
            get: { host.pairing != nil }, set: { _ in }
        ), presenting: host.pairing) { request in
            Button("Decline", role: .cancel) { host.deny(request) }
            Button("Approve") { host.approve(request) }
        } message: { request in
            Text("\(request.name) wants to control this turntable. Approve only if its Wingman screen shows the same code: \(request.code)")
        }
    }

    private var header: some View {
        VStack(alignment: .trailing) {
            HStack {
                Text("Wingman").font(.title2.weight(.light)).tracking(1)
                    .padding(.leading, 44)
                Spacer()
                Button { libraryPresented = true } label: {
                    Image(systemName: "square.grid.2x2").frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel("Open library")
                Menu {
                    Button("Retry network") { host.start() }
                    if host.rememberedController {
                        Button("Forget paired iPhone", role: .destructive) { host.forgetController() }
                    }
                } label: {
                    Label(host.status, systemImage: "iphone").font(.subheadline)
                        .frame(minHeight: 44)
                }.accessibilityHint("Turntable settings")
            }
            if host.permissionDenied {
                Text(permissionMessage).font(.footnote).frame(maxWidth: 320)
            }
        }.padding(.top, 6)
    }

    private func deck(_ radius: CGFloat) -> some View {
        Platter(radius: radius, album: album, catalog: catalog, state: host.playback)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Turntable, " + host.playback.phase.label)
    }

    @ViewBuilder private func panel(side: CGFloat, compact: Bool) -> some View {
        if let album = album {
            let state = host.playback
            let track = album.tracks.first { $0.id == state.trackID }
            let loading = state.phase == .loading
            VStack(alignment: .leading, spacing: 20) {
                let cover = GalleryCover(album: album, catalog: catalog)
                    .shadow(color: .black.opacity(0.6), radius: 10, y: 8)
                    .accessibilityLabel(album.title)
                let metadata = VStack(alignment: .leading, spacing: 5) {
                    Text(loading ? album.title : track?.title ?? album.title).font(.title)
                    Text(album.artist).font(.title3).foregroundStyle(.secondary)
                }
                if compact && !textSize.isAccessibilitySize {
                    HStack(spacing: 18) {
                        cover.frame(width: side * 0.28)
                        metadata
                    }
                } else {
                    cover.frame(width: compact ? side * 0.45 : side)
                    metadata
                }
                if loading {
                    HStack { ProgressView(); Text("Loading record…") }
                        .frame(maxWidth: .infinity, minHeight: 112)
                } else {
                    if let error = state.error { Text(error).font(.callout) }
                    DeckControls(state: state, send: host.handle).id(state.trackID)
                }
            }.frame(width: side, alignment: .leading)
        } else {
            VStack(spacing: 9) {
                HStack(spacing: 0) {
                    Rectangle().stroke().frame(width: 68, height: 68)
                    ZStack {
                        Circle().stroke()
                        Circle().stroke().padding(18)
                    }.frame(width: 60, height: 60).offset(x: -30).clipped()
                        .frame(width: 30, alignment: .leading).clipped()
                }.padding(.bottom, 16).accessibilityHidden(true)
                Text("Choose a record").font(.title2)
                Button { libraryPresented = true } label: {
                    Label("Open library", systemImage: "square.grid.2x2")
                        .frame(minHeight: 44)
                }.buttonStyle(.bordered)
                Text("Or control from your iPhone").font(.caption).foregroundStyle(.secondary)
            }.multilineTextAlignment(.center)
        }
    }
}

private struct DeckControls: View {
    let state: PlaybackState
    let send: (PlaybackCommand) -> Void
    @State private var scrub: Double?

    var body: some View {
        VStack(spacing: 6) {
            let duration = max(state.duration, 0.01)
            Slider(value: Binding(get: { scrub ?? min(duration, state.elapsed) }, set: { scrub = $0 }),
                   in: 0...duration, onEditingChanged: { editing in
                if !editing, let value = scrub {
                    send(.seek(value))
                    scrub = nil
                }
            })
            .tint(.white).frame(minHeight: 44)
            .disabled(state.error != nil || state.phase == .finished || state.duration <= 0)
            .accessibilityLabel("Track position")
            .accessibilityValue(timeLabel(scrub ?? state.elapsed))
            HStack {
                Text(timeLabel(scrub ?? state.elapsed))
                Spacer()
                Text(timeLabel(state.duration))
            }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            HStack {
                control("backward.end.fill", "Previous track", .previous)
                Spacer()
                if state.phase == .playing {
                    control("pause.fill", "Pause", .pause).font(.largeTitle)
                } else {
                    control("play.fill", "Play", .play).font(.largeTitle)
                }
                Spacer()
                control("forward.end.fill", "Next track", .next)
            }.font(.title2).padding(.top, 16).padding(.horizontal, 12)
        }
    }

    private func control(_ symbol: String, _ label: String, _ command: PlaybackCommand) -> some View {
        Button { send(command) } label: {
            Image(systemName: symbol).frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

private struct Platter: View {
    let radius: CGFloat
    let album: Album?
    let catalog: AlbumCatalog
    let state: PlaybackState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard let album = album, let index = album.tracks.firstIndex(where: { $0.id == state.trackID }) else { return 0 }
        let fraction = min(1, max(0, state.elapsed / max(0.01, state.duration)))
        if album.tracks.allSatisfy({ $0.duration > 0 }) {
            let before = album.tracks.prefix(index).reduce(0) { $0 + $1.duration }
            return (before + album.tracks[index].duration * fraction) / album.duration
        }
        return (Double(index) + fraction) / Double(album.tracks.count)
    }

    private var armAngle: Double {
        guard state.phase == .playing || (state.phase == .paused && state.error == nil) else { return 0 }
        // Triangle from spindle to pivot to stylus, in units of platter radius.
        let distance = hypot(0.97, 0.82)
        let length = 1.41
        let groove = 0.935 - 0.53 * progress
        return atan2(0.97, 0.82) - acos((distance * distance + length * length - groove * groove) / (2 * distance * length))
    }

    var body: some View {
        ZStack {
            Circle().fill(metal).shadow(color: .black, radius: 20, y: 18)
            Circle().fill(Color(white: 0.055)).padding(radius * 0.008)
            Image(uiImage: SurfaceTexture.mat).resizable().padding(radius * 0.018)
            if let album = album {
                ZStack {
                    Circle().fill(Color(white: 0.027))
                    Circle().fill(SurfaceTexture.glints)
                    Image(uiImage: SurfaceTexture.grooves).resizable()
                    Circle().fill(Color(white: 0.035)).frame(width: radius * 0.78)
                    SpinningLabel(album: album, catalog: catalog, playing: state.phase == .playing)
                        .frame(width: radius * 0.66, height: radius * 0.66)
                }
                .padding(radius * 0.02)
                .id(album.id)
                .transition(reduceMotion ? .opacity : .scale(scale: 1.055).combined(with: .opacity))
            }
            Circle().fill(metal).frame(width: radius * 0.065)
                .shadow(color: .black, radius: 3, y: 4)
            Arm(radius: radius, angle: armAngle, raised: state.phase != .playing)
                .offset(x: radius * 0.97, y: -radius * 0.82)
        }
        .frame(width: radius * 2, height: radius * 2)
        .animation(.easeOut(duration: reduceMotion ? 0.1 : 0.34), value: album?.id)
    }
}

private let metal = AngularGradient(colors: [.gray, .white, .gray, .black, .white, .gray, .white, .black, .gray], center: .center)

private enum SurfaceTexture {
    static let mat = rings(vinyl: false)
    static let grooves = rings(vinyl: true)
    static let glints = AngularGradient(gradient: Gradient(stops: [
        .init(color: .clear, location: 0),
        .init(color: .clear, location: 0.063),
        .init(color: .white.opacity(0.53), location: 0.10),
        .init(color: .clear, location: 0.137),
        .init(color: .white.opacity(0.25), location: 0.19),
        .init(color: .clear, location: 0.24),
        .init(color: .clear, location: 0.54),
        .init(color: .white.opacity(0.42), location: 0.59),
        .init(color: .clear, location: 0.625),
        .init(color: .white.opacity(0.52), location: 0.68),
        .init(color: .clear, location: 0.735),
        .init(color: .clear, location: 1)
    ]), center: .center)

    private static func rings(vinyl: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rect = CGRect(x: 0, y: 0, width: 1600, height: 1600)
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { renderer in
            let context = renderer.cgContext
            if !vinyl {
                context.setFillColor(UIColor(white: 0.145, alpha: 1).cgColor)
                context.fillEllipse(in: rect)
            }
            for i in stride(from: 0, to: 800, by: 2) {
                let ring = rect.insetBy(dx: CGFloat(i), dy: CGFloat(i))
                let band = vinyl ? i % 148 < 5 : [174, 372, 550].contains(i)
                let alpha = band ? 0.76 : (vinyl ? CGFloat.random(in: 0.05...0.32) : 0.035)
                context.setStrokeColor(UIColor(white: i % 8 == 0 && !band ? 0.4 : 0, alpha: alpha).cgColor)
                context.setLineWidth(band ? 3 : 1)
                context.strokeEllipse(in: ring)
            }
        }
    }
}

private struct SpinningLabel: View {
    let album: Album
    let catalog: AlbumCatalog
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var accumulated = 0.0
    @State private var started: TimeInterval?

    private func turns() -> Double {
        let now = ProcessInfo.processInfo.systemUptime
        return accumulated + (now - (started ?? now)) / 1.8
    }

    private func update(_ running: Bool) {
        accumulated = turns()
        started = running ? ProcessInfo.processInfo.systemUptime : nil
    }

    var body: some View {
        let label = GalleryCover(album: album, catalog: catalog).clipShape(Circle())
        TimelineView(.animation(paused: started == nil || reduced || scene != .active)) { _ in
            label.rotationEffect(.degrees(reduced ? 0 : 360 * turns()))
        }
        .onAppear { update(playing) }
        .onChange(of: playing) { running in
            update(running)
            if !running && !reduced {
                withAnimation(.easeOut(duration: 0.16)) { accumulated += 0.16 / 3.6 }
            }
        }
    }
}

private struct Arm: View {
    let radius: CGFloat
    let angle: Double
    let raised: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let steel = LinearGradient(colors: [.black, .gray, .white, Color(white: 0.67), Color(white: 0.22), .black],
                                       startPoint: .leading, endPoint: .trailing)

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [.gray, Color(white: 0.14), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(.white.opacity(0.25)))
                .shadow(color: .black, radius: 6, y: 7)
            ForEach(0..<4) { index in
                Circle().fill(metal).frame(width: radius * 0.035)
                    .offset(y: radius * 0.145).rotationEffect(.degrees(45 + Double(index) * 90))
            }
            ZStack {
                Rectangle().fill(steel).frame(width: radius * 0.058, height: radius * 1.47)
                    .offset(y: radius * 0.485)
                RoundedRectangle(cornerRadius: 3).fill(steel)
                    .frame(width: radius * 0.12, height: radius * 0.13).offset(y: -radius * 0.21)
                Rectangle().fill(steel).frame(width: radius * 0.025, height: radius * 0.09)
                    .offset(y: radius * 1.365)
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.13))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.28)))
                    .frame(width: radius * 0.096, height: radius * 0.255)
                    .overlay(HStack(spacing: radius * 0.025) {
                        ForEach(0..<2) { _ in Circle().fill(metal).frame(width: radius * 0.026) }
                    }.offset(y: radius * 0.055))
                    .offset(y: radius * 1.23)
            }
            .shadow(color: .black, radius: raised ? 6 : 2, x: raised ? 7 : 2, y: raised ? 10 : 3)
            .rotationEffect(.radians(angle))
            .animation(reduced ? nil : .easeInOut(duration: 0.46), value: angle)
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: raised)
            Circle().fill(.black).frame(width: radius * 0.235)
            Circle().fill(metal).frame(width: radius * 0.19)
        }.frame(width: radius * 0.37, height: radius * 0.37)
    }
}
