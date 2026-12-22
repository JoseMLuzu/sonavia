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

struct VerticalCDPlayer<Header: View>: View {
    let catalog: AlbumCatalog
    let state: PlaybackState
    let enabled: Bool
    let canEject: Bool
    let send: (PlaybackCommand) -> Void
    @ViewBuilder let header: () -> Header
    @Environment(\.dynamicTypeSize) private var textSize

    private var album: Album? { state.albumID.flatMap { catalog.album(id: $0) } }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let wide = width >= 720 && width > height * 1.05 && !textSize.isAccessibilitySize
            if wide {
                VStack(spacing: 8) {
                    ZStack {
                        Text("Sonavia").font(.largeTitle.weight(.light))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        header()
                    }
                    .padding(.horizontal, width * 0.045)
                    HStack(alignment: .center, spacing: 0) {
                        VerticalMagazine(catalog: catalog, state: state, enabled: enabled, canEject: canEject, send: send)
                            .frame(width: width * 0.43)
                        details(coverSize: min(width * 0.39, height * 0.51))
                            .frame(width: width * 0.49)
                    }
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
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
            GeometryReader { geo in
                let radius = max(geo.size.width, geo.size.height)
                ZStack {
                    Color(white: 0.045)
                    RadialGradient(colors: [Color(white: 0.22), Color(white: 0.075), .clear],
                                   center: UnitPoint(x: 0.26, y: 0.46), startRadius: 0, endRadius: radius * 0.58)
                    if let album = album {
                        RadialGradient(colors: [ArtCache.tint(catalog.resource(named: album.artwork)).opacity(0.18), .clear],
                                       center: .bottomTrailing, startRadius: 0, endRadius: radius * 0.54)
                    }
                }
            }
            .ignoresSafeArea()
        }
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

    private var active: Bool { state.phase == .playing || state.phase == .loading }

    var body: some View {
        HStack(spacing: 10) {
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

            Spacer(minLength: 0)
            transport("backward.end.fill", "Previous track", .previous)
            Spacer(minLength: 0)

            Button { send(active ? .pause : .play) } label: {
                Image(systemName: active ? "pause.fill" : "play.fill")
                    .font(.system(size: 28, weight: .medium))
                    .frame(width: 72, height: 72)
                    .overlay(Circle().strokeBorder(changerPaper.opacity(0.90), lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled || state.albumID == nil)
            .accessibilityLabel(active ? "Pause" : "Resume")
            .accessibilityIdentifier("vertical.togglePlayback")

            Spacer(minLength: 0)
            transport("forward.end.fill", "Next track", .next)
                .disabled(state.phase == .finished)
            Spacer(minLength: 0)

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
        .frame(maxWidth: .infinity)
    }

    private func transport(_ symbol: String, _ label: String, _ command: PlaybackCommand) -> some View {
        Button { send(command) } label: {
            Image(systemName: symbol).font(.system(size: 24, weight: .medium))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled || state.albumID == nil)
        .accessibilityLabel(label)
    }
}

/// Six fixed seats and a motorized carriage. Playback commands are issued immediately.
/// The mechanism follows confirmed album IDs and never changes the playback clock.
private struct VerticalMagazine: View {
    let catalog: AlbumCatalog
    let state: PlaybackState
    let enabled: Bool
    let canEject: Bool
    let send: (PlaybackCommand) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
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
    private var pageCount: Int { max(1, (catalog.albums.count + capacity - 1) / capacity) }
    private var visibleAlbums: [Album] {
        Array(catalog.albums.dropFirst(page * capacity).prefix(capacity))
    }

    var body: some View {
        GeometryReader { geo in
            let showControls = pageCount > 1 || (state.albumID != nil && canEject)
            let rackHeight = max(240, geo.size.height - (showControls ? 51 : 10))
            let rackWidth = min(geo.size.width * 0.92, rackHeight * 0.285)
            VStack(spacing: 3) {
                magazine(width: rackWidth, height: rackHeight)
                    .frame(width: rackWidth, height: rackHeight)
                    .shadow(color: .black.opacity(0.80), radius: 16, y: 13)
                if showControls {
                    pageControls(compact: geo.size.width < 160)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { follow(state.albumID) }
        .onChange(of: state.albumID) { follow($0) }
        .onChange(of: reduced) { if $0 { follow(state.albumID) } }
        .onDisappear { motionTask?.cancel() }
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
        let inset = max(10, width * 0.065)
        let step = (height - inset * 2) / CGFloat(capacity)
        let discSize = min(width * 0.66, step * 0.965)
        let discX = width * 0.44
        let railX = width * 0.84
        let channelX = width * 0.93
        let headSize = discSize * 0.27
        let headX = railX - (railX - discX) * extensionAmount
        let headY = inset + step * (carriageRow + 0.5)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [Color(white: 0.45), Color(white: 0.16), Color(white: 0.065), Color(white: 0.16)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.35), lineWidth: 1))

            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.12), Color(white: 0.032), Color(white: 0.085)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.7), lineWidth: 1))
                .padding(.horizontal, width * 0.045)
                .padding(.vertical, 6)

            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [.black, Color(white: 0.16), .black],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: width * 0.095, height: height - inset * 2)
                .position(x: channelX, y: height / 2)

            ForEach(0..<capacity, id: \.self) { row in
                let album = visibleAlbums.indices.contains(row) ? visibleAlbums[row] : nil
                seat(album, position: page * capacity + row, size: discSize)
                    .frame(width: discSize, height: discSize)
                    .position(x: discX, y: inset + step * (CGFloat(row) + 0.5))
            }

            Capsule().fill(changerMetal)
                .frame(width: max(4, width * 0.026), height: height - inset * 2)
                .shadow(color: .black.opacity(0.8), radius: 2, x: 2)
                .position(x: railX, y: height / 2)
                .allowsHitTesting(false)

            RoundedRectangle(cornerRadius: 2).fill(changerMetal)
                .frame(width: width * 0.085, height: 5)
                .position(x: channelX, y: inset)
                .allowsHitTesting(false)

            if let transferAlbum = transferAlbumID.flatMap({ catalog.album(id: $0) }) {
                ChangerDisc(album: transferAlbum, catalog: catalog, playing: false)
                    .frame(width: discSize * 0.94, height: discSize * 0.94)
                    .rotation3DEffect(.degrees(transferAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.08)
                    .position(x: discX + (channelX - discX) * transferAcross,
                              y: inset + step * (transferRow + 0.5))
                    .allowsHitTesting(false)
            }

            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Color(white: 0.74), Color(white: 0.38), Color(white: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: max(headSize * 0.6, (railX - headX) + headSize * 0.30), height: max(5, headSize * 0.32))
                .position(x: (headX + railX) / 2, y: headY)
                .shadow(color: .black.opacity(0.75), radius: 3, y: 3)
                .allowsHitTesting(false)

            ZStack {
                Circle().fill(AngularGradient(colors: [.gray, .white, .gray, .black, .white, .gray], center: .center))
                Circle().strokeBorder(.white.opacity(0.40), lineWidth: 0.7)
                Circle().fill(Color(white: 0.13)).frame(width: headSize * 0.20)
                Circle().fill(.white.opacity(0.35)).frame(width: headSize * 0.07)
                    .offset(x: -headSize * 0.025, y: -headSize * 0.025)
            }
            .frame(width: headSize, height: headSize)
            .scaleEffect(1 + lift * 0.095)
            .position(x: headX, y: headY)
            .shadow(color: .black.opacity(0.8), radius: 1 + lift * 4, x: 1 + lift, y: 1 + lift * 5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.16), .clear, .clear, .black.opacity(0.30)],
                                             startPoint: .leading, endPoint: .trailing))
                .frame(width: width, height: height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .bottom) {
            Rectangle().fill(changerMetal).frame(height: 6)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) {
            HStack {
                Capsule().fill(changerMetal).frame(width: width * 0.12, height: 4)
                Spacer()
                Capsule().fill(changerMetal).frame(width: width * 0.12, height: 4)
            }.padding(.horizontal, width * 0.12)
                .offset(y: 4)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func seat(_ album: Album?, position: Int, size: CGFloat) -> some View {
        let selected = album != nil && album?.id == state.albumID
        ZStack {
            Circle().fill(.black.opacity(0.9))
                .overlay(Circle().strokeBorder(.white.opacity(0.10), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.85), radius: 3, y: 4)

            if let album = album, transferAlbumID != album.id {
                Button {
                    if selected {
                        if state.phase == .paused || state.phase == .finished { send(.play) }
                    } else { send(.playAlbum(album.id)) }
                } label: {
                    ChangerDisc(album: album, catalog: catalog,
                                playing: enabled && selected && seatedAlbumID == album.id && state.phase == .playing)
                        .frame(width: size * 0.94, height: size * 0.94)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .accessibilityLabel("Select CD, " + album.title)
                .accessibilityValue("Disc \(position + 1)" + (selected ? ", selected" : ""))
                .accessibilityAddTraits(selected ? .isSelected : [])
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
                try await wait(0.10)
                seatedAlbumID = id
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
                Circle().fill(AngularGradient(colors: [.gray, .white, Color(white: 0.25), .gray, .white, .gray], center: .center))
                DiscMotor(playing: playing) {
                    MediaArtwork(album: album, catalog: catalog)
                        .frame(width: size * 0.962, height: size * 0.962)
                        .clipShape(Circle())
                }
                Circle().fill(LinearGradient(colors: [.white.opacity(0.14), .clear, .clear, .black.opacity(0.19)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(0.6, size * 0.006))
                Circle().fill(.black.opacity(0.37)).frame(width: size * 0.16)
                Circle().strokeBorder(.white.opacity(0.33), lineWidth: max(0.6, size * 0.006))
                    .frame(width: size * 0.12)
                Circle().fill(Color(white: 0.045)).frame(width: size * 0.075)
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
