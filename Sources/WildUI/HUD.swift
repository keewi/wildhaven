import SwiftUI
import WildArt
import WildCore

/// Actions the HUD can ask the app to perform.
public struct HUDActions {
    public var save: () -> Void
    public var load: (URL) -> Void
    public var quitToMenu: () -> Void

    public init(save: @escaping () -> Void, load: @escaping (URL) -> Void, quitToMenu: @escaping () -> Void) {
        self.save = save
        self.load = load
        self.quitToMenu = quitToMenu
    }
}

/// The in-game overlay (top bar, build toolbar, info panels). Drawn on top of the map.
/// STUB: the UI team replaces the internals; keep the public API.
public struct HUDView: View {
    let engine: GameEngine
    let session: SessionState
    let commands: ZooCommandHandler
    let actions: HUDActions

    public init(engine: GameEngine, session: SessionState, commands: ZooCommandHandler, actions: HUDActions) {
        self.engine = engine
        self.session = session
        self.commands = commands
        self.actions = actions
    }

    public var body: some View {
        VStack {
            Text("Wildhaven").padding(8).background(.thinMaterial)
            Spacer()
        }
    }
}

/// Title screen: pick a scenario or load a save.
public struct MainMenuView: View {
    let onNewGame: (ScenarioDef) -> Void
    let onLoad: (URL) -> Void

    public init(onNewGame: @escaping (ScenarioDef) -> Void, onLoad: @escaping (URL) -> Void) {
        self.onNewGame = onNewGame
        self.onLoad = onLoad
    }

    public var body: some View {
        VStack(spacing: 12) {
            Text("Wildhaven").font(.largeTitle)
            ForEach(ScenarioCatalog.all) { s in
                Button(s.name) { onNewGame(s) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
