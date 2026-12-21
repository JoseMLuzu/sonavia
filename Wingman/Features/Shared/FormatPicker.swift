import SwiftUI

struct FormatGate<Content: View>: View {
    @ObservedObject var formats: FormatSelectionStore
    let catalog: AlbumCatalog
    @ViewBuilder let content: () -> Content

    var body: some View {
        Group {
            if formats.selected == nil {
                FormatPicker(catalog: catalog, initial: .vinyl, firstUse: true)
            } else {
                content()
            }
        }
        .environmentObject(formats)
        .preferredColorScheme(.dark)
    }
}

struct FormatSelector: View {
    let catalog: AlbumCatalog
    @EnvironmentObject private var formats: FormatSelectionStore
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            HStack(spacing: 5) {
                Text(formats.active.title).font(.subheadline.weight(.medium))
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .overlay(Capsule().strokeBorder(.white.opacity(0.35)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choose format")
        .accessibilityValue(formats.active.title)
        .fullScreenCover(isPresented: $showing) {
            FormatPicker(catalog: catalog, initial: formats.active, firstUse: false)
                .environmentObject(formats)
        }
    }
}

private struct FormatPicker: View {
    let catalog: AlbumCatalog
    let firstUse: Bool
    @EnvironmentObject private var formats: FormatSelectionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var choice: MediaFormat

    init(catalog: AlbumCatalog, initial: MediaFormat, firstUse: Bool) {
        self.catalog = catalog
        self.firstUse = firstUse
        _choice = State(initialValue: initial)
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 760 && geo.size.width > geo.size.height && !textSize.isAccessibilitySize
            VStack(spacing: 0) {
                HStack {
                    if !firstUse {
                        iconButton("chevron.left", "Back") { dismiss() }
                    }
                    Spacer()
                }
                .frame(minHeight: 44)
                .padding(.horizontal, 20)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Choose your format")
                            .font(.system(.largeTitle, design: .default).weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 14))
                        layout {
                            ForEach(Array(MediaFormat.allCases.enumerated()), id: \.element.id) { i, format in
                                option(format, album: catalog.albums.isEmpty ? nil : catalog.albums[i % catalog.albums.count], wide: wide)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: wide ? 1050 : 560)
                    .frame(maxWidth: .infinity)
                }
                Button {
                    formats.select(choice)
                    if !firstUse { dismiss() }
                } label: {
                    Text("Continue").font(.headline)
                        .frame(maxWidth: 520, minHeight: 52)
                        .foregroundColor(Color(white: 0.08))
                        .background(Color(red: 0.90, green: 0.87, blue: 0.82), in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(20)
            }
        }
        .background {
            LinearGradient(colors: [Color(white: 0.115), Color(white: 0.045)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
        .foregroundColor(Color(white: 0.94))
        .buttonStyle(.plain)
        .preferredColorScheme(.dark)
    }

    private func option(_ format: MediaFormat, album: Album?, wide: Bool) -> some View {
        Button { choice = format } label: {
            let layout = wide ? AnyLayout(VStackLayout(spacing: 18)) : AnyLayout(HStackLayout(spacing: 14))
            layout {
                preview(format, album: album)
                    .frame(width: wide ? 180 : 146, height: wide ? 132 : 110)
                HStack(spacing: 7) {
                    Text(format.title).font(.title2.weight(.medium))
                    Spacer(minLength: 4)
                    if choice == format {
                        Image(systemName: "checkmark.circle.fill").font(.title3)
                            .foregroundColor(Color(red: 0.88, green: 0.84, blue: 0.77))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: wide ? 200 : 135)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(choice == format ? 0.72 : 0.12), lineWidth: choice == format ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(format.title)
        .accessibilityAddTraits(choice == format ? .isSelected : [])
    }

    private func preview(_ format: MediaFormat, album: Album?) -> some View {
        GeometryReader { geo in
            let height = min(geo.size.height, geo.size.width * 0.70)
            ZStack(alignment: .leading) {
                if format == .vinyl, let album = album {
                    VinylDisc(album: album, catalog: catalog).frame(width: height, height: height)
                        .offset(x: geo.size.width - height)
                    MediaObject(album: album, catalog: catalog, format: .vinyl).frame(width: height, height: height)
                } else if format == .cd {
                    CompactDisc(album: album, catalog: catalog, playing: false).frame(width: height, height: height)
                        .offset(x: geo.size.width - height)
                    MediaObject(album: album, catalog: catalog, format: .cd).frame(width: height, height: height)
                } else {
                    MediaObject(album: album, catalog: catalog, format: format)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
        }
        .shadow(color: .black.opacity(0.6), radius: 7, y: 5)
        .accessibilityHidden(true)
    }
}
