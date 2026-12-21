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
    @Environment(\.scenePhase) private var scenePhase

    init(catalog: AlbumCatalog) {
        self.catalog = catalog
        _host = StateObject(wrappedValue: TurntableHost(player: LocalAudioPlayer(catalog: catalog)))
    }

    var body: some View {
        PadPlayerView(catalog: catalog, host: host)
            .preferredColorScheme(.dark)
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

    init(catalog: AlbumCatalog) {
        self.catalog = catalog
        _controller = StateObject(wrappedValue: LibraryController(player: LocalAudioPlayer(catalog: catalog)))
    }
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        LibraryView(catalog: catalog, controller: controller)
            .preferredColorScheme(.dark)
            .task { if !controller.isLocal { controller.start() } }
            .onChange(of: scenePhase) { phase in
                if phase == .active && !controller.isLocal { controller.start() }
            }
    }
}
