import SwiftUI
import UIKit

struct TurntableView: View {
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    let openLibrary: () -> Void
    @EnvironmentObject private var formats: FormatSelectionStore

    var body: some View {
        ImmersivePlayer(catalog: catalog, format: formats.active, state: host.playback,
                        enabled: true, canEject: true, send: host.handle, back: openLibrary) {
            Menu {
                Text(host.status)
                Button("Retry network") { host.start() }
                if host.rememberedController {
                    Button("Forget paired iPhone", role: .destructive) { host.forgetController() }
                }
            } label: {
                HStack(spacing: 9) {
                    if host.connected { Circle().fill(.white.opacity(0.78)).frame(width: 6, height: 6) }
                    Label("iPad", systemImage: "ipad")
                }.font(.body).frame(minHeight: 44)
            }
            .accessibilityLabel(host.status)
            .accessibilityHint("Player settings")
        }
    }
}

struct ImmersivePlayer<Destination: View>: View {
    let catalog: AlbumCatalog
    let format: MediaFormat
    let state: PlaybackState
    let enabled: Bool
    let canEject: Bool
    let send: (PlaybackCommand) -> Void
    let back: () -> Void
    var backAccessibilityLabel = "Back to Library"
    var showsMechanism = true
    @ViewBuilder let destination: () -> Destination
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage("sonavia.cdEquipment.v1") private var cdEquipment: CDEquipment = .vertical

    private var album: Album? { state.albumID.flatMap { catalog.album(id: $0) } }

    var body: some View {
        Group {
            if format == .cd && showsMechanism && cdEquipment == .vertical {
                VerticalCDPlayer(catalog: catalog, state: state, enabled: enabled, canEject: canEject, send: send) {
                    header
                }
            } else {
                standardLayout
            }
        }
        .foregroundColor(Color(white: 0.94))
        .background { PadAtmosphere(album: album, catalog: catalog) }
    }

    private var standardLayout: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let wide = width > height * 1.12 && width >= 820 && height >= 550 && !textSize.isAccessibilitySize
            let radius = wide ? min(width * 0.305, height * 0.44) : min(width * 0.40, height * 0.32)
            if !showsMechanism {
                ScrollView {
                    VStack(spacing: 26) {
                        header
                        panel(side: min(width - 40, 500), compact: false)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                }
            } else if wide {
                ZStack(alignment: .top) {
                    deck(radius: radius, width: min(width * 0.60, height * (format == .cassette ? 0.98 : 0.76)))
                        .position(x: width * 0.34, y: height * 0.52)
                    ScrollView {
                        panel(side: width * 0.245, compact: false)
                            .frame(minHeight: height - 80)
                    }
                    .scrollIndicators(.hidden)
                    .frame(width: width * 0.27, height: height - 80)
                    .position(x: width * 0.839, y: height * 0.5 + 24)
                    header.padding(.horizontal, width * 0.035)
                }
            } else {
                ScrollView {
                    VStack(spacing: 24) {
                        header
                        deck(radius: radius, width: min(max(100, width - 40), 620))
                        panel(side: min(width - 40, 500), compact: true)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 24)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Button(action: back) {
                Label("Library", systemImage: "chevron.left")
                    .font(.body).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(backAccessibilityLabel)
            Spacer()
            if format == .cd && showsMechanism {
                Menu {
                    ForEach(CDEquipment.allCases) { equipment in
                        Button {
                            cdEquipment = equipment
                        } label: {
                            if cdEquipment == equipment {
                                Label(equipment.title, systemImage: "checkmark")
                            } else {
                                Text(equipment.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(cdEquipment.title).font(.subheadline)
                        Image(systemName: "chevron.down").font(.caption)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.30)))
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("CD equipment")
                .accessibilityValue(cdEquipment.title)
            }
            destination()
        }
        .padding(.top, 26)
    }

    @ViewBuilder private func deck(radius: CGFloat, width: CGFloat) -> some View {
        switch format {
        case .vinyl:
            Platter(radius: radius, album: album, catalog: catalog, state: state)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Turntable, " + state.phase.label)
        case .cassette:
            CassetteDeck(album: album, catalog: catalog, state: state, canEject: canEject, send: send)
                .frame(width: width)
                .disabled(!enabled)
        case .cd:
            CDDeck(album: album, catalog: catalog, state: state, canEject: canEject, send: send)
                .frame(width: width)
                .disabled(!enabled)
        }
    }

    @ViewBuilder private func panel(side: CGFloat, compact: Bool) -> some View {
        if let album = album {
            let track = album.tracks.first { $0.id == state.trackID }
            let loading = state.phase == .loading
            VStack(alignment: .leading, spacing: 18) {
                let cover = MediaObject(album: album, catalog: catalog, format: format == .cd ? .cd : .vinyl)
                    .shadow(color: .black.opacity(0.6), radius: 10, y: 8)
                    .accessibilityLabel(album.title)
                let metadata = VStack(alignment: .leading, spacing: 5) {
                    Text(loading ? album.title : track?.title ?? album.title).font(.largeTitle.weight(.light))
                    Text(album.artist).font(.title2.weight(.light)).foregroundStyle(.secondary)
                    if loading || state.phase == .paused || state.phase == .finished {
                        Text(state.phase.label).font(.caption).foregroundStyle(.secondary)
                    }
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
                if let error = state.error { Text(error).font(.callout) }
                DeckControls(state: state, send: send).id(state.trackID)
                    .disabled(!enabled)
            }.frame(width: side, alignment: .leading)
        } else {
            VStack(spacing: 12) {
                Image(systemName: format == .cassette ? "rectangle.inset.filled" : "opticaldisc")
                    .font(.system(size: 42, weight: .ultraLight))
                    .accessibilityHidden(true)
                Text(format == .vinyl ? "Choose a record" : format == .cassette ? "Choose a cassette" : "Choose a CD")
                    .font(.title2)
                Button(action: back) {
                    Label("Open library", systemImage: "square.grid.2x2").frame(minHeight: 44)
                }.buttonStyle(.bordered)
            }.multilineTextAlignment(.center)
        }
    }
}

private struct DeckControls: View {
    let state: PlaybackState
    let send: (PlaybackCommand) -> Void

    var body: some View {
        VStack(spacing: 22) {
            PadTrackSlider(state: state, inline: false, send: send)
            PadTransport(state: state, spacious: true, send: send)
        }
    }
}

struct PadTrackSlider: View {
    let state: PlaybackState
    let inline: Bool
    let send: (PlaybackCommand) -> Void
    var waveform: [Double] = []
    @State private var scrub: Double?

    var body: some View {
        if inline {
            HStack(spacing: 12) {
                elapsed
                slider
                durationLabel
            }
        } else {
            VStack(spacing: 0) {
                slider
                HStack {
                    elapsed
                    Spacer()
                    durationLabel
                }
            }
        }
    }

    private var elapsed: some View {
        Text(timeLabel(scrub ?? state.elapsed)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
    }

    private var durationLabel: some View {
        Text(timeLabel(state.duration)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
    }

    private var canSeek: Bool {
        state.error == nil && state.duration > 0 && (state.phase == .playing || state.phase == .paused)
    }

    private var slider: some View {
        let duration = max(state.duration, 0.01)
        return GeometryReader { geo in
            let knobSize: CGFloat = 11
            let travel = max(1, geo.size.width - knobSize)
            let fraction = min(1, max(0, (scrub ?? state.elapsed) / duration))
            ZStack(alignment: .leading) {
                if !waveform.isEmpty {
                    Canvas { context, size in
                        let spacing = travel / CGFloat(waveform.count)
                        for (index, sample) in waveform.enumerated() {
                            let x = knobSize / 2 + spacing * (CGFloat(index) + 0.5)
                            let h = max(3, sample * size.height * 0.84)
                            let rect = CGRect(x: x - spacing * 0.32, y: (size.height - h) / 2,
                                              width: spacing * 0.64, height: h)
                            let played = x <= knobSize / 2 + travel * fraction
                            context.fill(Path(roundedRect: rect, cornerRadius: 2),
                                         with: .color(.white.opacity(played ? 0.96 : 0.32)))
                        }
                    }
                    Capsule().fill(.white).frame(width: 3, height: 40)
                        .shadow(color: .black, radius: 2)
                        .offset(x: travel * fraction + knobSize / 2 - 1.5)
                } else {
                    Capsule().fill(.white.opacity(0.20))
                        .frame(height: 3)
                        .padding(.horizontal, knobSize / 2)
                    Capsule().fill(.white.opacity(0.93))
                        .frame(width: travel * fraction, height: 3)
                        .offset(x: knobSize / 2)
                    Circle().fill(.white)
                        .frame(width: knobSize, height: knobSize)
                        .offset(x: travel * fraction)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard canSeek else { return }
                    scrub = duration * min(1, max(0, (value.location.x - knobSize / 2) / travel))
                }
                .onEnded { value in
                    guard canSeek else { scrub = nil; return }
                    let position = duration * min(1, max(0, (value.location.x - knobSize / 2) / travel))
                    send(.seek(position))
                    scrub = nil
                })
        }
        .frame(height: 44)
        .opacity(canSeek ? 1 : 0.4)
        .allowsHitTesting(canSeek)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Track position")
        .accessibilityValue(timeLabel(scrub ?? state.elapsed))
        .accessibilityAdjustableAction { direction in
            guard canSeek else { return }
            let step = max(1, state.duration * 0.05)
            switch direction {
            case .increment: send(.seek(min(state.duration, state.elapsed + step)))
            case .decrement: send(.seek(max(0, state.elapsed - step)))
            @unknown default: break
            }
        }
        .disabled(!canSeek)
    }

}

struct PadTransport: View {
    let state: PlaybackState
    let spacious: Bool
    let send: (PlaybackCommand) -> Void

    private var playing: Bool { state.phase == .playing || state.phase == .loading }

    var body: some View {
        HStack(spacing: spacious ? 8 : 12) {
            control("backward.end.fill", "Previous track", .previous)
                .font(.system(size: spacious ? 24 : 18, weight: .medium))
            if spacious { Spacer(minLength: 0) }
            control(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Resume", playing ? .pause : .play)
                .font(.system(size: spacious ? 38 : 25, weight: .medium))
            if spacious { Spacer(minLength: 0) }
            control("forward.end.fill", "Next track", .next)
                .font(.system(size: spacious ? 24 : 18, weight: .medium))
                .disabled(state.phase == .finished)
        }
        .disabled(state.albumID == nil)
        .opacity(state.albumID == nil ? 0.4 : 1)
    }

    private func control(_ symbol: String, _ label: String, _ command: PlaybackCommand) -> some View {
        Button { send(command) } label: {
            Image(systemName: symbol).frame(minWidth: 44, minHeight: 48).contentShape(Rectangle())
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
        let length = hypot(0.08, 1.425)
        let groove = 0.935 - 0.53 * progress
        return atan2(0.97, 0.82) - acos((distance * distance + length * length - groove * groove) / (2 * distance * length)) - atan2(0.08, 1.425)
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
                    Circle().fill(Color(white: 0.035)).frame(width: radius * 0.79)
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
                ArmShaft(radius: radius)
                    .stroke(Color(white: 0.10), style: StrokeStyle(lineWidth: radius * 0.062, lineCap: .round))
                ArmShaft(radius: radius)
                    .stroke(LinearGradient(colors: [.gray, .white, Color(white: 0.42), .gray],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: radius * 0.047, lineCap: .round))
                ArmShaft(radius: radius)
                    .stroke(.white.opacity(0.58), style: StrokeStyle(lineWidth: radius * 0.009, lineCap: .round))
                    .offset(x: -radius * 0.012)
                RoundedRectangle(cornerRadius: 4).fill(steel)
                    .frame(width: radius * 0.12, height: radius * 0.16).offset(y: -radius * 0.21)
                RoundedRectangle(cornerRadius: 3).fill(steel)
                    .frame(width: radius * 0.084, height: radius * 0.18)
                    .offset(y: radius * 0.19)
                ZStack {
                    Rectangle().fill(steel).frame(width: radius * 0.026, height: radius * 0.10)
                        .offset(y: radius * 0.114)
                    RoundedRectangle(cornerRadius: 3).fill(
                        LinearGradient(colors: [Color(white: 0.30), Color(white: 0.09)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.32)))
                        .frame(width: radius * 0.105, height: radius * 0.25)
                        .overlay(HStack(spacing: radius * 0.025) {
                            ForEach(0..<2) { _ in Circle().fill(metal).frame(width: radius * 0.024) }
                        }.offset(y: radius * 0.066))
                }
                .rotationEffect(.radians(0.27))
                .offset(x: -radius * 0.04, y: radius * 1.27)
            }
            .frame(width: radius * 0.37, height: radius * 0.37)
            .shadow(color: .black, radius: raised ? 6 : 2, x: raised ? 7 : 2, y: raised ? 10 : 3)
            .rotationEffect(.radians(angle))
            .animation(reduced ? nil : .easeInOut(duration: 0.46), value: angle)
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: raised)
            Circle().fill(.black).frame(width: radius * 0.235)
            Circle().fill(metal).frame(width: radius * 0.19)
        }.frame(width: radius * 0.37, height: radius * 0.37)
    }
}

/// A single rigid curved arm, drawn in coordinates relative to its pivot.
private struct ArmShaft: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + x * radius, y: center.y + y * radius)
        }
        var path = Path()
        path.move(to: point(0, 0))
        path.addCurve(to: point(0.045, 0.69),
                      control1: point(0.01, 0.25), control2: point(0.07, 0.47))
        path.addCurve(to: point(-0.04, 1.27),
                      control1: point(0.035, 0.86), control2: point(0.005, 1.11))
        return path
    }
}
