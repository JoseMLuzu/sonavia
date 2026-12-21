import SwiftUI
import UIKit

private enum LibraryPalette {
    static let ink = Color(white: 0.95)
    static let secondary = Color(white: 0.68)
    static let line = Color.white.opacity(0.14)
    static let accent = Color(white: 0.87)
    static let paper = Color(white: 0.04)
}

private struct LibraryPaper: View {
    var body: some View { LibraryPalette.paper.ignoresSafeArea() }
}

private enum LibrarySheet: String, Identifiable {
    case turntables, reorder
    var id: String { rawValue }
}

struct LibraryView: View {
    let catalog: AlbumCatalog
    @ObservedObject var controller: LibraryController
    @StateObject private var shelf: ShelfStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section: GallerySection?
    @State private var presentedSheet: LibrarySheet?
    @State private var openedAlbum: Album?
    @Namespace private var sleeveTransition
    @State private var sourceKey = ""
    @State private var search = false
    @State private var ambient: [String: Album] = [:]

    init(catalog: AlbumCatalog, controller: LibraryController) {
        self.catalog = catalog
        self.controller = controller
        _shelf = StateObject(wrappedValue: ShelfStore(albums: catalog.albums))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                library(geometry)
                    .opacity(section == nil && openedAlbum == nil ? 1 : 0)
                    .accessibilityHidden(section != nil || openedAlbum != nil)
                    .allowsHitTesting(section == nil && openedAlbum == nil)
                if let section = section {
                    AlbumBrowser(section: section, catalog: catalog, shelf: shelf, namespace: sleeveTransition, liftedKey: openedAlbum == nil ? nil : sourceKey, open: open,
                                 back: { self.section = nil }, edit: { presentedSheet = .reorder }, startSearch: search)
                        .opacity(openedAlbum == nil ? 1 : 0)
                        .allowsHitTesting(openedAlbum == nil).accessibilityHidden(openedAlbum != nil)
                }
                if let album = openedAlbum {
                    AlbumDetailView(album: album, catalog: catalog, controller: controller,
                                    namespace: sleeveTransition, sourceKey: sourceKey, availableWidth: geometry.size.width, play: { play(album, track: $0) },
                                    back: { withAnimation(motion) { openedAlbum = nil } })
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.965)))
                }
            }
        }
        .background(LibraryPalette.paper.ignoresSafeArea())
        .foregroundColor(LibraryPalette.ink).buttonStyle(.plain)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 2) {
                Button { presentedSheet = .turntables } label: {
                    Label(controller.isLocal ? "This iPhone" : "iPad Remote", systemImage: controller.isLocal ? "iphone" : "ipad")
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                }.accessibilityLabel("Playback destination")
                    .accessibilityValue(controller.isLocal ? "This iPhone" : "iPad Remote")

                if let code = controller.pairingCode { pairingBanner(code: code) }
                if controller.playback.albumID != nil || !controller.isLocal {
                    MiniPlayer(catalog: catalog, controller: controller, showAlbum: { album in
                        if openedAlbum?.id != album.id { open(album, key: "mini-" + album.id) }
                    }, chooseDevice: { presentedSheet = .turntables })
                    .padding(.horizontal, 12)
                }
            }
        }
        .onChange(of: controller.playback) { state in
            if controller.canControlPlayback, state.phase == .playing, let id = state.albumID { shelf.recordPlayback(id) }
        }
        .onChange(of: controller.phase) { phase in
            if phase == .connected, controller.playback.phase == .playing, let id = controller.playback.albumID { shelf.recordPlayback(id) }
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .turntables:
                DevicePicker(controller: controller, chooseLocal: {
                    controller.disconnect()
                    presentedSheet = nil
                }) { device in
                    controller.select(device)
                    presentedSheet = nil
                }.presentationDetents([.medium, .large])
            case .reorder:
                ReorderRecords(shelf: shelf, catalog: catalog).presentationDetents([.medium, .large])
            }
        }
    }

    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }

    private func library(_ geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Library").font(.largeTitle.weight(.regular)).accessibilityAddTraits(.isHeader)
                Spacer()
                iconButton("square.grid.2x2", "All Albums") { browse(.all) }
                iconButton("magnifyingglass", "Search library") { browse(.all, searching: true) }
            }.padding(.horizontal, 20).padding(.top, 6)
            ScrollView {
                VStack(spacing: max(20, min(50, geometry.size.height * 0.053))) {
                    gallery(.display, shelf.display, geometry.size.width)
                    gallery(.played, shelf.recent, geometry.size.width)
                    gallery(.added, shelf.albums.sorted { ($0.addedOn ?? "") > ($1.addedOn ?? "") }, geometry.size.width)
                }.padding(.top, 16).padding(.bottom, 18)
                if !controller.isLocal && controller.issue != nil {
                    Button(controller.issue ?? "Turntables") { presentedSheet = .turntables }.font(.footnote).padding()
                }
            }
        }.background(GalleryAtmosphere(albums: [ambient[GallerySection.display.rawValue] ?? shelf.display.first,
                                                  ambient[GallerySection.played.rawValue] ?? ambient[GallerySection.added.rawValue] ?? shelf.albums.last].compactMap { $0 }, catalog: catalog))
    }

    private func gallery(_ group: GallerySection, _ albums: [Album], _ width: CGFloat) -> some View {
        GalleryRow(section: group, albums: albums, catalog: catalog, width: width, shelf: shelf, namespace: sleeveTransition, liftedKey: openedAlbum == nil ? nil : sourceKey, open: open,
                   expand: { browse(group) }, visible: { ambient[group.rawValue] = $0 })
    }

    private func browse(_ group: GallerySection, searching: Bool = false) {
        search = searching
        section = group
    }

    private func open(_ album: Album, key: String) {
        sourceKey = key
        shelf.focus(album.id)
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(motion) { openedAlbum = album }
    }

    private func play(_ album: Album, track: String?) {
        controller.playAlbum(album.id, track: track)
    }
    private func pairingBanner(code: String) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Compare this code on the iPad")
                    .font(.caption)
                    .foregroundColor(WingmanColor.paper)
                Text(code)
                    .font(.system(.title2, design: .monospaced).weight(.medium))
                    .tracking(4)
                    .foregroundColor(WingmanColor.amber)
            }
            Spacer(minLength: 0)
            if controller.needsCodeConfirmation {
                Button("Codes match") { controller.confirmCode() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(WingmanColor.amber, in: Capsule())
            } else {
                Text("Approve on iPad")
                    .font(.caption)
                    .foregroundColor(WingmanColor.paper)
            }
        }
        .padding(16)
        .background(WingmanColor.panel)
    }
}

private struct AlbumDetailView: View {
    let album: Album
    let catalog: AlbumCatalog
    @ObservedObject var controller: LibraryController
    let namespace: Namespace.ID
    let sourceKey: String
    let availableWidth: CGFloat
    let play: (String?) -> Void
    let back: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var extracted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            iconButton("chevron.left", "Back", back)
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    SleeveAndRecord(album: album, catalog: catalog, namespace: namespace, sourceKey: sourceKey, extracted: extracted && !reduceMotion,
                                    width: min(availableWidth - 40, 460))
                        .padding(.vertical, 16)
                    Text(album.title).font(.largeTitle).accessibilityAddTraits(.isHeader)
                    HStack {
                        Text(album.artist).foregroundStyle(.secondary)
                        Spacer()
                        if controller.canControlPlayback && controller.playback.albumID == album.id {
                            Text(controller.playback.phase.label).font(.caption)
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(album.tracks.enumerated()), id: \.element.id) { index, track in
                            Button { play(track.id) } label: {
                                HStack(spacing: 14) {
                                    Text(String(format: "%02d", index+1)).foregroundStyle(.secondary)
                                    Text(track.title)
                                    Spacer()
                                    if controller.canControlPlayback && controller.playback.trackID == track.id {
                                        Image(systemName: "waveform").accessibilityLabel("Current track")
                                    }
                                    Text(timeLabel(track.duration)).monospacedDigit().foregroundStyle(.secondary)
                                }.font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                            }
                        }
                    }.padding(.top, 18)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { play(nil) } label: {
                Label(controller.isLocal ? "Play" : "Play on Turntable", systemImage: "play").frame(minHeight: 50)
            }
        }
        .padding(.horizontal, 20).background(LibraryPalette.paper.ignoresSafeArea())
        .task(id: controller.albumSendEvent) {
            guard controller.albumSendEvent?.albumID == album.id, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.18)) { extracted = true }
            try? await Task.sleep(nanoseconds: 190_000_000)
            if !Task.isCancelled { withAnimation(.easeIn(duration: 0.15)) { extracted = false } }
        }
    }
}
private struct SleeveAndRecord: View {
    let album: Album
    let catalog: AlbumCatalog
    let namespace: Namespace.ID
    let sourceKey: String
    let extracted: Bool
    let width: CGFloat

    var body: some View {
        let sleeveSize = width * 0.78
        let discSize = sleeveSize * 0.95
        let restingOffset = width - discSize
        let travel = min(19, width * 0.055)

        ZStack(alignment: .leading) {
            VinylDisc(album: album, catalog: catalog)
                .frame(width: discSize, height: discSize)
                .rotationEffect(.degrees(extracted ? 10 : 0))
                .offset(x: restingOffset + (extracted ? travel : 0))
            GalleryCover(album: album, catalog: catalog)
                .frame(width: sleeveSize, height: sleeveSize)
                .matchedGeometryEffect(id: sourceKey, in: namespace)
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(.black.opacity(0.25))
                        .frame(width: 2)
                }
                .offset(x: extracted ? -travel : 0)
        }
        .frame(width: width, height: sleeveSize + 10, alignment: .leading)
        .accessibilityElement(children: .ignore)
    }
}

struct VinylDisc: View {
    let album: Album
    let catalog: AlbumCatalog

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(white: 0.055))

            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                for index in 0..<62 {
                    let radius = size.width * (0.20 + Double(index) * 0.0047)
                    let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                     width: radius * 2, height: radius * 2))
                    context.stroke(ring, with: .color(.white.opacity(index % 8 == 0 ? 0.20 : 0.07)), lineWidth: 0.5)
                }
            }

            Circle()
                .fill(AngularGradient(colors: [.clear, .white.opacity(0.18), .clear, .clear, .white.opacity(0.10), .clear],
                                      center: .center, angle: .degrees(15)))

            GeometryReader { geometry in
                let labelSize = geometry.size.width * 0.33
                ZStack {
                    AlbumCover(album: album, catalog: catalog, showsTitle: false)
                        .frame(width: labelSize, height: labelSize)
                        .clipShape(Circle())
                    Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.8)
                        .frame(width: labelSize, height: labelSize)
                    Circle()
                        .fill(LibraryPalette.paper)
                        .frame(width: 5, height: 5)
                }
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
        }
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.black.opacity(0.55), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.4), radius: 9, x: 4, y: 5)
    }
}

private struct MiniPlayer: View {
    let catalog: AlbumCatalog
    @ObservedObject var controller: LibraryController
    let showAlbum: (Album) -> Void
    let chooseDevice: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var state: PlaybackState { controller.playback }
    private var album: Album? { state.albumID.flatMap { catalog.album(id: $0) } }
    private var connected: Bool { controller.canControlPlayback }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        VStack(spacing: 0) {
            if let album = album {
                let stacked = textSize >= .xxLarge
                let layout = stacked ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
                layout {
                    song(album)
                    controls
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
            } else {
                Button(action: chooseDevice) {
                    HStack(spacing: 10) {
                        Image(systemName: "airplayaudio")
                        Text(connected ? "Turntable ready" : connectionLabel)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 50).contentShape(Rectangle())
                }
            }
            if let issue = controller.playbackIssue {
                Button(action: chooseDevice) {
                    Text(issue).font(.footnote).foregroundColor(WingmanColor.amber)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 14)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundColor(LibraryPalette.ink)
        .background {
            shape.fill(.ultraThinMaterial)
            if let album = album {
                let tint = ArtCache.tint(catalog.resource(named: album.artwork))
                shape.fill(LinearGradient(colors: [tint.opacity(0.42), .black.opacity(0.15)],
                                          startPoint: .leading, endPoint: .trailing))
            }
        }
        .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.7))
        .overlay(alignment: .bottom) {
            if connected && state.duration > 0 && state.error == nil {
                GeometryReader { proxy in
                    Capsule().fill(.white.opacity(0.15))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.8))
                                .frame(width: proxy.size.width * min(1, max(0, state.elapsed / state.duration)))
                                .animation(reduceMotion ? nil : .linear(duration: 0.25), value: state.elapsed)
                        }
                }
                .id(state.trackID)
                .frame(height: 2).padding(.horizontal, 20).padding(.bottom, 3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Track progress")
                .accessibilityValue("\(timeLabel(state.elapsed)) of \(timeLabel(state.duration))")
            }
        }
        .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
        .padding(.bottom, 5)
    }

    private func song(_ album: Album) -> some View {
        let track = album.tracks.first { $0.id == state.trackID }
        let title = track?.title ?? album.title
        return HStack(spacing: 11) {
            Button(action: chooseDevice) {
                GalleryCover(album: album, catalog: catalog)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .accessibilityLabel("Select turntable")
            Button {
                if connected { showAlbum(album) } else { chooseDevice() }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(subtitle(album)).font(.caption).foregroundColor(.white.opacity(0.72))
                }
                .multilineTextAlignment(.leading)
                .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityHint(connected ? "Open \(album.title)" : "Select turntable")
        }
    }

    private func subtitle(_ album: Album) -> String {
        guard connected else { return connectionLabel }
        switch state.phase {
        case .loading: return "Loading…"
        case .paused: return "Paused · " + album.artist
        case .finished: return "Finished · " + album.artist
        default: return album.artist
        }
    }

    private var controls: some View {
        let active = state.phase == .playing || state.phase == .loading
        return HStack(spacing: 0) {
            iconButton("backward.end.fill", "Previous track") { controller.command(.previous) }
            iconButton(active ? "pause.fill" : "play.fill", active ? "Pause" : "Resume") {
                controller.command(active ? .pause : .play)
            }.font(.system(size: 22, weight: .medium))
            iconButton("forward.end.fill", "Next track") { controller.command(.next) }
                .disabled(state.phase == .finished)
        }
        .font(.system(size: 16, weight: .medium))
        .disabled(!connected)
        .opacity(connected ? 1 : 0.4)
    }

    private var connectionLabel: String {
        switch controller.phase {
        case .connecting: return "Connecting…"
        case .pairing: return "Pairing…"
        default: return "Turntable offline"
        }
    }
}

private struct ShelfRecordRow: View {
    let album: Album
    let catalog: AlbumCatalog

    var body: some View {
        HStack(spacing: 13) {
            AlbumCover(album: album, catalog: catalog, showsTitle: false)
                .frame(width: 49, height: 49)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(LibraryPalette.ink)
                Text(album.artist)
                    .font(.caption)
                    .foregroundColor(LibraryPalette.secondary)
            }
            Spacer(minLength: 6)
        }
        .padding(.vertical, 4)
    }
}

private struct ReorderRecords: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var shelf: ShelfStore
    let catalog: AlbumCatalog

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Arrange On Display")
                    .font(.system(.title))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)

            List {
                ForEach(shelf.display) { album in
                    HStack(spacing: 6) {
                        ShelfRecordRow(album: album, catalog: catalog)
                        if album.id == shelf.focusedID {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.medium))
                                .foregroundColor(LibraryPalette.accent)
                                .accessibilityLabel("Last browsed record")
                        }
                    }
                    .accessibilityIdentifier("shelfRow-\(album.id)")
                    .listRowBackground(Color.clear)
                }
                .onMove(perform: shelf.moveDisplay)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
        }
        .background { LibraryPaper() }
        .foregroundColor(LibraryPalette.ink)
        .tint(LibraryPalette.accent)
        .preferredColorScheme(.dark)
    }
}

private struct DevicePicker: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var controller: LibraryController
    let chooseLocal: () -> Void
    let select: (DiscoveredTurntable) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    Text("Playback destination")
                        .font(.system(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }

                Button {
                    chooseLocal()
                } label: {
                    HStack {
                        Label("This iPhone", systemImage: "iphone")
                        Spacer()
                        if controller.isLocal { Image(systemName: "checkmark") }
                    }.frame(minHeight: 44)
                }
                Text("Control an iPad").font(.subheadline).foregroundStyle(.secondary)

                if controller.permissionDenied || controller.issue != nil {
                    Text(controller.issue ?? permissionMessage)
                        .font(.subheadline)
                        .foregroundColor(LibraryPalette.accent)
                    Button("Retry search") { controller.start() }
                        .font(.subheadline.weight(.medium))
                }

                if controller.turntables.isEmpty {
                    HStack(spacing: 10) {
                        if !controller.permissionDenied { ProgressView() }
                        Text(controller.permissionDenied ? "Local Network access required" : "Searching for turntables…")
                            .font(.subheadline)
                    }
                    Text("Open Wingman on an iPad connected to the same Wi-Fi network.")
                        .font(.subheadline)
                        .foregroundColor(LibraryPalette.secondary)
                }

                ForEach(controller.turntables) { device in
                    Button {
                        select(device)
                    } label: {
                        HStack(spacing: 13) {
                            Image(systemName: "hifispeaker")
                                .font(.system(size: 22, weight: .light))
                                .foregroundColor(LibraryPalette.accent)
                            Text(device.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(LibraryPalette.ink)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: controller.selectedID == device.id ? "checkmark" : "chevron.right")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(LibraryPalette.accent)
                        }
                        .padding(.vertical, 15)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Rectangle().fill(LibraryPalette.line).frame(height: 1)
                }

                if controller.selectedID != nil {
                    Button("Forget pairing", role: .destructive) {
                        controller.forgetSelectedPairing()
                        dismiss()
                    }
                    .frame(minHeight: 44)
                }
            }
            .padding(24)
        }
        .task { controller.start() }
        .background { LibraryPaper() }
        .foregroundColor(LibraryPalette.ink)
        .tint(LibraryPalette.accent)
        .preferredColorScheme(.dark)
    }
}
