import AppKit
import SwiftUI
import WildArt
import WildCore

/// Actions the HUD can ask the app to perform.
public struct HUDActions {
    public var save: () -> Void
    public var load: (URL) -> Void
    public var quitToMenu: () -> Void
    /// Starts a fresh zoo in another scenario (the campaign's next step).
    public var startScenario: (ScenarioDef) -> Void

    public init(save: @escaping () -> Void, load: @escaping (URL) -> Void, quitToMenu: @escaping () -> Void,
                startScenario: @escaping (ScenarioDef) -> Void = { _ in }) {
        self.save = save
        self.load = load
        self.quitToMenu = quitToMenu
        self.startScenario = startScenario
    }
}

/// The in-game overlay (top bar, build toolbar, info panels). Drawn on top of the map.
public struct HUDView: View {
    let engine: GameEngine
    let session: SessionState
    let commands: ZooCommandHandler
    let actions: HUDActions
    @State private var ui: HUDState

    public init(engine: GameEngine, session: SessionState, commands: ZooCommandHandler, actions: HUDActions) {
        self.engine = engine
        self.session = session
        self.commands = commands
        self.actions = actions
        // Show a toast that was posted just before the HUD appeared (e.g. "Couldn't load that save").
        _ui = State(initialValue: HUDState(initialToast: session.toast != nil && session.toastId > 0 ? session.toastId : nil))
    }

    public var body: some View {
        // GameWorld isn't observable, so re-read it a few times a second.
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            HUDRoot(env: HUDEnv(world: engine.world, session: session, commands: commands, ui: ui, actions: actions,
                                tick: context.date))
        }
        .fontDesign(.rounded)
        .onAppear { installKeyMonitor() }
        .onDisappear { removeKeyMonitor() }
        .onChange(of: session.toastId) { _, newValue in
            ui.visibleToastId = session.toast == nil ? nil : newValue
        }
        .task(id: ui.visibleToastId) {
            guard ui.visibleToastId != nil else { return }
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled { ui.visibleToastId = nil }
        }
    }

    private func installKeyMonitor() {
        guard ui.keyMonitor == nil else { return }
        let ui = ui, session = session, engine = engine
        ui.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            HUDKeys.handle(event, ui: ui, session: session, world: engine.world) ? nil : event
        }
        // Control-click anywhere: back to the Select tool and close any open build palette.
        ui.mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard event.modifierFlags.contains(.control), event.window?.isKeyWindow == true else { return event }
            session.tool = .select
            session.previewCost = nil
            ui.category = nil
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let m = ui.keyMonitor { NSEvent.removeMonitor(m) }
        if let m = ui.mouseMonitor { NSEvent.removeMonitor(m) }
        ui.keyMonitor = nil
        ui.mouseMonitor = nil
    }
}

// MARK: - HUD-local state

@Observable
final class HUDState {
    enum Panel: Equatable { case finances, goals, messages, staff, menu }

    var panel: Panel?
    var category: BuildCategory?
    var visibleToastId: Int?
    var speedBeforePause: GameSpeed = .normal
    var bannerDismissed = false
    /// The goal-complete card on screen, if any.
    var celebration: Celebration?
    /// The player has tried a faster speed (ticks off the last tutorial step).
    var tutorialSpedUp = false
    /// The pause menu shows the controls list instead of its buttons.
    var showControls = false
    @ObservationIgnored var keyMonitor: Any?
    @ObservationIgnored var mouseMonitor: Any?

    init(initialToast: Int? = nil) {
        visibleToastId = initialToast
    }

    func toggle(_ p: Panel, session: SessionState) {
        if panel == p { close(session: session) } else { open(p, session: session) }
    }

    func open(_ p: Panel, session: SessionState) {
        if panel == .menu { resume(session) }
        if p == .menu {
            if session.speed != .paused { speedBeforePause = session.speed }
            session.speed = .paused
        }
        panel = p
    }

    func close(session: SessionState) {
        if panel == .menu { resume(session); showControls = false }
        panel = nil
    }

    private func resume(_ session: SessionState) {
        if session.speed == .paused { session.speed = speedBeforePause }
    }

    func togglePause(_ session: SessionState) {
        if session.speed == .paused {
            session.speed = speedBeforePause == .paused ? .normal : speedBeforePause
        } else {
            speedBeforePause = session.speed
            session.speed = .paused
        }
    }

    func setSpeed(_ s: GameSpeed, _ session: SessionState) {
        if s != .paused { speedBeforePause = s }
        session.speed = s
    }
}

/// Everything a HUD subview needs, re-created on every refresh.
struct HUDEnv {
    let world: GameWorld
    let session: SessionState
    let commands: ZooCommandHandler
    let ui: HUDState
    let actions: HUDActions
    /// Changes every refresh. GameWorld is a class, so without this SwiftUI sees "the same" env and skips redraws.
    var tick: Date = .now

    /// Apply a command and surface failures as a toast.
    @discardableResult
    func send(_ cmd: ZooCommand) -> Bool {
        let r = commands.apply(cmd)
        if !r.success { session.showToast(r.message ?? "That can't be done right now.") }
        return r.success
    }

    func select(_ ref: EntityRef, focus: Bool = false) {
        session.selection = ref
        if focus { locate(ref) }
    }

    func locate(_ ref: EntityRef) {
        if let t = WorldQuery.locateTile(ref, world: world) { session.cameraFocusRequest = t }
    }
}

// MARK: - Layout

struct HUDRoot: View {
    let env: HUDEnv

    var body: some View {
        let ui = env.ui
        ZStack {
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        StatsBar(env: env)
                        MessageTicker(env: env)
                        if Lesson.isActive(env.world) { LessonCard(env: env) }
                        if ui.panel == .goals { GoalsPanel(env: env).transition(.opacity) }
                        if ui.panel == .messages { MessagesPanel(env: env).transition(.opacity) }
                        if ui.panel == .staff { StaffPanel(env: env).transition(.opacity) }
                        if ui.panel == nil && !Lesson.isActive(env.world) {
                            if env.world.scenario.id != "firstSteps" { TutorialCard(env: env) }
                            GoalsTracker(env: env)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 10) {
                        ControlsBar(env: env)
                        if let sel = env.session.selection, ui.panel != .finances {
                            InfoPanel(env: env, ref: sel).id(sel)
                        }
                    }
                }
                Spacer(minLength: 0)
                // Size the dock first so the panels above shrink (and scroll) instead of pushing it off-screen.
                BuildDock(env: env).layoutPriority(1)
            }
            .padding(12)

            // Win / lose banner: low and centred, above the build bar, clear of the top-left panels.
            VStack {
                Spacer()
                ScenarioBanner(env: env).padding(.bottom, 92)
            }

            VStack(spacing: 10) {
                Color.clear.frame(height: 64)
                if let c = ui.celebration {
                    CelebrationCard(c: c).id(c.id).transition(.move(edge: .top).combined(with: .opacity))
                }
                if let id = ui.visibleToastId, id == env.session.toastId, let text = env.session.toast {
                    ToastView(text: text).id(id).transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .allowsHitTesting(true)

            if ui.panel == .finances {
                FinancesPanel(env: env)
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
            }

            if ui.panel == .menu {
                Color(hex: 0x2A1E14, opacity: 0.28)
                    .ignoresSafeArea()
                    .onTapGesture { ui.close(session: env.session) }
                PauseMenu(env: env)
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: ui.panel)
        .animation(.easeOut(duration: 0.16), value: ui.category)
        .animation(.easeOut(duration: 0.2), value: ui.visibleToastId)
        .animation(.spring(duration: 0.35), value: ui.celebration)
        .onChange(of: GoalTally(env.world)) { old, new in
            // A better medal after the win brings the banner back to show it.
            if env.world.goalsMet, new.medal > old.medal, old.scenarioId == new.scenarioId { ui.bannerDismissed = false }
            if let c = Celebration.make(from: old, to: new, world: env.world) { ui.celebration = c }
        }
        .onChange(of: LessonProgress(env), initial: true) { old, new in
            let w = env.world
            if new.done, let step = Lesson.current(w) {
                env.session.showToast("Done: \(step.title)")
                // Put the finished step's tool down so a stray click can't buy or hire a second one.
                if env.session.tool != .select { env.session.tool = .select }
                Lesson.advance(w)
                return
            }
            // A new step (or a zoo just loaded mid-lesson): point the camera at where it happens.
            if new.step != old.step || old == new, let step = Lesson.current(w), let f = step.focus?(w) {
                env.session.cameraFocusRequest = f
            }
        }
        .task(id: ui.celebration?.id) {
            guard ui.celebration != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { ui.celebration = nil }
        }
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").foregroundStyle(Theme.sun)
            Text(text).hudText(13, weight: .semibold)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .paintedPanel(radius: 20)
        .allowsHitTesting(false)
    }
}

// MARK: - Keyboard

enum HUDKeys {
    /// Returns true if the key was handled (and should not reach the map).
    static func handle(_ event: NSEvent, ui: HUDState, session: SessionState, world: GameWorld) -> Bool {
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return false }
        // Never steal keys from a text field (e.g. renaming an enclosure).
        if NSApp.keyWindow?.firstResponder is NSText { return false }

        if event.keyCode == 53 { // Esc
            if ui.panel != nil { ui.close(session: session); return true }
            if ui.category != nil { ui.category = nil; if session.tool != .select { session.tool = .select }; return true }
            if session.tool != .select { session.tool = .select; return true }
            if session.selection != nil { session.selection = nil; return true }
            return false
        }
        if ui.panel == .menu { return false }

        if event.keyCode == 49 { // Space
            ui.togglePause(session)
            return true
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "1": ui.setSpeed(.normal, session); return true
        case "2": ui.setSpeed(.fast, session); return true
        case "3": ui.setSpeed(.fastest, session); return true
        case "b":
            if session.tool == .bulldoze {
                session.tool = .select
            } else {
                session.tool = .bulldoze
                ui.category = nil
            }
            return true
        case "r":
            // Turn the object in hand (benches); ignored for everything else.
            guard case .object(let id) = session.tool, ObjectCatalog.def(id)?.isRotatable == true else { return false }
            session.placementRotation = (session.placementRotation + 1) % 4
            return true
        case "f": ui.toggle(.finances, session: session); return true
        case "g": ui.toggle(.goals, session: session); return true
        case "m": ui.toggle(.messages, session: session); return true
        case "t": ui.toggle(.staff, session: session); return true
        case "h", "?", "/":
            ui.showControls = true
            ui.open(.menu, session: session)
            return true
        default: return false
        }
    }
}
