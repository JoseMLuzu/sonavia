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
    @State private var pending: (album: String, track: String?)?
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
                if let code = controller.pairingCode { pairingBanner(code: code) }
                if controller.selectedID != nil {
                    MiniPlayer(catalog: catalog, controller: controller) { presentedSheet = .turntables }
                        .padding(.horizontal, 12)
                }
            }
        }
        .onChange(of: controller.playback) { state in
            if controller.phase == .connected, state.phase == .playing, let id = state.albumID { shelf.recordPlayback(id) }
        }
        .onChange(of: controller.phase) { phase in
            if phase == .connected, controller.playback.phase == .playing, let id = controller.playback.albumID { shelf.recordPlayback(id) }
        }
        .sheet(item: $presentedSheet, onDismiss: { pending = nil }) { sheet in
            switch sheet {
            case .turntables:
                DevicePicker(controller: controller) { device in
                    controller.select(device)
                    if let request = pending { controller.playAlbum(request.album, track: request.track) }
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
                if controller.issue != nil && controller.selectedID == nil {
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
        if controller.phase == .connected { controller.playAlbum(album.id, track: track) }
        else { pending = (album.id, track); presentedSheet = .turntables }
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
                        if controller.phase == .connected && controller.playback.albumID == album.id {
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
                                    if controller.phase == .connected && controller.playback.trackID == track.id {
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
                Label("Play on Turntable", systemImage: "play").frame(minHeight: 50)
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
    let chooseDevice: () -> Void

    private var album: Album? {
        controller.playback.albumID.flatMap { catalog.album(id: $0) }
    }

    private var connected: Bool { controller.phase == .connected }

    var body: some View {
        VStack(spacing: 0) {
            if let album = album {
                if connected {
                    ProgressView(value: min(max(controller.playback.elapsed, 0), max(controller.playback.duration, 0.1)),
                                 total: max(controller.playback.duration, 0.1))
                        .tint(WingmanColor.amber)
                        .accessibilityLabel("Track progress")
                        .accessibilityValue("\(timeLabel(controller.playback.elapsed)) of \(timeLabel(controller.playback.duration))")
                }

                HStack(spacing: 12) {
                    Button(action: chooseDevice) { GalleryCover(album: album, catalog: catalog).frame(width: 44, height: 44) }
                        .accessibilityLabel("Select turntable")
                        .clipShape(RoundedRectangle(cornerRadius: 2))

                    VStack(alignment: .leading, spacing: 4) {
                        let track = album.tracks.first { $0.id == controller.playback.trackID }
                        Text(track?.title ?? album.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(WingmanColor.paper)
                            .lineLimit(1)
                        Text(connected ? "\(album.artist) · \(controller.playback.phase.label)" : connectionLabel)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(WingmanColor.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 1)

                    let playing = controller.playback.phase == .playing || controller.playback.phase == .loading
                    iconButton(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Resume") {
                        controller.command(playing ? .pause : .play)
                    }.disabled(!connected)
                    iconButton("forward.end.fill", "Next track") { controller.command(.next) }.disabled(!connected)
                }
                .padding(14)
            } else {
                Button(action: chooseDevice) {
                    HStack(spacing: 10) {
                        StatusLight(active: connected)
                        Text(connected ? "Turntable ready" : connectionLabel)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(WingmanColor.paper)
                        Spacer()
                        Image(systemName: "airplayaudio")
                            .foregroundColor(WingmanColor.amber)
                            .font(.system(size: 16))
                    }
                    .frame(minHeight: 46)
                    .padding(.horizontal, 20)
                }
                .buttonStyle(.plain)
            }

            if let issue = controller.issue ?? (connected ? controller.playback.error : nil) {
                Button(action: chooseDevice) {
                    Text(issue)
                        .font(.caption)
                        .foregroundColor(WingmanColor.amber)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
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
    let select: (DiscoveredTurntable) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    Text("Turntables")
                        .font(.system(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }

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
                    Button("Disconnect iPhone") { controller.disconnect(); dismiss() }
                        .frame(minHeight: 44)
                    Button("Forget pairing", role: .destructive) {
                        controller.forgetSelectedPairing()
                        dismiss()
                    }
                    .frame(minHeight: 44)
                }
            }
            .padding(24)
        }
        .background { LibraryPaper() }
        .foregroundColor(LibraryPalette.ink)
        .tint(LibraryPalette.accent)
        .preferredColorScheme(.dark)
    }
}
