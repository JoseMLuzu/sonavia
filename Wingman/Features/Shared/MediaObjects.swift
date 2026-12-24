import SwiftUI

/// Shared cover art, shaped into the currently selected physical medium.
struct MediaObject: View {
    let album: Album?
    let catalog: AlbumCatalog
    let format: MediaFormat
    var showsCassetteLabel = true

    var body: some View {
        Group {
            switch format {
            case .vinyl:
                if let album = album { GalleryCover(album: album, catalog: catalog) }
                else { MediaArtwork(album: nil, catalog: catalog).aspectRatio(1, contentMode: .fit) }
            case .cassette:
                CassetteShell(album: album, catalog: catalog, progress: 0, playing: false,
                              showsLabel: showsCassetteLabel)
                    .aspectRatio(format.objectRatio, contentMode: .fit)
            case .cd:
                JewelCase(album: album, catalog: catalog)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(album.map { "\($0.title), \(format.title)" } ?? format.title)
    }
}

struct MediaArtwork: View {
    let album: Album?
    let catalog: AlbumCatalog
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            if let album = album, let url = catalog.resource(named: album.artwork),
               let image = ArtCache.thumbnail(url, pixels: Int(max(geo.size.width, geo.size.height) * scale)) {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            } else {
                LinearGradient(colors: [Color(white: 0.30), Color(white: 0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

struct JewelCase: View {
    let album: Album?
    let catalog: AlbumCatalog

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.012)
                    .fill(LinearGradient(colors: [Color(white: 0.37), .black, Color(white: 0.29)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                MediaArtwork(album: album, catalog: catalog)
                    .frame(width: w * 0.90, height: h * 0.94)
                    .offset(x: w * 0.035)
                    .overlay {
                        Rectangle().strokeBorder(.white.opacity(0.25), lineWidth: 0.6)
                    }
                HStack(spacing: w * 0.015) {
                    ForEach(0..<3) { i in
                        Rectangle().fill(i == 1 ? .black.opacity(0.55) : .white.opacity(0.26))
                            .frame(width: max(0.7, w * 0.007))
                    }
                }
                .frame(width: w * 0.075, height: h * 0.90)
                .background(.black.opacity(0.38))
                .position(x: w * 0.038, y: h / 2)

                Rectangle()
                    .fill(LinearGradient(colors: [.white.opacity(0.16), .clear, .clear, .white.opacity(0.10)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.70), .white.opacity(0.14), .white.opacity(0.42)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: max(1, w * 0.012))
                ForEach([0.15, 0.85], id: \.self) { y in
                    RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.46))
                        .frame(width: w * 0.033, height: h * 0.06)
                        .position(x: w * 0.977, y: h * y)
                }
            }
        }
    }
}

struct CassetteShell: View {
    let album: Album?
    let catalog: AlbumCatalog
    let progress: Double
    let playing: Bool
    var showsLabel = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let hubSize = w * 0.214
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.032)
                    .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.11), Color(white: 0.23)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: w * 0.029)
                    .strokeBorder(.white.opacity(0.32), lineWidth: max(1, w * 0.009))
                RoundedRectangle(cornerRadius: w * 0.015)
                    .fill(.black.opacity(0.5))
                    .padding(w * 0.029)
                ZStack(alignment: .topLeading) {
                    MediaArtwork(album: album, catalog: catalog)
                    if showsLabel && w >= 104 {
                        LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .top, endPoint: .center)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(album?.title ?? "Cassette").font(.system(size: min(20, w * 0.068), weight: .semibold))
                            if w > 200 {
                                Text(album?.artist ?? "").font(.system(size: min(13, w * 0.038)))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                        .lineLimit(1)
                        .foregroundColor(.white)
                        .padding(w * 0.036)
                    }
                }
                .frame(width: w * 0.90, height: h * 0.54)
                .clipShape(RoundedRectangle(cornerRadius: w * 0.018))
                .position(x: w * 0.5, y: h * 0.33)

                RoundedRectangle(cornerRadius: h * 0.115)
                    .fill(.black.opacity(0.88))
                    .overlay(RoundedRectangle(cornerRadius: h * 0.115).strokeBorder(.white.opacity(0.27), lineWidth: 0.8))
                    .frame(width: w * 0.72, height: h * 0.32)
                    .position(x: w * 0.5, y: h * 0.54)

                Rectangle().fill(Color(red: 0.31, green: 0.23, blue: 0.15))
                    .frame(width: w * 0.36, height: h * 0.016)
                    .position(x: w * 0.50, y: h * 0.58)

                TapeHub(fill: 1 - progress, playing: playing, period: 2.4)
                    .frame(width: hubSize, height: hubSize)
                    .position(x: w * 0.275, y: h * 0.54)
                TapeHub(fill: progress, playing: playing, period: 1.75)
                    .frame(width: hubSize, height: hubSize)
                    .position(x: w * 0.725, y: h * 0.54)

                Path { path in
                    path.move(to: CGPoint(x: w * 0.20, y: h * 0.76))
                    path.addLine(to: CGPoint(x: w * 0.80, y: h * 0.76))
                    path.addLine(to: CGPoint(x: w * 0.865, y: h * 0.96))
                    path.addLine(to: CGPoint(x: w * 0.135, y: h * 0.96))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.09)], startPoint: .top, endPoint: .bottom))

                ForEach([0.27, 0.43, 0.57, 0.73], id: \.self) { x in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(.black.opacity(0.85))
                        .overlay(RoundedRectangle(cornerRadius: 1.5).strokeBorder(.white.opacity(0.22)))
                        .frame(width: w * 0.048, height: h * 0.074)
                        .position(x: w * x, y: h * 0.88)
                }
                ForEach([0.055, 0.945], id: \.self) { x in
                    ForEach([0.085, 0.915], id: \.self) { y in
                        ScrewHead().frame(width: w * 0.032, height: w * 0.032)
                            .position(x: w * x, y: h * y)
                    }
                }
                RoundedRectangle(cornerRadius: w * 0.03)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .clear, .white.opacity(0.13)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: max(1, w * 0.005))
            }
        }
        .accessibilityHidden(true)
    }
}

struct ScrewHead: View {
    var body: some View {
        Circle().fill(AngularGradient(colors: [.gray, .black, .white, .gray], center: .center))
            .overlay {
                Rectangle().fill(.black.opacity(0.65)).frame(width: 1, height: 5).rotationEffect(.degrees(35))
            }
    }
}

private struct TapeHub: View {
    let fill: Double
    let playing: Bool
    let period: Double

    var body: some View {
        GeometryReader { geo in
            let size = geo.size.width
            ZStack {
                Circle().fill(Color(white: 0.09))
                Circle().strokeBorder(.white.opacity(0.34), lineWidth: max(1, size * 0.035))
                Circle().fill(Color(red: 0.19, green: 0.14, blue: 0.10))
                    .frame(width: size * (0.58 + 0.31 * min(1, max(0, fill))))
                MediaRotor(playing: playing, period: period) {
                    ZStack {
                        Circle().fill(AngularGradient(colors: [.gray, .white, .gray, Color(white: 0.28), .white, .gray], center: .center))
                            .frame(width: size * 0.50)
                        Circle().fill(Color(white: 0.045)).frame(width: size * 0.34)
                        ForEach(0..<6) { index in
                            Rectangle().fill(Color(white: 0.77))
                                .frame(width: size * 0.06, height: size * 0.095)
                                .offset(y: -size * 0.16)
                                .rotationEffect(.degrees(Double(index) * 60))
                        }
                    }.frame(width: size, height: size)
                }
            }
        }
    }
}

/// Runs only while the object is visible and playback is active.
struct MediaRotor<Content: View>: View {
    let playing: Bool
    let period: Double
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var angle = 0.0
    @State private var started: TimeInterval?

    private var currentAngle: Double {
        guard let started = started else { return angle }
        return angle + (ProcessInfo.processInfo.systemUptime - started) * 360 / period
    }

    var body: some View {
        TimelineView(.animation(paused: !playing || started == nil || reduced || scene != .active)) { _ in
            content().rotationEffect(.degrees(reduced ? 0 : currentAngle))
        }
        .onAppear { started = playing ? ProcessInfo.processInfo.systemUptime : nil }
        .onChange(of: playing) { active in
            angle = currentAngle.truncatingRemainder(dividingBy: 360)
            started = active ? ProcessInfo.processInfo.systemUptime : nil
        }
    }
}

struct CompactDisc: View {
    let album: Album?
    let catalog: AlbumCatalog
    let playing: Bool

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(AngularGradient(colors: [
                    Color(white: 0.70), Color(red: 0.75, green: 0.76, blue: 0.85),
                    Color(red: 0.87, green: 0.69, blue: 0.60), Color(red: 0.65, green: 0.82, blue: 0.78),
                    Color(white: 0.46), Color(red: 0.79, green: 0.72, blue: 0.87), Color(white: 0.70)
                ], center: .center))
                MediaRotor(playing: playing, period: 2.2) {
                    MediaArtwork(album: album, catalog: catalog)
                        .frame(width: size * 0.90, height: size * 0.90)
                        .clipShape(Circle())
                        .opacity(0.87)
                }
                Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.28), .clear, .clear,
                                                        Color.cyan.opacity(0.22), .white.opacity(0.28), .clear], center: .center))
                Circle().strokeBorder(.white.opacity(0.50), lineWidth: max(1, size * 0.008))
                Circle().fill(.black.opacity(0.22)).frame(width: size * 0.19)
                Circle().strokeBorder(.white.opacity(0.52), lineWidth: size * 0.006)
                    .frame(width: size * 0.15)
                Circle().fill(Color(white: 0.09)).frame(width: size * 0.085)
            }
            .frame(width: size, height: size)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct MediaAlbumTile: View {
    let album: Album
    let catalog: AlbumCatalog
    let format: MediaFormat
    var showShelf = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            MediaObject(album: album, catalog: catalog, format: format, showsCassetteLabel: false)
            if showShelf {
                LinearGradient(colors: [Color(white: 0.42), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 3)
                    .shadow(color: .black, radius: 3, y: 3)
                    .padding(.horizontal, -3)
            }
            if format != .cassette {
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title).font(.caption.weight(.medium)).lineLimit(1)
                    Text(album.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(album.title + ", " + album.artist)
    }
}

/// A case and its medium remain distinct layers so the play cue never controls audio timing.
struct MediaDetailPreview: View {
    let album: Album
    let catalog: AlbumCatalog
    let format: MediaFormat
    let extracted: Bool

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            if format == .cassette {
                let caseWidth = width * 0.88
                let caseHeight = caseWidth / 1.48
                ZStack(alignment: .leading) {
                    MediaArtwork(album: album, catalog: catalog)
                        .frame(width: caseWidth * 0.97, height: caseHeight * 0.94)
                        .overlay {
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(.white.opacity(0.45), lineWidth: 2)
                        }
                        .opacity(0.65)
                    CassetteShell(album: album, catalog: catalog, progress: 0, playing: false)
                        .frame(width: width * 0.82, height: width * 0.82 / 1.56)
                        .offset(x: width * (extracted ? 0.18 : 0.10))
                        .shadow(color: .black.opacity(0.7), radius: 9, y: 5)
                }
                .frame(width: width, height: geo.size.height, alignment: .leading)
            } else {
                let side = width * 0.80
                ZStack(alignment: .leading) {
                    CompactDisc(album: album, catalog: catalog, playing: false)
                        .frame(width: side, height: side)
                        .offset(x: width * (extracted ? 0.20 : 0.13))
                    JewelCase(album: album, catalog: catalog)
                        .frame(width: side, height: side)
                        .shadow(color: .black.opacity(0.6), radius: 8, y: 4)
                }
                .frame(width: width, height: geo.size.height, alignment: .leading)
            }
        }
        .aspectRatio(format == .cassette ? 1.66 : 1.20, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(album.title + ", " + format.title)
    }
}
