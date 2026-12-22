import SwiftUI
import UIKit

@main
struct WingmanApp: App {
    private let catalog = DemoCatalog()

    var body: some Scene {
        WindowGroup {
            if UIDevice.current.userInterfaceIdiom == .pad {
                TurntableRoot(catalog: catalog)
            } else {
                LibraryRoot(catalog: catalog)
            }
        }
    }
}

private struct TurntableRoot: View {
    let catalog: AlbumCatalog
    @StateObject private var host: TurntableHost
    @StateObject private var formats: FormatSelectionStore
    @Environment(\.scenePhase) private var scenePhase

    init(catalog: AlbumCatalog) {
        self.catalog = catalog
        let formats = FormatSelectionStore()
        _formats = StateObject(wrappedValue: formats)
        _host = StateObject(wrappedValue: TurntableHost(player: LocalAudioPlayer(catalog: catalog), formats: formats))
    }

    var body: some View {
        FormatGate(formats: formats, catalog: catalog) { PadPlayerView(catalog: catalog, host: host) }
            .environmentObject(host.playbackCue)
            .task {
                host.start()
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onChange(of: scenePhase) { phase in
                UIApplication.shared.isIdleTimerDisabled = phase == .active
                if phase == .active { host.start() }
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

private struct LibraryRoot: View {
    let catalog: AlbumCatalog
    @StateObject private var controller: LibraryController
    @StateObject private var formats: FormatSelectionStore

    init(catalog: AlbumCatalog) {
        self.catalog = catalog
        let formats = FormatSelectionStore()
        _formats = StateObject(wrappedValue: formats)
        _controller = StateObject(wrappedValue: LibraryController(player: LocalAudioPlayer(catalog: catalog), formats: formats))
    }
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        FormatGate(formats: formats, catalog: catalog) { LibraryView(catalog: catalog, controller: controller) }
            .environmentObject(controller.playbackCue)
            .task { if !controller.isLocal { controller.start() } }
            .onChange(of: scenePhase) { phase in
                if phase == .active && !controller.isLocal { controller.start() }
            }
    }
}
