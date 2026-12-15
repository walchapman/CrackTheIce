import CrackTheIceCore
import SwiftUI

@main
struct CrackTheIceApp: App {
    @State private var router = Router()
    @State private var progress = ProgressStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(router)
                .environment(progress)
        }
        #if os(macOS)
        .defaultSize(width: 760, height: 860)
        #endif
    }
}

struct RootView: View {
    @Environment(Router.self) private var router
    private let catalog = LevelCatalog.bundled

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.path) {
            HomeView()
                .navigationDestination(for: Route.self) { route in
                    destination(for: route)
                }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 560)
        #endif
    }

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .levelSelect:
            LevelSelectView(catalog: catalog)
        case .play(let id):
            if let level = catalog.level(withID: id) {
                let world = catalog.world(containing: id)
                GameView(
                    level: level,
                    theme: Theme.named(world?.theme ?? "water"),
                    number: catalog.allLevels.firstIndex(of: level).map { $0 + 1 },
                    nextLevel: catalog.level(after: id)
                )
                .id(id)
            } else {
                Text("Level not found.")
            }
        case .builder:
            LevelBuilderView(catalog: catalog)
        case .playtest(let level):
            GameView(level: level, theme: Theme.named(LevelBuilderView.storedTheme), isPlaytest: true)
        }
    }
}
