import SwiftUI

/// Both iPad surfaces use the same host and the same playback session.
struct PadPlayerView: View {
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    @StateObject private var shelf: ShelfStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Display { case equipment, artwork }
    @State private var display: Display?
    @State private var section: GallerySection?
    @State private var query = ""

    init(catalog: AlbumCatalog, host: TurntableHost) {
        self.catalog = catalog
        self.host = host
        _shelf = StateObject(wrappedValue: ShelfStore(albums: catalog.albums, initialDisplayCount: 4))
    }

    var body: some View {
        ZStack {
            if display == .artwork {
                ArtworkPlayer(catalog: catalog, state: host.playback) {
                    navigate(to: nil)
                }
                .transition(.opacity)
            } else if display == .equipment {
                TurntableView(catalog: catalog, host: host) {
                    navigate(to: nil)
                }
                .transition(.opacity)
            } else {
                PadLibraryView(catalog: catalog, host: host, shelf: shelf, openTurntable: {
                    navigate(to: .equipment)
                }, openArtwork: {
                    navigate(to: .artwork)
                }, section: $section, query: $query)
                .transition(.opacity)
            }
        }
        .foregroundColor(Color(white: 0.94))
        .tint(.white)
        .statusBarHidden()
        .onChange(of: host.playback.albumID) { id in
            if let id = id { shelf.focus(id) }
        }
        .onChange(of: host.playback) { state in
            if state.phase == .playing, let id = state.albumID { shelf.recordPlayback(id) }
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

    private func navigate(to destination: Display?) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            display = destination
        }
    }
}

private enum PadLibrarySheet: String, Identifiable {
    case album, reorder
    var id: Self { self }
}

private struct PadLibraryView: View {
    @EnvironmentObject private var formats: FormatSelectionStore
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    @ObservedObject var shelf: ShelfStore
    let openTurntable: () -> Void
    let openArtwork: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var section: GallerySection?
    @Binding var query: String
    @State private var sheet: PadLibrarySheet?
    @FocusState private var searchFocused: Bool

    private var recentlyAdded: [Album] {
        shelf.albums.sorted { ($0.addedOn ?? "") > ($1.addedOn ?? "") }
    }

    private var browseAlbums: [Album] {
        let albums: [Album]
        switch section {
        case .display: albums = shelf.display
        case .played: albums = shelf.recent
        case .added: albums = recentlyAdded
        default: albums = shelf.albums.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
        return albums.filter { album in
            query.isEmpty || ([album.title, album.artist] + album.tracks.map(\.title))
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 780 && geo.size.width > geo.size.height * 1.12 && !textSize.isAccessibilitySize
            let margin: CGFloat = geo.size.width >= 760 ? geo.size.width * 0.04 : 20
            let contentWidth = max(0, geo.size.width - margin * 2)
            let inspectorWidth = wide ? max(200, contentWidth * 0.23) : 0
            let galleryWidth = wide ? contentWidth - inspectorWidth - 49 : contentWidth

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, margin)
                    .padding(.top, wide ? 38 : 26)
                    .padding(.bottom, wide ? 30 : 12)

                if host.permissionDenied {
                    Button { host.start() } label: {
                        Text(permissionMessage).font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(.horizontal, margin).padding(.bottom, 10)
                }

                GeometryReader { content in
                    HStack(alignment: .top, spacing: 24) {
                        gallery(width: galleryWidth, wide: wide, height: content.size.height)
                            .frame(width: galleryWidth)

                        if wide {
                            Rectangle().fill(.white.opacity(0.13)).frame(width: 1)
                                .padding(.vertical, 12)

                            ScrollView {
                                if let album = shelf.focusedAlbum {
                                    PadAlbumInspector(album: album, catalog: catalog, host: host, shelf: shelf)
                                } else {
                                    Text("Choose a record").foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .scrollIndicators(.hidden)
                            .frame(width: inspectorWidth)
                            .padding(.top, 22)
                        }
                    }
                    .padding(.horizontal, margin)
                }

                PadNowPlaying(catalog: catalog, host: host, compact: !wide) {
                    if let album = host.playback.albumID.flatMap({ catalog.album(id: $0) }) {
                        select(album, wide: wide)
                    }
                }
                .padding(.horizontal, margin)
                .background {
                    Rectangle().fill(.ultraThinMaterial)
                        .overlay(Color.black.opacity(0.33))
                        .overlay(alignment: .top) {
                            Rectangle().fill(.white.opacity(0.10)).frame(height: 1)
                        }
                        .ignoresSafeArea(edges: .bottom)
                }
            }
        }
        .background {
            PadAtmosphere(album: shelf.focusedAlbum, catalog: catalog)
        }
        .buttonStyle(.plain)
        .sheet(item: $sheet) { item in
            switch item {
            case .album:
                if let album = shelf.focusedAlbum {
                    NavigationView {
                        ScrollView {
                            PadAlbumInspector(album: album, catalog: catalog, host: host, shelf: shelf)
                                .frame(maxWidth: 450)
                                .padding(24)
                                .frame(maxWidth: .infinity)
                        }
                        .background { PadAtmosphere(album: album, catalog: catalog) }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { sheet = nil }
                            }
                        }
                    }
                    .navigationViewStyle(.stack)
                    .preferredColorScheme(.dark)
                }
            case .reorder:
                ReorderRecords(shelf: shelf, catalog: catalog)
                    .preferredColorScheme(.dark)
            }
        }
    }

    @AppStorage("sonavia.cdEquipment.v1") private var equipment: CDEquipment = .vertical

    private var equipmentMenu: some View {
        Menu {
            Picker("CD equipment", selection: $equipment) {
                ForEach(CDEquipment.allCases) { item in Text(item.title).tag(item) }
            }
            if host.playback.albumID != nil {
                Button("Eject CD") { host.handle(.eject) }
                Button("Shuffle", action: { host.handle(.setShuffle(host.playback.shuffleEnabled != true)) })
                    .accessibilityValue(host.playback.shuffleEnabled == true ? "On" : "Off")
                if let mode = host.playback.repeatMode {
                    Button("Repeat · " + mode.label) { host.handle(.setRepeat(mode.nextMode)) }
                }
            }
            Section {
                Text(host.status)
                Button("Retry network") { host.start() }
                if host.rememberedController {
                    Button("Forget paired iPhone", role: .destructive) { host.forgetController() }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
        }
        .accessibilityLabel("CD equipment")
        .accessibilityValue(equipment.title)
    }

    private var header: some View {
        HStack(spacing: 16) {
            if let section = section {
                Button {
                    self.section = nil
                    query = ""
                    searchFocused = false
                } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }.accessibilityLabel("Back to Library")
                Text(section.rawValue).font(.largeTitle.weight(.light))
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text("Library")
                    .font(.largeTitle.weight(.light))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)

            FormatSelector(catalog: catalog)
            if formats.active != .vinyl {
                iconButton("square.grid.2x2", "Collection") { section = .all; query = "" }
            }
            Button(action: openTurntable) {
                ViewThatFits(in: .horizontal) {
                    Label(formats.active.playerTitle, systemImage: "record.circle")
                        .font(.title3)
                    Image(systemName: "record.circle").font(.title2)
                }
                .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(formats.active.playerTitle)
            Button(action: openArtwork) {
                Image(systemName: "photo.artframe")
                    .font(.title2.weight(.light))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Artwork mode")
            if formats.active == .cd { equipmentMenu }

            Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 24)

            Button {
                section = .all
                searchFocused = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.title2.weight(.light))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Search library")
        }
    }

    @ViewBuilder private func gallery(width: CGFloat, wide: Bool, height: CGFloat) -> some View {
        if section != nil {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Albums, artists or songs", text: $query)
                        .focused($searchFocused)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Search")
                    if !query.isEmpty {
                        iconButton("xmark.circle.fill", "Clear search") { query = "" }
                    }
                    if section == .display {
                        iconButton("slider.horizontal.3", "Arrange On Display") { sheet = .reorder }
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: wide ? 128 : 96), spacing: 16)], spacing: 20) {
                        ForEach(browseAlbums) { album in
                            cover(album, wide: wide)
                        }
                    }
                    .padding(.vertical, 5)
                    if browseAlbums.isEmpty {
                        Text("No records").foregroundStyle(.secondary).padding(32)
                    }
                }
            }
        } else {
            let count = wide || width >= 600 ? 4 : 3
            let columns = CGFloat(count)
            let availableWidth = max(44, (width - 12 - (columns - 1) * 16) / columns)
            // On a standard landscape iPad, leave enough height for all three shelves.
            let rowHeight = formats.active == .vinyl ? 40.0 : 70.0
            let side = wide ? min(availableWidth, max(availableWidth * 0.88, (height - 3 * rowHeight - 2 * 20 - 22) / 3)) : availableWidth
            let gap = max(16, (width - 12 - side * columns) / (columns - 1))

            ScrollView {
                VStack(spacing: 20) {
                    row(.display, albums: shelf.display, side: side, gap: gap, wide: wide)
                    row(.played, albums: shelf.recent, side: side, gap: gap, wide: wide)
                    row(.added, albums: recentlyAdded, side: side, gap: gap, wide: wide)
                    if formats.active != .vinyl {
                        row(.all, albums: shelf.albums, side: side, gap: gap, wide: wide)
                    }
                }
                .padding(.bottom, 10)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func row(_ section: GallerySection, albums: [Album], side: CGFloat, gap: CGFloat, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                self.section = section
                query = ""
            } label: {
                HStack {
                    Text(section == .all && formats.active != .vinyl ? (formats.active == .cassette ? "Your tapes" : "Your CDs") : section.rawValue).font(.body)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(.isHeader)

            if albums.isEmpty {
                Text(section == .played ? "Your listening history appears here." : "Pin records to display them here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: side / formats.active.objectRatio, alignment: .leading)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: gap) {
                        ForEach(albums) { album in
                            cover(album, wide: wide)
                                .frame(width: side)
                        }
                    }
                    .padding(.horizontal, 6)
                }
            }

            LinearGradient(colors: [Color(white: 0.49), Color(white: 0.23), Color(white: 0.09)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 4)
                .shadow(color: .black.opacity(0.85), radius: 6, y: 5)
                .accessibilityHidden(true)
        }
    }

    private func cover(_ album: Album, wide: Bool) -> some View {
        Button { select(album, wide: wide) } label: {
            Group {
                if formats.active == .vinyl { GalleryCover(album: album, catalog: catalog) }
                else { MediaAlbumTile(album: album, catalog: catalog, format: formats.active) }
            }
                .overlay(alignment: .bottomTrailing) {
                    if host.playback.albumID == album.id &&
                        (host.playback.phase == .playing || host.playback.phase == .loading || host.playback.phase == .paused) {
                        Image(systemName: host.playback.phase == .paused ? "pause.fill" : "waveform")
                            .font(.caption.weight(.semibold))
                            .padding(7)
                            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
                            .padding(5)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityLabel(album.title + ", " + album.artist)
        .accessibilityAddTraits(shelf.focusedID == album.id ? .isSelected : [])
        .contextMenu { pinButton(album, shelf: shelf) }
    }

    private func select(_ album: Album, wide: Bool) {
        shelf.focus(album.id)
        searchFocused = false
        if !wide { sheet = .album }
    }
}

private struct PadAlbumInspector: View {
    @EnvironmentObject private var formats: FormatSelectionStore
    let album: Album
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    @ObservedObject var shelf: ShelfStore

    private var current: Bool { host.playback.albumID == album.id }
    private var playing: Bool { current && (host.playback.phase == .playing || host.playback.phase == .loading) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            MediaObject(album: album, catalog: catalog, format: formats.active)
                .shadow(color: .black.opacity(0.4), radius: 10, y: 6)
                .accessibilityLabel(album.title + " album artwork")

            VStack(alignment: .leading, spacing: 6) {
                Text(album.title).font(.title.weight(.light)).accessibilityAddTraits(.isHeader)
                Text(album.artist).font(.title3.weight(.regular)).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array(album.tracks.enumerated()), id: \.element.id) { index, track in
                    let active = current && host.playback.trackID == track.id
                    Button {
                        host.handle(.playTrack(album: album.id, track: track.id))
                    } label: {
                        HStack(spacing: 10) {
                            if active {
                                Image(systemName: playing ? "waveform" : "pause.fill")
                                    .foregroundStyle(.white)
                                    .frame(width: 18, alignment: .leading)
                            } else {
                                Text("\(index + 1)")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, alignment: .leading)
                            }
                            Text(track.title).frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(timeLabel(track.duration)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(track.title)
                    .accessibilityValue(timeLabel(track.duration))
                    .accessibilityAddTraits(active ? .isSelected : [])
                    if track.id != album.tracks.last?.id {
                        Divider().overlay(.white.opacity(0.035))
                    }
                }
            }
            .padding(.top, 2)

            Button {
                if current && host.playback.phase != .finished && host.playback.phase != .idle {
                    host.handle(playing ? .pause : .play)
                } else {
                    host.handle(.playAlbum(album.id))
                }
            } label: {
                Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: 200, minHeight: 48)
                    .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(playing ? "Pause album" : "Play album")
            .disabled(album.tracks.isEmpty)
            .padding(.top, 8)

            if current, let error = host.playback.error {
                Text(error).font(.footnote).foregroundColor(WingmanColor.amber)
            }
        }
        .buttonStyle(.plain)
        .contextMenu { pinButton(album, shelf: shelf) }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PadNowPlaying: View {
    @EnvironmentObject private var formats: FormatSelectionStore
    let catalog: AlbumCatalog
    @ObservedObject var host: TurntableHost
    let compact: Bool
    let showAlbum: () -> Void

    var body: some View {
        let state = host.playback
        let album = state.albumID.flatMap { catalog.album(id: $0) }
        let track = album?.tracks.first { $0.id == state.trackID }

        VStack(spacing: 0) {
            HStack(spacing: compact ? 10 : 24) {
                Button(action: showAlbum) {
                    HStack(spacing: 12) {
                        if let album = album {
                            MediaObject(album: album, catalog: catalog, format: formats.active)
                                .frame(width: 50, height: 50)
                        } else {
                            Rectangle().fill(.white.opacity(0.05))
                                .overlay { Image(systemName: "opticaldisc").foregroundStyle(.secondary) }
                                .frame(width: 50, height: 50)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track?.title ?? album?.title ?? "Choose a record")
                                .font(.subheadline.weight(.medium))
                            if let album = album {
                                Text(state.phase == .loading ? "Loading…" : album.artist)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .disabled(album == nil)
                .accessibilityHint("Show album in library")
                .frame(maxWidth: compact ? .infinity : 260, alignment: .leading)

                if !compact {
                    PadTrackSlider(state: state, inline: true, send: host.handle)
                        .id(state.trackID)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }

                PadTransport(state: state, spacious: false, send: host.handle)
            }
            .frame(minHeight: 64)

            if compact {
                PadTrackSlider(state: state, inline: true, send: host.handle)
                    .id(state.trackID)
                    .padding(.bottom, 5)
            }

            if let error = state.error {
                Text(error).font(.footnote).foregroundColor(WingmanColor.amber).padding(.bottom, 8)
            }
        }
    }
}

struct PadAtmosphere: View {
    let album: Album?
    let catalog: AlbumCatalog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let radius = max(geo.size.width, geo.size.height)
            let art = album.flatMap { catalog.resource(named: $0.artwork) }
            ZStack {
                Color(red: 0.044, green: 0.047, blue: 0.057)
                RadialGradient(colors: [Color(red: 0.10, green: 0.18, blue: 0.28).opacity(0.52), .clear],
                               center: UnitPoint(x: 0.72, y: 0.28), startRadius: 0, endRadius: radius * 0.65)
                if let art = art {
                    RadialGradient(colors: [ArtCache.tint(art).opacity(0.58), .clear],
                                   center: UnitPoint(x: 0.08, y: 0.03), startRadius: 0, endRadius: radius * 0.54)
                        .id(art).transition(.opacity)
                    RadialGradient(colors: [ArtCache.tint(art, sampleRight: true).opacity(0.30), .clear],
                                   center: UnitPoint(x: 0.9, y: 0.96), startRadius: 0, endRadius: radius * 0.45)
                        .id(art.absoluteString + "-right").transition(.opacity)
                }
            }
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: album?.id)
    }
}
