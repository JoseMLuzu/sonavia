import SwiftUI
import UIKit

struct TurntableView: View {
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var album: Album? {
        host.playback.albumID.flatMap { catalog.album(id: $0) }
    }

    var body: some View {
        GeometryReader { proxy in
            let landscape = proxy.size.width > proxy.size.height * 1.12
            ScrollView {
                VStack(spacing: 24) {
                    header
                    if landscape {
                        HStack(alignment: .center, spacing: 26) {
                            deck
                                .frame(width: min((proxy.size.width - 82) * 0.61, max(240, (proxy.size.height - 290) * 1.12)))
                            sleeve
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 22) {
                            deck
                                .frame(maxWidth: min(650, max(280, (proxy.size.height - 395) * 1.12)))
                            sleeveCompact
                                .frame(maxWidth: 650)
                        }
                    }
                    transport
                    if host.permissionDenied {
                        Text(permissionMessage)
                            .font(.footnote)
                            .foregroundColor(WingmanColor.amber)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(landscape ? 28 : 24)
                .frame(minHeight: proxy.size.height)
                .frame(maxWidth: 1250)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background {
            LinearGradient(colors: [WingmanColor.panel, WingmanColor.background, .black],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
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
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("WINGMAN")
                    .font(.system(size: 22, weight: .semibold, design: .monospaced))
                    .tracking(5)
                    .foregroundColor(WingmanColor.paper)
                Text("VINYL TURNTABLE")
                    .font(.system(.caption2, design: .monospaced))
                    .tracking(3)
                    .foregroundColor(WingmanColor.muted)
            }
            Spacer()
            HStack(spacing: 10) {
                StatusLight(active: host.connected)
                Text(host.status)
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundColor(WingmanColor.paper)
                    .lineLimit(2)
                Menu {
                    Button("Retry network") { host.start() }
                    if host.rememberedController {
                        Button("Forget paired iPhone", role: .destructive) { host.forgetController() }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                        .foregroundColor(WingmanColor.muted)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Turntable settings")
            }
        }
    }

    private var deck: some View {
        TurntableDeck(album: album, catalog: catalog, state: host.playback, reduceMotion: reduceMotion)
            .aspectRatio(1.12, contentMode: .fit)
            .accessibilityLabel("Turntable, \(host.playback.phase.label)")
    }

    private var sleeve: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("RECORD SLEEVE")
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                    .tracking(2)
                Spacer()
                Text("33⅓ RPM")
                    .font(.system(.caption, design: .monospaced))
            }
            .foregroundColor(WingmanColor.muted)

            if let album = album {
                AlbumCover(album: album, catalog: catalog)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.14)))
                    .shadow(color: .black.opacity(0.65), radius: 14, y: 9)
                    .frame(maxWidth: 360)
                    .id(album.id)
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: 5) {
                    Text(album.title)
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                        .foregroundColor(WingmanColor.paper)
                    Text(album.artist)
                        .font(.title3)
                        .foregroundColor(WingmanColor.muted)
                    Text("\(album.year) · \(album.genre)")
                        .font(.caption)
                        .foregroundColor(WingmanColor.muted)
                }
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(WingmanColor.background)
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(WingmanColor.metal, style: StrokeStyle(lineWidth: 1, dash: [6, 7]))
                    VStack(spacing: 14) {
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 56, weight: .ultraLight))
                        Text("Awaiting record")
                            .font(.system(.title2, design: .serif))
                    }
                    .foregroundColor(WingmanColor.muted)
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 360)
                Text("Select a record on your iPhone.")
                    .font(.title3)
                    .foregroundColor(WingmanColor.paper)
                Text("The turntable is available on your local network.")
                    .font(.subheadline)
                    .foregroundColor(WingmanColor.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: album?.id)
    }

    private var sleeveCompact: some View {
        HStack(alignment: .center, spacing: 17) {
            if let album = album {
                AlbumCover(album: album, catalog: catalog)
                    .frame(width: 124, height: 124)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 6) {
                    Text("RECORD SLEEVE")
                        .font(.system(.caption, design: .monospaced))
                        .tracking(2)
                        .foregroundColor(WingmanColor.muted)
                    Text(album.title)
                        .font(.system(.title, design: .serif).weight(.semibold))
                        .foregroundColor(WingmanColor.paper)
                    Text(album.artist)
                        .font(.headline)
                        .foregroundColor(WingmanColor.muted)
                }
            } else {
                Image(systemName: "opticaldisc")
                    .font(.system(size: 40, weight: .ultraLight))
                    .foregroundColor(WingmanColor.amber)
                    .frame(width: 88, height: 88)
                    .background(WingmanColor.background, in: RoundedRectangle(cornerRadius: 5))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Awaiting record")
                        .font(.system(.title2, design: .serif))
                        .foregroundColor(WingmanColor.paper)
                    Text("Select a record on your iPhone.")
                        .font(.subheadline)
                        .foregroundColor(WingmanColor.muted)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var transport: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        StatusLight(active: host.playback.phase == .playing)
                        Text(host.playback.phase.label.uppercased())
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .tracking(1.5)
                            .foregroundColor(WingmanColor.amber)
                    }
                    let track = album?.tracks.first { $0.id == host.playback.trackID }
                    Text(track?.title ?? "No record loaded")
                        .font(.system(.title2, design: .serif).weight(.semibold))
                        .foregroundColor(WingmanColor.paper)
                }
                Spacer()
                TransportControls(state: host.playback, enabled: true, action: host.handle)
            }
            PlaybackProgress(state: host.playback)
            if let error = host.playback.error {
                Text(error).font(.footnote).foregroundColor(WingmanColor.amber)
            }
        }
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [WingmanColor.panel, WingmanColor.background],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(WingmanColor.metal, lineWidth: 1))
        }
    }
}

private struct TurntableDeck: View {
    let album: Album?
    let catalog: AlbumCatalog
    let state: PlaybackState
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let diameter = min(width * 0.73, height * 0.84)
            let center = CGPoint(x: width * 0.44, y: height * 0.51)
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [Color(white: 0.28), Color(white: 0.16), Color(white: 0.09)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Canvas { context, size in
                    for y in stride(from: 0.0, through: size.height, by: 2.0) {
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(line, with: .color(.white.opacity(0.022)), lineWidth: 0.5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.15), lineWidth: 1)
                Circle()
                    .fill(AngularGradient(colors: [.black, Color(white: 0.43), .black, Color(white: 0.38), .black],
                                          center: .center))
                    .frame(width: diameter + 13, height: diameter + 13)
                    .shadow(color: .black.opacity(0.8), radius: 13, x: 2, y: 7)
                    .position(center)
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.15), Color(white: 0.06)], center: .center,
                                         startRadius: 3, endRadius: diameter / 2))
                    .frame(width: diameter, height: diameter)
                    .overlay(Circle().strokeBorder(Color(white: 0.35), lineWidth: 1))
                    .position(center)

                if let album = album {
                    RecordDisc(album: album, catalog: catalog, playing: state.phase == .playing,
                               reduceMotion: reduceMotion)
                        .frame(width: diameter - 5, height: diameter - 5)
                        .position(center)
                        .offset(y: state.phase == .loading && !reduceMotion ? -12 : 0)
                        .id(album.id)
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .offset(x: -32, y: -55).combined(with: .scale(scale: 0.83)).combined(with: .opacity),
                            removal: .opacity))
                }
                Circle()
                    .fill(LinearGradient(colors: [.white, .gray, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 10, height: 10)
                    .position(center)

                Tonearm(engagement: state.phase == .playing ? 1 : 0)
                    .stroke(.black.opacity(0.6), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                    .offset(x: 2, y: 5)
                Tonearm(engagement: state.phase == .playing ? 1 : 0)
                    .stroke(LinearGradient(colors: [.white, .gray, Color(white: 0.6)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.5), Color(white: 0.12)], center: .topLeading,
                                         startRadius: 2, endRadius: 38))
                    .overlay(Circle().strokeBorder(Color(white: 0.54), lineWidth: 2))
                    .frame(width: 43, height: 43)
                    .position(x: width * 0.87, y: height * 0.17)
                Circle()
                    .fill(WingmanColor.amber.opacity(0.8))
                    .frame(width: 5, height: 5)
                    .position(x: width * 0.87, y: height * 0.17)
                HStack(spacing: 5) {
                    StatusLight(active: album != nil)
                    Text("33⅓")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(WingmanColor.paper)
                }
                .padding(7)
                .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
                .position(x: width * 0.88, y: height * 0.89)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.48), value: state.albumID)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: state.phase)
            .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
        }
    }
}

private struct Tonearm: Shape {
    var engagement: CGFloat
    var animatableData: CGFloat {
        get { engagement }
        set { engagement = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let pivot = CGPoint(x: 0.87 * w, y: 0.17 * h)
        let elbow = CGPoint(x: (0.87 - 0.17 * engagement) * w, y: (0.60 - 0.035 * engagement) * h)
        let tip = CGPoint(x: (0.84 - 0.25 * engagement) * w, y: (0.70 - 0.065 * engagement) * h)
        var path = Path()
        path.move(to: pivot)
        path.addLine(to: elbow)
        path.addLine(to: tip)
        return path
    }
}

private struct RecordDisc: View {
    let album: Album
    let catalog: AlbumCatalog
    let playing: Bool
    let reduceMotion: Bool
    @State private var restingAngle: Double = 0
    @State private var started: Date?

    var body: some View {
        let artwork = catalog.resource(named: album.artwork).flatMap { UIImage(contentsOfFile: $0.path) }
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !playing || reduceMotion)) { timeline in
            ZStack {
                Circle().fill(Color(white: 0.045))
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    for index in 0..<57 {
                        let radius = size.width * (0.18 + Double(index) * 0.0055)
                        let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                         width: radius * 2, height: radius * 2))
                        context.stroke(ring, with: .color(.white.opacity(index % 6 == 0 ? 0.13 : 0.055)), lineWidth: 0.55)
                    }
                }
                Circle()
                    .fill(AngularGradient(colors: [.clear, .white.opacity(0.12), .clear, .clear, .white.opacity(0.07), .clear],
                                          center: .center))
                GeometryReader { geometry in
                    Group {
                        if let image = artwork {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Circle().fill(WingmanColor.amber)
                        }
                    }
                    .frame(width: geometry.size.width * 0.32, height: geometry.size.width * 0.32)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.27), lineWidth: 1))
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
            }
            .rotationEffect(.degrees(reduceMotion ? 0 : angle(at: timeline.date)))
        }
        .onAppear { if playing { started = Date() } }
        .onChange(of: playing) { active in
            if active {
                started = Date()
            } else {
                restingAngle = angle(at: Date()).truncatingRemainder(dividingBy: 360)
                started = nil
            }
        }
        .accessibilityHidden(true)
    }

    private func angle(at date: Date) -> Double {
        restingAngle + (started.map { date.timeIntervalSince($0) * 200 } ?? 0)
    }
}
