import AppKit
import SpriteKit
import SwiftUI
import WildAnimals
import WildArt
import WildCore
import WildPeople
import WildRender
import WildSim
import WildUI

/// Owns the running game and switches between the title screen and play.
@Observable
final class GameHost {
    enum Screen { case menu, playing }

    var screen: Screen = .menu
    /// The running host, so the app delegate can save on quit.
    static weak var current: GameHost?
    /// Real seconds between autosaves while playing.
    static let autosaveInterval: TimeInterval = 5 * 60
    private var lastSaved = Date()
    @ObservationIgnored private var autosaveTimer: Timer?
    private(set) var engine: GameEngine?
    private(set) var scene: GameScene?
    private(set) var controller: ZooController?
    let session = SessionState()

    func start(_ world: GameWorld) {
        let engine = GameEngine(world: world)
        engine.session = session
        for s in SimModule.systems() { engine.add(s) }
        for s in AnimalsModule.systems() { engine.add(s) }
        for s in PeopleModule.systems() { engine.add(s) }
        let controller = ZooController(world: world)
        session.tool = .select
        session.selection = nil
        session.speed = .normal
        self.engine = engine
        self.controller = controller
        self.scene = GameScene(engine: engine, session: session, commands: controller)
        screen = .playing
        lastSaved = Date()
        GameHost.current = self
        autosaveTimer?.invalidate()
        autosaveTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self, self.screen == .playing,
                  Date().timeIntervalSince(self.lastSaved) >= Self.autosaveInterval else { return }
            self.save(toast: "Autosaved")
        }
    }

    func newGame(_ def: ScenarioDef, name: String) {
        let world = ScenarioFactory.make(def, seed: UInt64.random(in: 1...UInt64.max))
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        world.zooName = trimmed.isEmpty ? def.name : trimmed
        start(world)
    }

    func load(_ url: URL) {
        if screen == .playing { save(toast: nil) }   // keep the zoo you're leaving
        do {
            start(try SaveGame.load(url))
        } catch {
            session.showToast("Couldn't load that save.")
        }
    }

    func save() { save(toast: "") }

    /// Saves the running zoo to its own slot. `toast`: "" = the usual "Saved …", nil = silent.
    func save(toast: String?) {
        guard let world = engine?.world else { return }
        do {
            let info = try SaveGame.save(world)
            lastSaved = Date()
            if let t = toast { session.showToast(t.isEmpty ? "Saved \u{201C}\(info.title)\u{201D}" : t) }
        } catch {
            session.showToast("Couldn't save the game.")
        }
    }

    /// Called when the app quits or its window closes: never lose progress silently.
    func saveOnExit() {
        if screen == .playing { save(toast: nil) }
    }

    func quitToMenu() {
        autosaveTimer?.invalidate()
        autosaveTimer = nil
        scene = nil
        engine = nil
        controller = nil
        screen = .menu
    }
}

struct RootView: View {
    let host: GameHost

    var body: some View {
        Group {
            switch host.screen {
            case .menu:
                MainMenuView(onNewGame: { host.newGame($0, name: $1) }, onLoad: { host.load($0) })
            case .playing:
                if let scene = host.scene, let engine = host.engine, let controller = host.controller {
                    ZStack {
                        SpriteView(scene: scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                            .ignoresSafeArea()
                        HUDView(engine: engine, session: host.session, commands: controller,
                                actions: HUDActions(save: { host.save() },
                                                    load: { host.load($0) },
                                                    quitToMenu: { host.quitToMenu() }))
                    }
                }
            }
        }
        .frame(minWidth: 1100, minHeight: 720)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        SpriteFactory.shared.preload()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Quitting (⌘Q) or closing the window saves the zoo first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        GameHost.current?.saveOnExit()
        return .terminateNow
    }
}

@main
struct WildhavenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var host = GameHost()

    var body: some Scene {
        WindowGroup("Wildhaven") {
            RootView(host: host)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .saveItem) {
                Button("Save Zoo") { host.save() }
                    .keyboardShortcut("s")
                    .disabled(host.screen != .playing)
            }
        }
    }
}
