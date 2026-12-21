import SwiftUI
import ImageIO
import UIKit

enum GallerySection: String, Identifiable {
    case all = "All Albums", display = "On Display", played = "Recently Played", added = "Recently Added"
    var id: Self { self }
}

private enum ArtCache {
    static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    static let colors = NSCache<NSURL, UIColor>()

    static func thumbnail(_ url: URL, pixels: Int) -> UIImage? {
        let bucket = max(64, ((pixels + 31) / 32) * 32)
        let key = "\(url.path)#\(bucket)" as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: bucket,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cg)
        images.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image
    }

    static func tint(_ url: URL?) -> Color {
        guard let url = url else { return Color(white: 0.25) }
        if let c = colors.object(forKey: url as NSURL) { return Color(c) }
        guard let image = thumbnail(url, pixels: 64)?.cgImage else { return .gray }
        var bytes = [UInt8](repeating: 0, count: 4)
        let color: UIColor = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1,
                      bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return .darkGray }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return UIColor(red: CGFloat(buffer[0])/255, green: CGFloat(buffer[1])/255,
                           blue: CGFloat(buffer[2])/255, alpha: 1)
        }
        colors.setObject(color, forKey: url as NSURL)
        return Color(color)
    }
}

struct GalleryCover: View {
    let album: Album
    let catalog: AlbumCatalog
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle().fill(Color(white: 0.15)).aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    if let url = catalog.resource(named: album.artwork),
                       let image = ArtCache.thumbnail(url, pixels: Int(geometry.size.width * scale)) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: "opticaldisc").frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .clipped()
            .overlay(Rectangle().strokeBorder(.white.opacity(0.10), lineWidth: 0.5))
    }
}

struct GalleryAtmosphere: View {
    let albums: [Album]
    let catalog: AlbumCatalog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Color(white: 0.036)
            ForEach(Array(albums.prefix(2).enumerated()), id: \.offset) { i, album in
                GeometryReader { geometry in
                    RadialGradient(colors: [ArtCache.tint(catalog.resource(named: album.artwork)).opacity(0.36), .clear],
                                   center: UnitPoint(x: i == 0 ? 0.12 : 0.92, y: i == 0 ? 0.23 : 0.58),
                                   startRadius: 0, endRadius: geometry.size.width * 0.84)
                }
                .id(album.id + String(i)).transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: albums.map(\.id))
        .ignoresSafeArea()
    }
}

private struct AlbumPositions: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct GalleryRow: View {
    let section: GallerySection
    let albums: [Album]
    let catalog: AlbumCatalog
    let width: CGFloat
    @ObservedObject var shelf: ShelfStore
    let namespace: Namespace.ID
    let liftedKey: String?
    let open: (Album, String) -> Void
    let expand: () -> Void
    let visible: (Album) -> Void
    @State private var leadingID: String?

    var body: some View {
        let side = max(44, floor((width - 62) / 3))
        VStack(spacing: 4) {
            Button(action: expand) {
                HStack {
                    Text(section.rawValue).font(.body.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            if albums.isEmpty {
                Text(section == .played ? "Records you play on the turntable appear here." : "Pin albums to display them here.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: side, alignment: .leading)
            } else {
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 11) {
                            ForEach(albums) { album in
                                let key = "home-" + section.rawValue + album.id
                                Button { open(album, key) } label: {
                                    GalleryCover(album: album, catalog: catalog).frame(width: side, height: side)
                                        .matchedGeometryEffect(id: liftedKey == key ? key + "-hidden" : key, in: namespace)
                                }
                                .accessibilityLabel(album.title + ", " + album.artist)
                                .contextMenu { pinButton(album, shelf: shelf) }
                                .id(album.id)
                                .background(GeometryReader { geo in
                                    Color.clear.preference(key: AlbumPositions.self, value:
                                        [album.id: geo.frame(in: .named(section.rawValue)).minX])
                                })
                            }
                        }
                    }
                    .coordinateSpace(name: section.rawValue)
                    .onPreferenceChange(AlbumPositions.self) { positions in
                        leadingID = positions.min { abs($0.value) < abs($1.value) }?.key
                    }
                    .task(id: leadingID) {
                        try? await Task.sleep(nanoseconds: 220_000_000)
                        if !Task.isCancelled, let album = albums.first(where: { $0.id == leadingID }) { visible(album) }
                    }
                    .onAppear {
                        if section == .display, let id = shelf.focusedID { reader.scrollTo(id, anchor: .leading) }
                    }
                }
            }
            LinearGradient(colors: [Color(white: 0.36), Color(white: 0.12), .black], startPoint: .top, endPoint: .bottom)
                .frame(height: 3).padding(.horizontal, -5).shadow(color: .black, radius: 3, y: 3)
        }
        .padding(.horizontal, 20)
    }
}

func pinButton(_ album: Album, shelf: ShelfStore) -> some View {
    let pinned = !shelf.hidden.contains(album.id)
    return Button { shelf.togglePin(album.id) } label: {
        Label(pinned ? "Remove from On Display" : "Pin to On Display", systemImage: pinned ? "pin.slash" : "pin")
    }
}

struct AlbumBrowser: View {
    let section: GallerySection
    let catalog: AlbumCatalog
    @ObservedObject var shelf: ShelfStore
    let namespace: Namespace.ID
    let liftedKey: String?
    let open: (Album, String) -> Void
    let back: () -> Void
    let edit: () -> Void
    let startSearch: Bool

    @AppStorage("gallery.columns") private var columns = 3
    @AppStorage("gallery.list") private var list = false
    @AppStorage("gallery.sortArtist") private var artistSort = false
    @State private var query = ""
    @State private var topID: String?
    @State private var allowTapAfter = Date.distantPast
    @FocusState private var searchFocused: Bool

    private var records: [Album] {
        let source: [Album]
        switch section {
        case .display: source = shelf.display
        case .played: source = shelf.recent
        case .added: source = shelf.albums.sorted { ($0.addedOn ?? "") > ($1.addedOn ?? "") }
        case .all:
            source = shelf.albums.sorted { sortName($0).localizedStandardCompare(sortName($1)) == .orderedAscending }
        }
        return source.filter { album in
            query.isEmpty || ([album.title, album.artist] + album.tracks.map(\.title)).contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    private func sortName(_ album: Album) -> String { artistSort ? album.artist : album.title }

    var body: some View {
        ScrollViewReader { reader in
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    iconButton("chevron.left", "Back to Library", back)
                    Text(section.rawValue).font(.title3).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if section == .display { iconButton("slider.horizontal.3", "Arrange On Display", edit) }
                    if section == .all {
                        Menu {
                            Picker("Sort by", selection: $artistSort) {
                                Text("Title").tag(false)
                                Text("Artist").tag(true)
                            }
                        } label: { Image(systemName: "line.3.horizontal.decrease").frame(width: 44, height: 44) }
                        .accessibilityLabel("Sort albums")
                    }
                    Menu {
                        ForEach([2,3,5], id: \.self) { n in
                            Button("\(n) columns") { changeLayout(n, reader: reader) }
                        }
                        Button("List") { changeLayout(nil, reader: reader) }
                    } label: { Image(systemName: "square.grid.2x2").frame(width: 44, height: 44) }
                    .accessibilityLabel("Album layout")
                }
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $query).focused($searchFocused).autocorrectionDisabled()
                    if !query.isEmpty { iconButton("xmark.circle.fill", "Clear search") { query = "" } }
                }
                .padding(.horizontal, 10).frame(minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.16)))
                HStack(alignment: .top, spacing: 4) {
                    ScrollView {
                        if records.isEmpty { Text("No records").foregroundStyle(.secondary).padding() }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: list ? 1 : columns), spacing: list ? 8 : 5) {
                            ForEach(records) { album in
                                let key = "browser-" + album.id
                                Button {
                                    guard Date() > allowTapAfter else { return }
                                    searchFocused = false
                                    open(album, key)
                                } label: {
                                    if list {
                                        HStack {
                                            GalleryCover(album: album, catalog: catalog).frame(width: 52).matchedGeometryEffect(id: liftedKey == key ? key + "-hidden" : key, in: namespace)
                                            VStack(alignment: .leading) { Text(album.title); Text(album.artist).font(.caption).foregroundStyle(.secondary) }
                                            Spacer()
                                        }
                                    } else { GalleryCover(album: album, catalog: catalog).matchedGeometryEffect(id: liftedKey == key ? key + "-hidden" : key, in: namespace) }
                                }
                                .accessibilityLabel(album.title + ", " + album.artist)
                                .contextMenu { pinButton(album, shelf: shelf) }
                                .id(album.id)
                                .background(GeometryReader { geo in
                                    Color.clear.preference(key: AlbumPositions.self, value: [album.id: geo.frame(in: .named("grid")).minY])
                                })
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("albumGrid")
                    .coordinateSpace(name: "grid")
                    .onPreferenceChange(AlbumPositions.self) { positions in
                        topID = records.filter { positions[$0.id] != nil }.min {
                            abs(positions[$0.id]!) < abs(positions[$1.id]!)
                        }?.id
                    }
                    .background(GridPinch { phase, scale in
                        switch phase {
                        case .began:
                            allowTapAfter = .distantFuture
                        case .ended, .cancelled, .failed:
                            allowTapAfter = Date().addingTimeInterval(0.18)
                            if phase == .ended {
                                if scale > 1.12 { changeLayout(columns == 5 ? 3 : 2, reader: reader) }
                                if scale < 0.88 { changeLayout(columns == 2 ? 3 : 5, reader: reader) }
                            }
                        default: break
                        }
                    })
                    if section == .all && !records.isEmpty {
                        let letters = Array(Set(records.map { String(sortName($0).prefix(1)).uppercased() })).sorted()
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                ForEach(letters, id: \.self) { letter in
                                    Button(letter) {
                                        if let album = records.first(where: { sortName($0).uppercased().hasPrefix(letter) }) {
                                            reader.scrollTo(album.id, anchor: .top)
                                        }
                                    }.font(.caption2).frame(minWidth: 25, minHeight: 28)
                                    .accessibilityLabel("Jump to " + letter)
                                }
                            }
                        }.frame(width: 26)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).background(Color(white: 0.035))
            .onAppear { if startSearch { searchFocused = true } }
        }
    }

    private func changeLayout(_ count: Int?, reader: ScrollViewProxy) {
        let id = topID
        if let count = count { columns = count }
        list = count == nil
        if let id = id { DispatchQueue.main.async { reader.scrollTo(id, anchor: .top) } }
    }
}

func iconButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) { Image(systemName: symbol).frame(minWidth: 44, minHeight: 44) }
        .accessibilityLabel(label)
}

/// Observe both fingers inside the grid without placing a touch-blocking view over the covers.
private struct GridPinch: UIViewRepresentable {
    let changed: (UIGestureRecognizer.State, CGFloat) -> Void

    final class Surface: UIView, UIGestureRecognizerDelegate {
        var changed: ((UIGestureRecognizer.State, CGFloat) -> Void)?
        private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(updatePinch))

        override func willMove(toWindow newWindow: UIWindow?) {
            pinch.view?.removeGestureRecognizer(pinch)
            super.willMove(toWindow: newWindow)
            pinch.delegate = self
            newWindow?.addGestureRecognizer(pinch)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard bounds.contains(touch.location(in: self)), let window = window else { return false }
            var ancestor: UIView? = self
            while let view = ancestor {
                if view.isHidden || view.alpha < 0.01 { return false }
                ancestor = view.superview
            }
            return window.isKeyWindow
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc private func updatePinch() { changed?(pinch.state, pinch.scale) }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Surface, context: Context) { view.changed = changed }
}
