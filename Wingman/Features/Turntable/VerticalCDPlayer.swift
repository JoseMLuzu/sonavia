import SwiftUI

enum CDEquipment: String, CaseIterable, Identifiable {
    case vertical, topLoading
    var id: Self { self }
    var title: String { self == .vertical ? "Vertical" : "Top-loading" }
}

private let changerPaper = Color(red: 0.91, green: 0.87, blue: 0.81)
private let changerMetal = LinearGradient(
    colors: [.black, Color(white: 0.38), Color(white: 0.78), Color(white: 0.35), .black],
    startPoint: .leading, endPoint: .trailing
)

/// The iPad is the display. Playback and equipment controls live in the library.
struct ArtworkPlayer: View {
    let catalog: AlbumCatalog
    let state: PlaybackState
    let back: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var album: Album? { state.albumID.flatMap { catalog.album(id: $0) } }

    var body: some View {
        GeometryReader { geo in
            let margin = min(geo.size.width, geo.size.height) * 0.031
            let width = geo.size.width - 2 * margin
            let height = geo.size.height - 2 * margin
            let portrait = height > width
            let short = min(width, height)
            ZStack {
                artwork
                    .frame(width: width, height: height)
                    .clipped()
                    .overlay(Rectangle().strokeBorder(.black.opacity(0.38), lineWidth: 1))
                caption(size: short, portrait: portrait)
                    .frame(width: width * 0.86, alignment: .leading)
                    .padding(.leading, width * 0.066)
                    .padding(.bottom, height * (portrait ? 0.065 : 0.106))
                    .frame(width: width, height: height, alignment: .bottomLeading)
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundColor(.white.opacity(0.85))
                        .shadow(color: .black, radius: 3)
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to Library")
                .padding(.leading, max(12, width * 0.033))
                .padding(.top, max(12, height * 0.035))
                .frame(width: width, height: height, alignment: .topLeading)
            }
            .frame(width: width, height: height)
            .padding(margin)
        }
        .background(Color(red: 0.90, green: 0.88, blue: 0.83))
        .ignoresSafeArea(.container, edges: .vertical)
    }

    private var artwork: some View {
        ZStack {
            StageLighting(album: album, catalog: catalog, playing: state.phase == .playing, showcase: true)
            if let album = album {
                MediaArtwork(album: album, catalog: catalog)
                    .id(album.id)
                    .transition(.opacity)
                    .mask(LinearGradient(colors: [.white, .white, .white.opacity(0.92), .white.opacity(0.58)],
                                         startPoint: .leading, endPoint: .trailing))
            }
            LinearGradient(stops: [
                .init(color: .black.opacity(0.34), location: 0),
                .init(color: .clear, location: 0.24),
                .init(color: .clear, location: 0.48),
                .init(color: .black.opacity(0.76), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.65), value: album?.id)
    }

    private func caption(size: CGFloat, portrait: Bool) -> some View {
        VStack(alignment: .leading, spacing: size * 0.012) {
            if let album = album {
                Text(album.artist.uppercased())
                    .font(.system(size: max(14, size * 0.023), weight: .medium))
                    .tracking(size * 0.005)
                    .foregroundColor(changerPaper)
                Text(album.tracks.first(where: { $0.id == state.trackID })?.title ?? album.title)
                    .font(.system(size: size * (portrait ? 0.094 : 0.102), weight: .regular, design: .serif))
                    .tracking(-size * 0.003)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text("Sonavia").font(.system(size: size * 0.09, weight: .light, design: .serif))
            }
            if let error = state.error { Text(error).font(.body) }
        }
        .lineLimit(2).minimumScaleFactor(0.55)
        .foregroundColor(Color(white: 0.98))
        .shadow(color: .black.opacity(0.55), radius: 8, y: 2)
    }
}

struct VerticalCDPlayer<Header: View>: View {
    let catalog: AlbumCatalog
    let state: PlaybackState
    let enabled: Bool
    let canEject: Bool
    let send: (PlaybackCommand) -> Void
    @ViewBuilder let header: () -> Header
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var room = false
    @State private var roomControls = false

    private var track: Track? { album?.tracks.first { $0.id == state.trackID } }
    private var album: Album? { state.albumID.flatMap { catalog.album(id: $0) } }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let wide = width >= 720 && height >= 550 && width > height * 1.05 && !textSize.isAccessibilitySize
            if wide {
                landscapePlayer(width: width, height: height)
                    .onDisappear { room = false; roomControls = false }
            } else {
                ScrollView {
                    VStack(spacing: 18) {
                        header()
                        if !textSize.isAccessibilitySize && width >= 320 {
                            let available = max(100, width - 40)
                            HStack(alignment: .center, spacing: 16) {
                                VerticalMagazine(catalog: catalog, state: state, enabled: enabled, canEject: false, send: send)
                                    .frame(width: available * 0.37)
                                    .frame(height: min(560, max(360, height * 0.55)))
                                VStack(spacing: 10) {
                                    albumDetails(coverSize: max(44, min(available * 0.56, 390)), compact: true)
                                    if state.albumID != nil && canEject {
                                        Button { send(.eject) } label: {
                                            Label("Eject", systemImage: "eject")
                                                .font(.caption).frame(minHeight: 44)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(!enabled)
                                        .accessibilityLabel("Eject media")
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                            timelineAndControls
                        } else {
                            VerticalMagazine(catalog: catalog, state: state, enabled: enabled, canEject: canEject, send: send)
                                .frame(height: min(510, max(360, height * 0.52)))
                            details(coverSize: max(44, min(width - 48, 380)))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundColor(changerPaper)
        .background {
            StageLighting(album: album, catalog: catalog, playing: state.phase == .playing, showcase: false, graphite: true).ignoresSafeArea()
        }
    }

    private func landscapePlayer(width: CGFloat, height: CGFloat) -> some View {
        let controlsVisible = !room || roomControls
        return ZStack(alignment: .top) {
            if room {
                Button {
                    withAnimation(reduced ? nil : .easeInOut(duration: 0.22)) { roomControls.toggle() }
                } label: {
                    RoomLighting(album: album, catalog: catalog, playing: state.phase == .playing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(roomControls ? "Hide playback controls" : "Show playback controls")
            }

            VerticalMagazine(catalog: catalog, state: state, enabled: enabled, canEject: canEject,
                             send: send, landscape: true, controlsVisible: controlsVisible)
                .frame(width: width * 0.32, height: height)
                .position(x: width * (room ? 0.36 : 0.235), y: height / 2)
                .allowsHitTesting(controlsVisible)
                .accessibilityHidden(!controlsVisible)

            if room {
                roomDetails(width: width * 0.32)
                    .padding(.trailing, width * 0.06)
                    .padding(.bottom, height * 0.075)
                    .frame(width: width, height: height, alignment: .bottomTrailing)
                    .allowsHitTesting(roomControls)
            } else {
                stagePanel(width: width * 0.49, height: height)
                    .position(x: width * 0.68, y: height * 0.535)
            }

            if controlsVisible {
                header().padding(.horizontal, width * 0.04)
                Button {
                    withAnimation(reduced ? nil : .easeInOut(duration: 0.30)) {
                        room.toggle()
                        roomControls = false
                    }
                } label: {
                    Label(room ? "Exit Room" : "Room", systemImage: "lamp.table")
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 26)
            }
        }
    }

    private func roomDetails(width: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 7) {
            if roomControls && album != nil {
                VStack(alignment: .trailing, spacing: 0) {
                    VerticalTransport(state: state, enabled: enabled, send: send, compact: true)
                    PadTrackSlider(state: state, inline: false, send: send, accent: changerPaper, showsTimes: false)
                        .id(state.trackID)
                        .disabled(!enabled)
                }
                .padding(.bottom, 4)
            }

            if let message = state.error ?? (!enabled ? "Disconnected" : nil) {
                Text(message).font(.caption)
            }

            if let album = album {
                Text(track?.title ?? album.title)
                    .font(.system(size: 27, weight: .regular, design: .serif))
                    .foregroundColor(changerPaper.opacity(0.90))
                    .accessibilityAddTraits(.isHeader)
                Text(album.artist)
                    .font(.subheadline)
                    .foregroundColor(changerPaper.opacity(0.69))
            }
        }
        .lineLimit(2)
        .multilineTextAlignment(.trailing)
        .frame(width: width, alignment: .trailing)
    }

    private func stagePanel(width: CGFloat, height: CGFloat) -> some View {
        let titleSize = min(36, height * 0.045)
        let cover = min(width * 0.84, height * 0.56, height - 245)
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if let album = album {
                    GalleryCover(album: album, catalog: catalog)
                        .accessibilityLabel(album.title + " artwork")
                } else {
                    ZStack {
                        Color.white.opacity(0.035)
                        Image(systemName: "opticaldisc")
                            .font(.system(size: cover * 0.27, weight: .ultraLight))
                            .foregroundColor(changerPaper.opacity(0.40))
                    }
                    .accessibilityHidden(true)
                }
            }
            .frame(width: cover, height: cover)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(
                .white.opacity(0.19), lineWidth: 1))
            .shadow(color: .black.opacity(0.33), radius: 14, y: 7)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(track?.title ?? album?.title ?? "Choose a CD")
                        .font(.system(size: titleSize, weight: .regular))
                        .accessibilityAddTraits(.isHeader)
                    if let album = album {
                        Text(album.artist)
                            .font(.system(size: max(13, titleSize * 0.50)))
                            .foregroundColor(changerPaper.opacity(0.68))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, alignment: .leading)

                if album != nil {
                    VerticalTransport(state: state, enabled: enabled, send: send, compact: true)
                }
            }
            .padding(.top, height * 0.023)

            if album != nil {
                PadTrackSlider(state: state, inline: false, send: send, accent: changerPaper, showsTimes: false)
                    .id(state.trackID)
                    .disabled(!enabled)
            }

            if let message = state.error ?? (!enabled ? "Disconnected" : state.phase == .loading ? "Loading CD" : nil) {
                Text(message)
                    .font(.caption)
                    .foregroundColor(changerPaper.opacity(0.78))
                    .padding(.top, 4)
            }
        }
        .foregroundColor(changerPaper)
        .frame(width: cover)
    }

    private func details(coverSize: CGFloat) -> some View {
        VStack(spacing: 20) {
            albumDetails(coverSize: coverSize, compact: false)
            timelineAndControls
        }
        .frame(maxWidth: 600)
        .padding(.horizontal, 6)
    }

    private func albumDetails(coverSize: CGFloat, compact: Bool) -> some View {
        VStack(spacing: compact ? 12 : 20) {
            if let album = album {
                GalleryCover(album: album, catalog: catalog)
                    .frame(width: coverSize, height: coverSize)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.18), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 10)
                    .accessibilityLabel(album.title + " artwork")
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.white.opacity(0.035))
                    .overlay {
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 68, weight: .ultraLight))
                            .foregroundStyle(.secondary)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.10)))
                    .frame(width: coverSize, height: coverSize)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 7) {
                let track = album?.tracks.first { $0.id == state.trackID }
                Text(track?.title ?? album?.title ?? "Choose a CD")
                    .font((compact ? Font.title3 : Font.largeTitle).weight(.regular))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                if let album = album {
                    Text(album.artist.uppercased())
                        .font((compact ? Font.caption : Font.subheadline).weight(.medium)).tracking(compact ? 1.3 : 2.7)
                        .foregroundColor(changerPaper.opacity(0.64))
                        .multilineTextAlignment(.center)
                }
                if let index = catalog.albums.firstIndex(where: { $0.id == state.albumID }) {
                    Text("\(enabled ? state.phase.label : "Disconnected") · Disc \(String(format: "%02d", index + 1))")
                        .font(.caption)
                        .foregroundColor(changerPaper.opacity(0.50))
                }
                if let error = state.error {
                    Text(error).font(.footnote).foregroundColor(WingmanColor.amber)
                }
            }

        }
    }

    private var timelineAndControls: some View {
        VStack(spacing: 18) {
            PadTrackSlider(state: state, inline: true, send: send)
                .id(state.trackID)
                .disabled(!enabled)
            VerticalTransport(state: state, enabled: enabled, send: send)
        }
    }
}

private struct VerticalTransport: View {
    let state: PlaybackState
    let enabled: Bool
    let send: (PlaybackCommand) -> Void
    var compact = false

    private var active: Bool { state.phase == .playing || state.phase == .loading }

    var body: some View {
        if compact {
            HStack(spacing: 0) {
                previous
                playPause
                next
            }
        } else {
            HStack(spacing: 10) {
                shuffle
                Spacer(minLength: 0)
                previous
                Spacer(minLength: 0)
                playPause
                Spacer(minLength: 0)
                next
                Spacer(minLength: 0)
                repeatButton
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var previous: some View {
        transport("backward.end.fill", "Previous track", .previous)
    }

    private var next: some View {
        transport("forward.end.fill", "Next track", .next)
            .disabled(state.phase == .finished)
    }

    private var playPause: some View {
        Button { send(active ? .pause : .play) } label: {
            Image(systemName: active ? "pause.fill" : "play.fill")
                .font(.system(size: compact ? 23 : 28, weight: .medium))
                .frame(width: compact ? 44 : 72, height: compact ? 44 : 72)
                .overlay {
                    if !compact {
                        Circle().strokeBorder(changerPaper.opacity(0.90), lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled || state.albumID == nil)
        .accessibilityLabel(active ? "Pause" : "Resume")
        .accessibilityIdentifier("vertical.togglePlayback")
    }

    private var shuffle: some View {
        Button {
            send(.setShuffle(state.shuffleEnabled != true))
        } label: {
            Image(systemName: "shuffle")
                .font(.system(size: 21, weight: .light))
                .frame(minWidth: 44, minHeight: 44)
                .foregroundColor(state.shuffleEnabled == true ? changerPaper : changerPaper.opacity(0.45))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Shuffle")
        .accessibilityValue(state.shuffleEnabled == true ? "On" : "Off")
        .accessibilityAddTraits(state.shuffleEnabled == true ? .isSelected : [])
        .disabled(!enabled || state.shuffleEnabled == nil)
    }

    private var repeatButton: some View {
        Button {
            if let mode = state.repeatMode { send(.setRepeat(mode.nextMode)) }
        } label: {
            Image(systemName: state.repeatMode == .track ? "repeat.1" : "repeat")
                .font(.system(size: 21, weight: .light))
                .frame(minWidth: 44, minHeight: 44)
                .foregroundColor(state.repeatMode == .off || state.repeatMode == nil ? changerPaper.opacity(0.45) : changerPaper)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Repeat")
        .accessibilityValue(state.repeatMode?.label ?? "Unavailable")
        .disabled(!enabled || state.repeatMode == nil)
    }

    private func transport(_ symbol: String, _ label: String, _ command: PlaybackCommand) -> some View {
        Button { send(command) } label: {
            Image(systemName: symbol).font(.system(size: compact ? 16 : 24, weight: .medium))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled || state.albumID == nil)
        .accessibilityLabel(label)
    }
}

/// Fixed seats and a motorized carriage. Playback commands are issued immediately.
/// The local player waits for the spindle to seat before starting a new disc.
private struct VerticalMagazine: View {
    let catalog: AlbumCatalog
    let state: PlaybackState
    let enabled: Bool
    let canEject: Bool
    let send: (PlaybackCommand) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var cue: PlaybackCue
    @Environment(\.scenePhase) private var scene
    @State private var owner = UUID()
    @State private var page = 0
    @State private var carriageRow = 0.0
    @State private var extensionAmount = 0.0
    @State private var seatedAlbumID: String?
    @State private var lift = 1.0
    @State private var retractedAt = 0.0
    @State private var transferAlbumID: String?
    @State private var transferRow = -0.5
    @State private var transferAcross = 1.0
    @State private var transferAngle = 82.0
    @State private var motionTask: Task<Void, Never>?

    private let capacity = 6
    var landscape = false
    var controlsVisible = true
    private var pageCount: Int { max(1, (catalog.albums.count + capacity - 1) / capacity) }
    private var visibleAlbums: [Album] {
        Array(catalog.albums.dropFirst(page * capacity).prefix(capacity))
    }

    var body: some View {
        GeometryReader { geo in
            let showControls = pageCount > 1 || (state.albumID != nil && canEject)
            let rackHeight = max(240, geo.size.height - (showControls ? (landscape ? 61 : 51) : 20))
            let rackWidth = min(geo.size.width * 0.92, rackHeight * (landscape ? 0.277 : 0.267))
            VStack(spacing: landscape ? 10 : 3) {
                magazine(width: rackWidth, height: rackHeight)
                    .frame(width: rackWidth, height: rackHeight)
                    .shadow(color: .black.opacity(0.80), radius: 16, y: 13)
                if showControls {
                    if controlsVisible {
                        pageControls(compact: geo.size.width < 160)
                    } else {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.vertical, landscape ? 13 : 0)
        .onAppear {
            if scene == .active { cue.attach(owner) }
            follow(state.albumID)
        }
        .onChange(of: scene) { phase in
            if phase == .active { cue.attach(owner) } else { cue.detach(owner) }
        }
        .onChange(of: state.albumID) { follow($0) }
        .onChange(of: reduced) { if $0 { follow(state.albumID) } }
        .onDisappear {
            motionTask?.cancel()
            cue.detach(owner)
        }
    }

    private func pageControls(compact: Bool) -> some View {
        HStack(spacing: compact ? 0 : 4) {
            Button { changePage(page - 1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(page == 0)
            .accessibilityLabel("Previous magazine")

            Text(compact ? "\(page + 1)/\(pageCount)" : "\(page + 1) / \(pageCount)")
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Magazine \(page + 1) of \(pageCount)")

            Button { changePage(page + 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(page + 1 >= pageCount)
            .accessibilityLabel("Next magazine")

            if state.albumID != nil && canEject {
                Button { send(.eject) } label: {
                    Image(systemName: "eject").frame(width: 44, height: 44)
                }.buttonStyle(.plain)
                    .disabled(!enabled)
                    .accessibilityLabel("Eject media")
            }
        }
    }

    private func magazine(width: CGFloat, height: CGFloat) -> some View {
        let inset = max(10, width * 0.095)
        let step = (height - inset * 2) / CGFloat(capacity)
        let discSize = min(width * 0.66, step * 0.965)
        let discX = width * 0.47
        let railX = width * 0.856
        let channelX = width * 0.93
        let headSize = discSize * 0.293
        let headX = railX - (railX - discX) * extensionAmount
        let headY = inset + step * (carriageRow + 0.5)
        return ZStack(alignment: .topLeading) {
            ChangerHousing(width: width, height: height)
                .allowsHitTesting(false)

            ForEach(0..<capacity, id: \.self) { row in
                let album = visibleAlbums.indices.contains(row) ? visibleAlbums[row] : nil
                seat(album, position: page * capacity + row, size: discSize)
                    .frame(width: discSize, height: discSize)
                    .position(x: discX, y: inset + step * (CGFloat(row) + 0.5))
            }

            ZStack {
                Rectangle().fill(changerMetal)
                    .frame(width: max(4, width * 0.035), height: height - 10)
                ForEach([-1.0, 1.0], id: \.self) { end in
                    RoundedRectangle(cornerRadius: 1).fill(changerMetal)
                        .frame(width: width * 0.052, height: inset * 0.56)
                        .overlay(Fastener().frame(width: width * 0.024))
                        .offset(y: end * (height / 2 - inset * 0.55))
                }
            }
            .shadow(color: .black.opacity(0.95), radius: 3, x: 3, y: 1)
            .position(x: railX, y: height / 2)
            .allowsHitTesting(false)

            if let transferAlbum = transferAlbumID.flatMap({ catalog.album(id: $0) }) {
                ChangerDisc(album: transferAlbum, catalog: catalog, playing: false)
                    .frame(width: discSize * 0.94, height: discSize * 0.94)
                    .rotation3DEffect(.degrees(transferAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.08)
                    .position(x: discX + (channelX - discX) * transferAcross,
                              y: inset + step * (transferRow + 0.5))
                    .allowsHitTesting(false)
            }

            PickupArm(size: headSize, reach: railX - headX, lift: lift,
                      engaged: seatedAlbumID != nil && enabled)
                .position(x: railX, y: headY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            ChangerGlass(width: width, height: height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .background(alignment: .bottom) {
            Ellipse().fill(.black.opacity(0.95))
                .frame(width: width * 1.33, height: width * 0.075)
                .blur(radius: width * 0.035)
                .offset(y: width * 0.074)
        }
        .overlay(alignment: .bottom) {
            HStack {
                foot(width)
                Spacer()
                foot(width)
            }
            .padding(.horizontal, width * 0.09)
            .offset(y: width * 0.059)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }

    }

    private func foot(_ width: CGFloat) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(changerMetal).frame(width: width * 0.05, height: width * 0.038)
            Capsule().fill(changerMetal).frame(width: width * 0.13, height: width * 0.021)
                .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.6))
        }
    }

    @ViewBuilder private func seat(_ album: Album?, position: Int, size: CGFloat) -> some View {
        let selected = album != nil && album?.id == state.albumID
        ZStack {
            Circle().fill(.black.opacity(0.9))
                .overlay(Circle().strokeBorder(
                    LinearGradient(colors: [.black, .black, .white.opacity(0.42)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.4))
                .shadow(color: .black.opacity(0.85), radius: 3, y: 4)

            if let album = album, transferAlbumID != album.id {
                ChangerDisc(album: album, catalog: catalog,
                            playing: enabled && selected && seatedAlbumID == album.id && state.phase == .playing)
                    .frame(width: size * 0.94, height: size * 0.94)
                    .frame(minWidth: 44, minHeight: 44)
                    .overlay {
                        if controlsVisible {
                            Button {
                                if selected {
                                    if state.phase == .paused || state.phase == .finished { send(.play) }
                                } else {
                                    send(.playAlbum(album.id))
                                }
                            } label: {
                                Circle().fill(.clear).contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!enabled)
                            .accessibilityLabel("Select CD, " + album.title)
                            .accessibilityValue("Disc \(position + 1)" + (selected ? ", selected" : ""))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
            } else {
                VStack(spacing: 4) {
                    Circle().fill(Color(white: 0.27)).frame(width: size * 0.10)
                    Text(String(format: "%02d", position + 1))
                        .font(.system(size: max(9, size * 0.11), design: .monospaced))
                        .foregroundColor(.white.opacity(0.30))
                }
                .accessibilityLabel("Empty disc seat \(position + 1)")
            }
        }
    }

    private func changePage(_ target: Int) {
        guard (0..<pageCount).contains(target) else { return }
        motionTask?.cancel()
        transferAlbumID = nil
        seatedAlbumID = nil
        retractedAt = 0
        lift = 1
        extensionAmount = 0
        page = target
        cue.finish(owner, album: state.albumID)
        if let id = state.albumID,
           let index = catalog.albums.firstIndex(where: { $0.id == id }), index / capacity == page {
            follow(id)
        }
    }

    private func follow(_ id: String?) {
        motionTask?.cancel()
        transferAlbumID = nil
        seatedAlbumID = nil
        guard let id = id, let index = catalog.albums.firstIndex(where: { $0.id == id }) else {
            retractedAt = ProcessInfo.processInfo.systemUptime + (reduced ? 0 : 0.36)
            withAnimation(reduced ? nil : .easeOut(duration: 0.10)) { lift = 1 }
            withAnimation(reduced ? nil : .easeInOut(duration: 0.26).delay(0.10)) { extensionAmount = 0 }
            return
        }
        let targetPage = index / capacity
        let row = Double(index % capacity)
        let retrieve = targetPage != page

        if reduced {
            page = targetPage
            carriageRow = row
            lift = 0
            extensionAmount = 1
            seatedAlbumID = id
            cue.finish(owner, album: id)
            return
        }

        motionTask = Task { @MainActor in
            do {
                try Task.checkCancellation()
                // Brake before lifting the spindle clear of the disc.
                if lift < 1 {
                    try await wait(0.14)
                    withAnimation(.easeOut(duration: 0.10)) { lift = 1 }
                    try await wait(0.10)
                }
                if extensionAmount > 0 {
                    withAnimation(.timingCurve(0.44, 0, 0.22, 1, duration: 0.26)) { extensionAmount = 0 }
                    retractedAt = ProcessInfo.processInfo.systemUptime + 0.26
                }
                // A previous selection may already have started the return stroke.
                let remaining = retractedAt - ProcessInfo.processInfo.systemUptime
                if remaining > 0 { try await wait(remaining) }

                if retrieve {
                    page = targetPage
                    transferRow = -1
                    transferAcross = 1
                    transferAngle = 86
                    transferAlbumID = id
                    // Mount the edge-on disc before moving the feed.
                    try await wait(0.03)
                    let feed = 0.28 + 0.065 * row
                    withAnimation(.timingCurve(0.36, 0, 0.24, 1, duration: feed)) { transferRow = row }
                    try await wait(feed)
                    withAnimation(.timingCurve(0.42, 0, 0.2, 1, duration: 0.40)) {
                        transferAcross = 0
                        transferAngle = 0
                    }
                    try await wait(0.40)
                    transferAlbumID = nil
                }

                let distance = abs(carriageRow - row)
                if distance > 0 {
                    let travel = 0.19 + 0.088 * distance
                    withAnimation(.timingCurve(0.38, 0, 0.26, 1, duration: travel)) { carriageRow = row }
                    try await wait(travel)
                }
                withAnimation(.timingCurve(0.36, 0, 0.20, 1, duration: 0.28)) { extensionAmount = 1 }
                try await wait(0.28)
                withAnimation(.spring(response: 0.19, dampingFraction: 0.78)) { lift = 0 }
                try await wait(0.19)
                seatedAlbumID = id
                cue.finish(owner, album: id)
            } catch {
                // A newer selection owns the mechanism.
            }
        }
    }

    private func wait(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}


/// Printed CDs with a fine metallic rim and stationary surface highlights.
private struct ChangerDisc: View {
    let album: Album
    let catalog: AlbumCatalog
    let playing: Bool

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(AngularGradient(colors: [
                    .gray, .white, .cyan.opacity(0.38), .gray, .black, changerPaper,
                    .white, .gray, .black, .purple.opacity(0.45), .white, .gray
                ], center: .center))
                DiscMotor(playing: playing) {
                    MediaArtwork(album: album, catalog: catalog)
                        .frame(width: size * 0.962, height: size * 0.962)
                        .clipShape(Circle())
                }
                Circle().fill(AngularGradient(colors: [
                    .clear, .white.opacity(0.09), .clear, .black.opacity(0.15),
                    .clear, .white.opacity(0.17), .clear, .black.opacity(0.08), .clear
                ], center: .center))
                Circle().fill(RadialGradient(colors: [.clear, .black.opacity(0.21)],
                                              center: .center, startRadius: size * 0.40, endRadius: size * 0.50))
                Circle().strokeBorder(.white.opacity(0.27), lineWidth: 0.6)
                Circle().fill(.black.opacity(0.28)).frame(width: size * 0.20)
                    .overlay(Circle().strokeBorder(changerMetal, lineWidth: 0.65))
                Circle().fill(Color(white: 0.06))
                    .overlay(Circle().strokeBorder(changerMetal, lineWidth: size * 0.012))
                    .frame(width: size * 0.106)
            }
            .frame(width: size, height: size)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Integrate a smooth speed ramp, retaining both speed and angle on interruption.
private struct DiscMotor<Label: View>: View {
    let playing: Bool
    @ViewBuilder let label: () -> Label
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var ramp = Ramp()
    @State private var coasting = false

    private struct Ramp {
        var start = 0.0
        var angle = 0.0
        var initial = 0.0
        var target = 0.0
        var duration = 0.0

        func sample(_ now: Double) -> (angle: Double, speed: Double) {
            let elapsed = max(0, now - start)
            let t = duration > 0 ? min(1, elapsed / duration) : 1
            let delta = target - initial
            let travel = duration * (initial * t + delta * t * t * t * (1 - t / 2))
            return (angle + travel + target * max(0, elapsed - duration),
                    initial + delta * t * t * (3 - 2 * t))
        }
    }

    private var running: Bool { playing && !reduced && scene == .active }

    var body: some View {
        TimelineView(.animation(paused: !running && !coasting)) { _ in
            label().rotationEffect(.degrees(ramp.sample(ProcessInfo.processInfo.systemUptime).angle))
        }
        .task(id: running) {
            let now = ProcessInfo.processInfo.systemUptime
            let sample = ramp.sample(now)
            let duration = running ? 0.44 : (reduced || scene != .active ? 0 : 0.22)
            ramp = Ramp(start: now, angle: sample.angle.truncatingRemainder(dividingBy: 360),
                        initial: sample.speed, target: running ? 216 : 0, duration: duration)
            coasting = !running && sample.speed > 0 && duration > 0
            if coasting {
                try? await Task.sleep(nanoseconds: 230_000_000)
                if !Task.isCancelled { coasting = false }
            }
        }
    }
}

private struct Fastener: View {
    var body: some View {
        Circle().fill(LinearGradient(colors: [.white, .gray, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Circle().fill(.black.opacity(0.85)).scaleEffect(0.48))
            .aspectRatio(1, contentMode: .fit)
    }
}

private struct ChangerHousing: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack {
            Rectangle().fill(LinearGradient(
                colors: [Color(white: 0.055), Color(white: 0.18), Color(white: 0.11), Color(white: 0.045)],
                startPoint: .leading, endPoint: .trailing))
            Rectangle().fill(LinearGradient(colors: [.black, .clear, .black.opacity(0.4)],
                                             startPoint: .leading, endPoint: .trailing))
                .frame(width: width * 0.10)
                .offset(x: width * 0.425)
            Rectangle().fill(.white.opacity(0.16)).frame(width: 0.8)
                .offset(x: -width * 0.434)
            ForEach([-1.0, 1.0], id: \.self) { end in
                Fastener().frame(width: width * 0.026)
                    .offset(x: width * 0.42, y: end * (height / 2 - width * 0.086))
            }
        }
        .frame(width: width, height: height)
    }
}

private struct ChangerGlass: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(stops: [
                .init(color: .white.opacity(0.29), location: 0),
                .init(color: .white.opacity(0.045), location: 0.17),
                .init(color: .clear, location: 0.175),
                .init(color: .white.opacity(0.036), location: 0.24),
                .init(color: .clear, location: 0.31),
                .init(color: .black.opacity(0.12), location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.15), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                .frame(width: width * 0.11)
                .offset(x: -width * 0.43)
            RoundedRectangle(cornerRadius: 5).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.88), .white.opacity(0.21), .white.opacity(0.12), .gray],
                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.52), lineWidth: 2).padding(2)
            Rectangle().fill(LinearGradient(colors: [.gray, Color(white: 0.26), Color(white: 0.12), .gray],
                                             startPoint: .leading, endPoint: .trailing))
                .frame(height: width * 0.047)
                .overlay(Rectangle().strokeBorder(.white.opacity(0.32), lineWidth: 0.7))
        }
        .frame(width: width, height: height)
    }
}

/// The rail is the fixed origin. Interpolate reach instead of independently
/// animating the bar's frame and center so it stays inside its bearing.
private struct PickupArm: View, Animatable {
    let size: CGFloat
    var reach: CGFloat
    var lift: Double
    let engaged: Bool

    var animatableData: AnimatablePair<CGFloat, Double> {
        get { AnimatablePair(reach, lift) }
        set { reach = newValue.first; lift = newValue.second }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(changerMetal)
                .frame(width: size * 0.42, height: size * 0.56)
            RoundedRectangle(cornerRadius: 1)
                .fill(LinearGradient(colors: [.white, Color(white: 0.64), Color(white: 0.45), Color(white: 0.23), .black],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: max(1, reach + size * 0.36), height: size * 0.31)
                .offset(x: -reach / 2)
            Fastener().frame(width: size * 0.14)
            Circle().fill(engaged ? WingmanColor.amber : Color(white: 0.10))
                .frame(width: size * 0.064)
                .shadow(color: engaged ? WingmanColor.amber : .clear, radius: 2)
                .offset(x: -size * 0.25)
            spindle
                .scaleEffect(1 + lift * 0.095)
                .offset(x: -reach)
                .shadow(color: .black.opacity(0.78), radius: 1 + lift * 4, x: 1 + lift, y: 1 + lift * 5)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.66), radius: 2, y: 2)
    }

    private var spindle: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [
                Color(white: 0.30), .gray, .white, .gray, Color(white: 0.14),
                .gray, .white, Color(white: 0.69), Color(white: 0.30)
            ], center: .center))
            Canvas { context, bounds in
                for i in stride(from: 0.5, to: bounds.width * 0.40, by: 1.1) {
                    let ring = CGRect(origin: .zero, size: bounds).insetBy(dx: i, dy: i)
                    context.stroke(Path(ellipseIn: ring), with: .color(.black.opacity(0.13)), lineWidth: 0.45)
                }
            }
            Circle().strokeBorder(LinearGradient(colors: [.white, .gray, .black],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            Circle().fill(Color(white: 0.055)).frame(width: size * 0.25)
            Circle().fill(RadialGradient(colors: [.gray, .black], center: .topLeading,
                                          startRadius: 0, endRadius: size * 0.18))
                .frame(width: size * 0.19)
        }
        .frame(width: size, height: size)
    }
}

private struct RoomLighting: View {
    let album: Album?
    let catalog: AlbumCatalog
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let tint = album.map { ArtCache.tint(catalog.resource(named: $0.artwork)) } ?? .clear
            ZStack {
                Color(red: 0.045, green: 0.035, blue: 0.030)
                RadialGradient(colors: [
                    Color(red: 0.36, green: 0.24, blue: 0.15),
                    Color(red: 0.16, green: 0.11, blue: 0.078), .clear
                ], center: UnitPoint(x: 0.30, y: 0.29), startRadius: 0, endRadius: size.width * 0.48)
                RadialGradient(colors: [tint.opacity(0.56), tint.opacity(0.18), .clear],
                               center: UnitPoint(x: 0.62, y: 0.42),
                               startRadius: 0, endRadius: size.width * 0.47)
                if playing && !reduced {
                    SpeakerGlow(color: tint, active: true, showcase: false)
                        .opacity(0.20)
                }
                Ellipse()
                    .fill(Color(red: 0.61, green: 0.40, blue: 0.22).opacity(0.36))
                    .frame(width: size.width * 0.47, height: size.height * 0.05)
                    .blur(radius: size.height * 0.027)
                    .position(x: size.width * 0.37, y: size.height * 0.91)
                LinearGradient(colors: [.clear, .clear, .black.opacity(0.68)],
                               startPoint: .top, endPoint: .bottom)
            }
            .animation(reduced ? nil : .easeInOut(duration: 0.85), value: album?.id)
        }
    }
}

/// Diffused light from the sleeve, with a separate pool of light under the deck.
private struct StageLighting: View {
    let album: Album?
    let catalog: AlbumCatalog
    let playing: Bool
    let showcase: Bool
    var graphite = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let radius = max(size.width, size.height)
            ZStack {
                Color(white: 0.035)
                if let album = album, let url = catalog.resource(named: album.artwork),
                   let image = ArtCache.thumbnail(url, pixels: 64) {
                    Image(uiImage: image).resizable()
                        .frame(width: 160, height: 160)
                        .blur(radius: 20, opaque: true)
                        .saturation(graphite ? 0.45 : 1.65).brightness(0.06)
                        .opacity(graphite ? 0.24 : 1)
                        .scaleEffect(x: size.width / 150, y: size.height / 150)
                        .id(album.id).transition(.opacity)
                }
                LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.52), .black.opacity(0.89)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [.white.opacity(0.25), .clear],
                               center: UnitPoint(x: 0.25, y: 0.42), startRadius: 0, endRadius: radius * 0.41)
                if let album = album {
                    SpeakerGlow(color: ArtCache.tint(catalog.resource(named: album.artwork), sampleRight: true),
                                active: playing && !reduced, showcase: showcase)
                        .opacity(graphite ? 0.28 : 1)
                }
                Ellipse().fill(changerPaper.opacity(0.23))
                    .frame(width: size.width * 0.43, height: size.height * 0.05)
                    .blur(radius: size.height * 0.035)
                    .position(x: size.width * 0.26, y: size.height * 0.91)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .animation(reduced ? nil : .easeInOut(duration: 0.72), value: album?.id)
        }
        .accessibilityHidden(true)
    }
}

/// Limit metering updates to the light layer, leaving cover and controls static.
private struct SpeakerGlow: View {
    let color: Color
    let active: Bool
    let showcase: Bool
    @EnvironmentObject private var cue: PlaybackCue
    @Environment(\.scenePhase) private var scene
    @State private var intensity = 0.0

    var body: some View {
        GeometryReader { proxy in
            let radius = max(proxy.size.width, proxy.size.height)
            ZStack {
                RadialGradient(colors: [color, .clear], center: UnitPoint(x: 0.73, y: 0.32),
                               startRadius: radius * 0.12, endRadius: radius * 0.46)
                RadialGradient(colors: [color, .clear], center: UnitPoint(x: 0.25, y: 0.92),
                               startRadius: 0, endRadius: radius * 0.33)
            }
            .saturation(1.8)
            .blendMode(.plusLighter)
            .opacity(0.25 + intensity * (showcase ? 0.72 : 0.45))
        }
        .task(id: active && scene == .active) {
            guard active, scene == .active else { intensity = 0; return }
            let meter = UUID()
            cue.beginMetering(meter)
            defer { cue.endMetering(meter) }
            while !Task.isCancelled {
                let level = cue.outputLevel()
                withAnimation(.linear(duration: 0.09)) {
                    intensity = max(level, intensity * 0.78)
                }
                do { try await Task.sleep(nanoseconds: 90_000_000) } catch { return }
            }
        }
    }
}
