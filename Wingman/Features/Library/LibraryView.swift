import SwiftUI
import UIKit

private enum LibraryPalette {
    static let ink = Color(white: 0.95)
    static let secondary = Color(white: 0.68)
    static let line = Color.white.opacity(0.14)
    static let accent = Color(red: 1, green: 0.79, blue: 0.55)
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
    @EnvironmentObject private var formats: FormatSelectionStore
    @State private var showsPlayer = false
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section: GallerySection?
    @State private var presentedSheet: LibrarySheet?
    @State private var openedAlbum: Album?
    @Namespace private var sleeveTransition
    @State private var sourceKey = ""
    @State private var search = false
    @State private var query = ""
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
                    Group {
                        if search {
                            LibrarySearch(catalog: catalog, shelf: shelf, query: $query, open: open, play: play)
                        } else {
                            AlbumBrowser(section: section, catalog: catalog, shelf: shelf, namespace: sleeveTransition,
                                         liftedKey: openedAlbum == nil ? nil : sourceKey, open: open,
                                         back: { self.section = nil }, edit: { presentedSheet = .reorder })
                                .id(section)
                        }
                    }
                    .opacity(openedAlbum == nil ? 1 : 0)
                    .allowsHitTesting(openedAlbum == nil).accessibilityHidden(openedAlbum != nil)
                }
                if let album = openedAlbum {
                    AlbumDetailView(album: album, catalog: catalog, controller: controller, shelf: shelf,
                                    chooseDevice: { presentedSheet = .turntables },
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
                if let code = controller.pairingCode { pairingBanner(code: code) }
                if controller.playback.albumID != nil || !controller.isLocal {
                    MiniPlayer(catalog: catalog, controller: controller, showPlayer: { showsPlayer = true },
                               chooseDevice: { presentedSheet = .turntables })
                    .padding(.horizontal, 12)
                }
                Divider().overlay(LibraryPalette.line)
                HStack {
                    navigationButton("house.fill", "Home", selected: section != .all) {
                        openedAlbum = nil
                        section = nil
                    }
                    navigationButton("books.vertical", "Collection", selected: section == .all && !search) {
                        openedAlbum = nil
                        browse(.all)
                    }
                    navigationButton("magnifyingglass", "Search", selected: section == .all && search) {
                        openedAlbum = nil
                        browse(.all, searching: true)
                    }
                }.padding(.horizontal, 12)
            }
            .buttonStyle(.plain)
            .foregroundColor(LibraryPalette.ink)
            .background { Color(white: 0.065).ignoresSafeArea(edges: .bottom) }
        }
        .fullScreenCover(isPresented: $showsPlayer) {
            PhonePlayerView(catalog: catalog, controller: controller)
                .environmentObject(formats)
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

    private var destinationLabel: String {
        if controller.isLocal { return "This iPhone" }
        if controller.phase != .connected { return "iPad Remote · " + (controller.phase == .pairing ? "Pairing" : "Offline") }
        if let format = controller.confirmedFormat { return "iPad Remote · " + format.title }
        return "iPad Remote · Format unavailable"
    }

    private func navigationButton(_ symbol: String, _ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 19, weight: .regular))
                Text(title).font(.caption)
            }.frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(selected ? LibraryPalette.accent : Color(white: 0.62))
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }

    private func library(_ geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Library").font(.system(.title, design: .serif).weight(.medium)).accessibilityAddTraits(.isHeader)
                Spacer()
                if section == nil && openedAlbum == nil { FormatSelector(catalog: catalog) }
                iconButton(controller.isLocal ? "iphone" : "ipad", "Playback destination") {
                    presentedSheet = .turntables
                }.accessibilityValue(destinationLabel)
                if formats.active != .vinyl && controller.playback.albumID == nil {
                    iconButton("play.rectangle", "Open player") { showsPlayer = true }
                }
                if formats.active == .vinyl {
                    iconButton("magnifyingglass", "Search library") { browse(.all, searching: true) }
                }
            }.padding(.horizontal, 20).padding(.top, 6)
            if formats.active == .vinyl {
                Divider().overlay(LibraryPalette.line).padding(.horizontal, 20).padding(.top, 10)
            }
            ScrollView {
                VStack(spacing: 14) {
                    if formats.active == .vinyl {
                        vinylHome(width: max(220, geometry.size.width - 40))
                    } else {
                        if !shelf.recent.isEmpty { gallery(.played, shelf.recent, geometry.size.width) }
                        if !shelf.display.isEmpty { gallery(.display, shelf.display, geometry.size.width) }
                        formatCollection(width: geometry.size.width)
                    }
                }.padding(.top, formats.active == .vinyl ? 0 : 16).padding(.bottom, 18)
                if !controller.isLocal && controller.issue != nil {
                    Button(controller.issue ?? "Turntables") { presentedSheet = .turntables }.font(.footnote).padding()
                }
            }
        }.background {
            if formats.active == .vinyl {
                GalleryAtmosphere(albums: [shelf.display.first, shelf.recent.first].compactMap { $0 }, catalog: catalog)
            } else {
                GalleryAtmosphere(albums: [ambient[GallerySection.display.rawValue] ?? shelf.display.first,
                                                  ambient[GallerySection.played.rawValue] ?? ambient[GallerySection.added.rawValue] ?? shelf.albums.last].compactMap { $0 }, catalog: catalog)
            }
        }
    }

    private func vinylHome(width: CGFloat) -> some View {
        let added = shelf.albums.sorted { ($0.addedOn ?? "") > ($1.addedOn ?? "") }
        let state = controller.playback
        return VStack(spacing: 16) {
            if state.phase == .paused, controller.canControlPlayback,
               let album = shelf.albums.first(where: { $0.id == state.albumID }) {
                resumeShelf(album, width: width)
                let earlier = shelf.recent.filter { $0.id != album.id }
                if !earlier.isEmpty {
                    vinylRow("Rediscover", albums: earlier, section: .played, width: width, columns: 3)
                }
                if !shelf.display.isEmpty {
                    vinylRow("Your favorites", albums: shelf.display, section: .display, width: width, columns: 3)
                }
            } else {
                displayShelf(width: width)
                if !shelf.recent.isEmpty {
                    vinylRow("Recently played", albums: shelf.recent, section: .played, width: width, columns: 3)
                }
            }
            if !added.isEmpty {
                vinylRow("Recently added", albums: added, section: .added, width: width, columns: 2)
            }
        }
        .padding(.horizontal, 20)
    }

    private func shelfHeading(_ title: String) -> some View {
        Text(title).font(.system(.title2, design: .serif))
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var shelfEdge: some View {
        LinearGradient(colors: [Color(white: 0.61), Color(white: 0.26), Color(white: 0.08)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 5)
            .shadow(color: .black, radius: 5, y: 4)
            .padding(.horizontal, -9)
    }

    private func displayShelf(width: CGFloat) -> some View {
        let albums = shelf.display
        let small = width * 0.306
        let large = width - small - 8
        return VStack(spacing: 0) {
            HStack {
                Button { browse(.display) } label: { shelfHeading("On display") }
                iconButton("pencil", "Arrange On Display") { presentedSheet = .reorder }
            }
            if let first = albums.first {
                HStack(alignment: .bottom, spacing: 8) {
                    let side = albums.count == 1 ? width : large
                    sleeve(first, side: side, section: .display, record: true)
                        .overlay(alignment: .bottomTrailing) {
                            if controller.canControlPlayback {
                                AlbumPlayButton(album: first, controller: controller, compact: true)
                                    .padding(.trailing, side * 0.10 + 10).padding(.bottom, 10)
                            }
                        }
                    if albums.count > 1 {
                        VStack(spacing: 8) {
                            ForEach(albums.dropFirst().prefix(2)) { album in
                                sleeve(album, side: small, section: .display, record: false)
                            }
                        }
                    }
                }
                shelfEdge
            } else {
                Button("Choose albums") { browse(.all) }
                    .font(.subheadline).frame(minHeight: 44)
            }
        }
    }

    private func sleeve(_ album: Album, side: CGFloat, section: GallerySection, record: Bool, caption: Bool = false) -> some View {
        let key = "home-" + section.rawValue + album.id
        let cover = record ? side * 0.90 : side
        return Button { open(album, key: key) } label: {
            VStack(alignment: .leading, spacing: 10) {
                coverArt(album, side: side, key: key, cover: cover, record: record, lettering: section == .display && !caption)
                if caption {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.title).font(.caption.weight(.medium))
                        Text(album.artist).font(.caption2).foregroundColor(LibraryPalette.secondary)
                    }.lineLimit(1).frame(width: side, alignment: .leading)
                }
            }.multilineTextAlignment(.leading).contentShape(Rectangle())
        }
        .accessibilityLabel(album.title + ", " + album.artist)
        .contextMenu { pinButton(album, shelf: shelf) }
    }

    private func coverArt(_ album: Album, side: CGFloat, key: String, cover: CGFloat, record: Bool, lettering: Bool) -> some View {
        ZStack(alignment: .trailing) {
            if record {
                VinylDisc(album: album, catalog: catalog)
                    .frame(width: cover * 0.96, height: cover * 0.96)
            }
            GalleryCover(album: album, catalog: catalog)
                .frame(width: cover, height: cover)
                .matchedGeometryEffect(id: openedAlbum != nil && sourceKey == key ? key + "-hidden" : key,
                                       in: sleeveTransition)
                .overlay(alignment: .topLeading) {
                    if lettering && side > 100 {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(album.artist).font(.system(size: max(10, cover * 0.065), design: .serif))
                            Text(album.title).font(.system(size: max(9, cover * 0.043)))
                        }
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(cover * 0.055)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.black.opacity(0.53), .clear],
                                                   startPoint: .top, endPoint: .bottom))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.25), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.56), radius: 5, y: 3)
                .frame(width: side, alignment: .leading)
        }
    }

    private func vinylRow(_ title: String, albums: [Album], section: GallerySection,
                          width: CGFloat, columns: Int) -> some View {
        let count = textSize.isAccessibilitySize ? 2 : columns
        let side = (width - CGFloat(count - 1) * 12) / CGFloat(count)
        return VStack(spacing: 0) {
            Divider().overlay(LibraryPalette.line)
            Button { browse(section) } label: {
                HStack {
                    shelfHeading(title)
                    if albums.count > count {
                        Label("More", systemImage: "chevron.right").font(.footnote)
                    }
                }.frame(minHeight: 48)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(albums) { album in
                        sleeve(album, side: side, section: section, record: false, caption: true)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
            .overlay(alignment: .top) {
                shelfEdge.offset(y: side).allowsHitTesting(false)
            }
        }
    }

    private func resumeShelf(_ album: Album, width: CGFloat) -> some View {
        let state = controller.playback
        return VStack(spacing: 0) {
            shelfHeading("Continue listening").frame(minHeight: 48)
            HStack(spacing: 12) {
                sleeve(album, side: width * 0.49, section: .played, record: true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(album.tracks.first { $0.id == state.trackID }?.title ?? album.title)
                        .font(.system(.title3, design: .serif))
                    Text(album.artist).font(.subheadline).foregroundColor(LibraryPalette.secondary)
                    HStack(spacing: 10) {
                        Button { controller.command(.play) } label: {
                            Image(systemName: "play.fill").foregroundColor(.black)
                                .frame(width: 44, height: 44).background(LibraryPalette.ink, in: Circle())
                        }.accessibilityLabel("Continue listening")
                        VStack(alignment: .leading, spacing: 6) {
                            Text(timeLabel(state.elapsed) + " / " + timeLabel(state.duration))
                                .font(.caption.monospacedDigit())
                            ProgressView(value: min(1, state.elapsed / max(1, state.duration)))
                                .tint(LibraryPalette.ink)
                        }
                    }.padding(.top, 8)
                }.lineLimit(1).minimumScaleFactor(0.75)
            }
            shelfEdge
        }
    }

    private func formatCollection(width: CGFloat) -> some View {
        let columns = textSize.isAccessibilitySize ? 2 : 3
        let items = shelf.albums
        let side = max(70, (width - 40 - 20) / CGFloat(columns))
        return VStack(alignment: .leading, spacing: 10) {
            Button { browse(.all) } label: {
                HStack {
                    Text(formats.active == .cassette ? "Your tapes" : "Your CDs").font(.body.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote)
                }.frame(minHeight: 44)
            }
            if items.isEmpty {
                Text("No albums in your library").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(items[start..<min(start + columns, items.count)])) { album in
                            Button { open(album, key: "format-" + album.id) } label: {
                                MediaAlbumTile(album: album, catalog: catalog, format: formats.active, showShelf: true)
                            }
                            .frame(width: side)
                            .accessibilityLabel(album.title + ", " + album.artist)
                            .contextMenu { pinButton(album, shelf: shelf) }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }.padding(.horizontal, 20)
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

private struct AlbumPlayButton: View {
    let album: Album
    @ObservedObject var controller: LibraryController
    let compact: Bool
    @EnvironmentObject private var formats: FormatSelectionStore

    var body: some View {
        let state = controller.playback
        let current = controller.canControlPlayback && state.albumID == album.id
        let pause = current && (state.phase == .playing || state.phase == .loading)
        let resume = current && state.phase == .paused
        let start = controller.isLocal ? "Play" : (formats.active == .vinyl ? "Play on Turntable" : "Play on iPad")
        let title = pause ? "Pause" : resume ? "Resume" : start
        return Button {
            if pause || resume { controller.command(pause ? .pause : .play) }
            else { controller.playAlbum(album.id) }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: pause ? "pause.fill" : "play.fill")
                if !compact { Text(title) }
            }
            .font(.body.weight(.semibold)).foregroundColor(.black)
            .frame(minWidth: 44, maxWidth: compact ? 44 : .infinity, minHeight: compact ? 44 : 50)
            .background(Color(red: 0.99, green: 0.92, blue: 0.82), in: Capsule())
            .shadow(color: .black.opacity(0.28), radius: 5, y: 3)
        }.accessibilityLabel(compact ? title + " " + album.title : title)
    }
}

private struct AlbumDetailView: View {
    let album: Album
    let catalog: AlbumCatalog
    @ObservedObject var controller: LibraryController
    @ObservedObject var shelf: ShelfStore
    let chooseDevice: () -> Void
    let namespace: Namespace.ID
    let sourceKey: String
    let availableWidth: CGFloat
    let play: (String) -> Void
    let back: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var extracted = false
    @EnvironmentObject private var formats: FormatSelectionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                iconButton("chevron.left", "Back", back)
                Spacer()
                let pinned = !shelf.hidden.contains(album.id)
                iconButton(pinned ? "pin.fill" : "pin", pinned ? "Remove from On Display" : "Pin to On Display") {
                    shelf.togglePin(album.id)
                }.foregroundColor(pinned ? LibraryPalette.accent : LibraryPalette.ink)
                iconButton(controller.isLocal ? "iphone" : "ipad", "Playback destination", chooseDevice)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    if formats.active == .vinyl {
                        SleeveAndRecord(album: album, catalog: catalog, namespace: namespace, sourceKey: sourceKey, extracted: extracted && !reduceMotion,
                                        width: min(availableWidth - 40, 460))
                            .padding(.vertical, 16)
                    } else {
                        MediaDetailPreview(album: album, catalog: catalog, format: formats.active,
                                           extracted: extracted && !reduceMotion)
                            .frame(maxWidth: min(availableWidth - 48, 355))
                            .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
                            .padding(.vertical, 18)
                    }
                    Text(album.title).font(.system(.largeTitle, design: .serif)).accessibilityAddTraits(.isHeader)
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
            AlbumPlayButton(album: album, controller: controller, compact: false)
                .padding(.vertical, 10)
        }
        .padding(.horizontal, 20).background { GalleryAtmosphere(albums: [album], catalog: catalog) }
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
    @EnvironmentObject private var formats: FormatSelectionStore
    let catalog: AlbumCatalog
    @ObservedObject var controller: LibraryController
    let showPlayer: () -> Void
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
                        Text(connected ? "\(formats.active.playerTitle) ready" : connectionLabel)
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
            shape.fill(formats.active == .vinyl ? Color(white: 0.10) : Color.clear)
            if formats.active != .vinyl { shape.fill(.ultraThinMaterial) }
            if let album = album, formats.active != .vinyl {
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
                .frame(height: 2)
                .padding(.leading, formats.active == .vinyl ? 65 : 20)
                .padding(.trailing, formats.active == .vinyl && textSize < .xxLarge ? 104 : 20)
                .padding(.bottom, 5)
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
        return Button(action: connected ? showPlayer : chooseDevice) {
            HStack(spacing: 11) {
                MediaObject(album: album, catalog: catalog, format: formats.active)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.medium))
                    Text(subtitle(album)).font(.caption).foregroundColor(.white.opacity(0.72))
                }
                .multilineTextAlignment(.leading)
                .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .contentShape(Rectangle())
        }
        .accessibilityHint(connected ? "Open player" : "Select turntable")
        .accessibilityIdentifier(connected ? "Open player" : "Playback destination")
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
            if formats.active != .vinyl {
                iconButton("backward.end.fill", "Previous track") { controller.command(.previous) }
            }
            iconButton(active ? "pause.fill" : "play.fill", active ? "Pause" : "Resume") {
                controller.command(active ? .pause : .play)
            }.font(.system(size: 22, weight: .medium))
            iconButton(formats.active == .vinyl ? "forward.fill" : "forward.end.fill", "Next track") { controller.command(.next) }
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
    @EnvironmentObject private var formats: FormatSelectionStore
    let album: Album
    let catalog: AlbumCatalog

    var body: some View {
        HStack(spacing: 13) {
            MediaObject(album: album, catalog: catalog, format: formats.active)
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

struct ReorderRecords: View {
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

private struct PhonePlayerView: View {
    @State private var showsMechanism = true
    let catalog: AlbumCatalog
    @ObservedObject var controller: LibraryController
    @EnvironmentObject private var formats: FormatSelectionStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ImmersivePlayer(catalog: catalog, format: formats.active, state: controller.playback,
                        enabled: controller.canControlPlayback,
                        canEject: controller.isLocal || controller.confirmedFormat != nil,
                        send: controller.command, back: { dismiss() },
                        backAccessibilityLabel: "Close player", showsMechanism: showsMechanism) {
            HStack(spacing: 6) {
                Button { showsMechanism.toggle() } label: {
                    Image(systemName: showsMechanism ? "music.note" : "opticaldisc")
                        .frame(width: 44, height: 44)
                }.buttonStyle(.plain)
                    .accessibilityLabel(showsMechanism ? "Standard player" : "Show equipment")
                VStack(alignment: .trailing, spacing: 4) {
                    Label(controller.isLocal ? "This iPhone" : "iPad Remote", systemImage: controller.isLocal ? "iphone" : "ipad")
                        .font(.caption.weight(.medium))
                    if !controller.isLocal {
                        Text(controller.phase == .connected ? (controller.confirmedFormat?.title ?? "Format unavailable") : "Disconnected")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
private struct LibrarySearch: View {
    let catalog: AlbumCatalog
    @ObservedObject var shelf: ShelfStore
    @Binding var query: String
    let open: (Album, String) -> Void
    let play: (Album, String?) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let suggestions = shelf.recent.isEmpty ? shelf.display : shelf.recent
        let albums = term.isEmpty ? (suggestions.isEmpty ? shelf.albums : suggestions) :
            shelf.albums.filter { $0.title.localizedStandardContains(term) || $0.artist.localizedStandardContains(term) }
        let songs: [(Album, Track)] = term.isEmpty ? [] : shelf.albums.flatMap { album in
            album.tracks.filter { $0.title.localizedStandardContains(term) }.map { (album, $0) }
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Search").font(.system(.title, design: .serif)).accessibilityAddTraits(.isHeader)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query, prompt: Text("Albums, artists or songs"))
                    .focused($focused).autocorrectionDisabled().submitLabel(.search)
                    .accessibilityLabel("Search")
                if !query.isEmpty {
                    iconButton("xmark.circle.fill", "Clear search") { query = ""; focused = true }
                }
            }
            .padding(.horizontal, 12).frame(minHeight: 48)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if albums.isEmpty && songs.isEmpty {
                        Text("No matches").foregroundStyle(.secondary).padding(.vertical)
                    }
                    if !songs.isEmpty {
                        heading("Songs")
                        ForEach(songs, id: \.1.id) { album, track in
                            Button {
                                focused = false
                                play(album, track.id)
                            } label: {
                                HStack(spacing: 12) {
                                    GalleryCover(album: album, catalog: catalog).frame(width: 48, height: 48)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(track.title).font(.subheadline.weight(.medium))
                                        Text(album.artist).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.fill").foregroundColor(LibraryPalette.accent)
                                }.contentShape(Rectangle())
                            }.accessibilityLabel("Play " + track.title + ", " + album.artist)
                        }
                    }
                    if !albums.isEmpty {
                        heading(term.isEmpty && !suggestions.isEmpty ? (shelf.recent.isEmpty ? "On display" : "Recently played") : "Albums")
                        ForEach(albums) { album in
                            Button {
                                focused = false
                                open(album, "search-" + album.id)
                            } label: {
                                HStack {
                                    ShelfRecordRow(album: album, catalog: catalog)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }.contentShape(Rectangle())
                            }.contextMenu { pinButton(album, shelf: shelf) }
                        }
                    }
                }
            }.scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, 20).padding(.top, 10)
        .onAppear { focused = true }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(.title2, design: .serif)).padding(.vertical, 6).accessibilityAddTraits(.isHeader)
    }
}
