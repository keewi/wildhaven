import AppKit
import SpriteKit
import WildArt
import WildCore

/// The isometric map view: draws the world, runs the camera and turns mouse/keyboard input into tool actions.
///
/// Controls: left-click/drag uses the current tool; right-drag, middle-drag, two-finger trackpad scroll and
/// WASD/arrow keys pan; pinch, ⌘-scroll and a plain mouse wheel zoom about the cursor (0.5×–2.5×);
/// Escape, Space and 1/2/3 are handled by the HUD (WildUI); the map only handles camera keys.
public final class GameScene: SKScene {
    public let engine: GameEngine
    public let session: SessionState
    public let commands: ZooCommandHandler
    private var lastTime: TimeInterval?

    // Layers
    let worldRoot = SKNode()
    let cameraNode = SKCameraNode()
    let terrain = TerrainRenderer()
    let entities = EntityRenderer()
    private(set) lazy var tools = ToolController(scene: self)
    private let sky = SKSpriteNode(texture: HelperTextures.sky)
    private let tint = SKSpriteNode(color: .black, size: CGSize(width: 10, height: 10))

    private var builtWorld: ObjectIdentifier?
    private var didCenterCamera = false

    // Camera state
    static let minZoom: CGFloat = 0.5
    static let maxZoom: CGFloat = 2.5
    var cameraScale: CGFloat { cameraNode.xScale }
    private var heldKeys: Set<String> = []
    private var keyMonitor: Any?
    private var pointerMonitor: Any?
    private var isPanDragging = false
    private var trackingArea: NSTrackingArea?
    private var lastSpeed: GameSpeed = .normal

    public init(engine: GameEngine, session: SessionState, commands: ZooCommandHandler) {
        self.engine = engine
        self.session = session
        self.commands = commands
        super.init(size: CGSize(width: 1280, height: 800))
        scaleMode = .resizeFill
        backgroundColor = Palette.skyBottom
        setUpNodes()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setUpNodes() {
        addChild(worldRoot)
        worldRoot.addChild(terrain.root)
        worldRoot.addChild(entities.litterRoot)
        worldRoot.addChild(entities.root)
        worldRoot.addChild(tools.groundRoot)
        worldRoot.addChild(tools.ghostRoot)

        addChild(cameraNode)
        camera = cameraNode
        sky.zPosition = ZBand.sky
        cameraNode.addChild(sky)
        tint.zPosition = ZBand.tint
        tint.alpha = 0
        cameraNode.addChild(tint)
        layoutCameraChildren()
    }

    // MARK: Lifecycle

    public override func didMove(to view: SKView) {
        super.didMove(to: view)
        view.ignoresSiblingOrder = true
        installInput(view)
    }

    public override func willMove(from view: SKView) {
        super.willMove(from: view)
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        if let m = pointerMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
        pointerMonitor = nil
        if let t = trackingArea { view.removeTrackingArea(t) }
        trackingArea = nil
    }

    public override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        layoutCameraChildren()
        clampCamera()
    }

    private func layoutCameraChildren() {
        // Camera children scale with the camera, so size them in view points.
        sky.size = CGSize(width: size.width + 4, height: size.height + 4)
        tint.size = sky.size
    }

    private func rebuildIfNeeded() {
        let world = engine.world
        let id = ObjectIdentifier(world)
        guard builtWorld != id else { return }
        builtWorld = id
        entities.reset()
        terrain.rebuild(world: world)
        if !didCenterCamera {
            didCenterCamera = true
            cameraNode.setScale(1)
            cameraNode.position = world.entranceTile.center.screen
            // Nudge so the entrance sits in the lower third with the zoo spread out above it.
            cameraNode.position.y += size.height * 0.2
            clampCamera()
        }
    }

    public override func update(_ currentTime: TimeInterval) {
        let dt = lastTime.map { min(0.25, currentTime - $0) } ?? 0
        lastTime = currentTime
        engine.tick(realDt: dt)
        renderFrame(dt: dt)
    }

    /// Everything except the simulation tick (also used by the debug snapshot).
    func renderFrame(dt: Double) {
        rebuildIfNeeded()
        let world = engine.world
        if session.speed != .paused { lastSpeed = session.speed }

        if let focus = session.cameraFocusRequest {
            cameraNode.position = focus.center.screen
            clampCamera()
            session.cameraFocusRequest = nil
        }
        panWithKeys(dt: dt)

        terrain.sync(world: world)
        terrain.setGridVisible(session.showGrid)
        terrain.cull(visible: visibleRect.insetBy(dx: -64, dy: -64))
        entities.sync(world: world, dt: dt)
        tools.update()
        entities.updateSelection(session.selection, world: world)
        updateDayNight(world.clock.timeOfDay)
    }

    var visibleRect: CGRect {
        let s = cameraNode.xScale
        let w = size.width * s, h = size.height * s
        return CGRect(x: cameraNode.position.x - w / 2, y: cameraNode.position.y - h / 2, width: w, height: h)
    }

    /// Very gentle day/night wash. timeOfDay 0 = midnight, 0.5 = noon (animals sleep when t > 0.8 or t < 0.2).
    /// Dusk deepens from 0.72 to 0.85, night holds until 0.15, and a warm dawn fades out by 0.3.
    /// Never more than ~14% so the art stays readable.
    private func updateDayNight(_ t: Double) {
        let night: Double
        if t >= 0.72 { night = min(1, (t - 0.72) / 0.13) }
        else if t < 0.15 { night = 1 }
        else if t < 0.25 { night = 1 - (t - 0.15) / 0.1 }
        else { night = 0 }
        let dawn = (t >= 0.15 && t < 0.3) ? 1 - abs(t - 0.22) / 0.08 : 0
        tint.alpha = CGFloat(max(0.14 * night * night, 0.06 * max(0, dawn)))
        tint.color = night > 0.05 ? NSColor(srgbRed: 0.22, green: 0.18, blue: 0.38, alpha: 1)
                                  : NSColor(srgbRed: 0.95, green: 0.72, blue: 0.5, alpha: 1)
    }

    // MARK: Camera

    func clampCamera() {
        let w = Double(engine.world.width), h = Double(engine.world.height)
        let minX = Vec2(0, h).screen.x, maxX = Vec2(w, 0).screen.x
        let minY = Vec2(w, h).screen.y, maxY = Vec2(0, 0).screen.y
        cameraNode.position.x = max(minX, min(maxX, cameraNode.position.x))
        cameraNode.position.y = max(minY, min(maxY, cameraNode.position.y))
    }

    /// Zoom by a factor, keeping the scene point under `anchorInView` fixed.
    func zoom(by factor: CGFloat, anchorInView: CGPoint?) {
        let old = cameraNode.xScale
        let newZoom = max(Self.minZoom, min(Self.maxZoom, (1 / old) * factor))
        let new = 1 / newZoom
        guard abs(new - old) > 1e-6 else { return }
        if let a = anchorInView, view != nil {
            let p = convertPoint(fromView: a)
            let c = cameraNode.position
            cameraNode.position = CGPoint(x: p.x + (c.x - p.x) * new / old, y: p.y + (c.y - p.y) * new / old)
        }
        cameraNode.setScale(new)
        clampCamera()
        tools.needsRefresh = true
    }

    /// Pan by a delta in view points (positive x = drag content right).
    func pan(byViewDelta dx: CGFloat, _ dy: CGFloat) {
        let s = cameraNode.xScale
        cameraNode.position.x -= dx * s
        cameraNode.position.y -= dy * s
        clampCamera()
    }

    private func panWithKeys(dt: Double) {
        guard !heldKeys.isEmpty else { return }
        if let w = view?.window, !w.isKeyWindow { heldKeys.removeAll(); return }
        var dx: CGFloat = 0, dy: CGFloat = 0
        if heldKeys.contains("left") { dx -= 1 }
        if heldKeys.contains("right") { dx += 1 }
        if heldKeys.contains("up") { dy += 1 }
        if heldKeys.contains("down") { dy -= 1 }
        guard dx != 0 || dy != 0 else { return }
        let speed: CGFloat = 700 * cameraNode.xScale * CGFloat(dt)
        cameraNode.position.x += dx * speed
        cameraNode.position.y += dy * speed
        clampCamera()
        tools.needsRefresh = true
    }

    // MARK: Input plumbing

    private func installInput(_ view: SKView) {
        if trackingArea == nil {
            let t = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                   owner: self, userInfo: nil)
            view.addTrackingArea(t)
            trackingArea = t
        }
        view.window?.acceptsMouseMovedEvents = true
        DispatchQueue.main.async { [weak view] in
            guard let view, let w = view.window else { return }
            w.acceptsMouseMovedEvents = true
            if !(w.firstResponder is NSTextView) { w.makeFirstResponder(view) }
        }
        if keyMonitor == nil {
            // A local monitor is more reliable than the responder chain under SwiftUI, and lets us leave keys
            // alone while a text field has focus.
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
                guard let self else { return e }
                return self.handleKey(e) ? nil : e
            }
        }
        if pointerMonitor == nil {
            // SKView only forwards left-button events to its scene; scroll, pinch and right/middle drags
            // are picked up here, but only when the cursor is over the map rather than the SwiftUI HUD.
            pointerMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.scrollWheel, .magnify, .rightMouseDown, .rightMouseDragged, .rightMouseUp,
                           .otherMouseDown, .otherMouseDragged, .otherMouseUp]) { [weak self] e in
                guard let self else { return e }
                return self.handlePointer(e) ? nil : e
            }
        }
    }

    /// True if the event is in our window and the topmost view under the cursor is the map's SKView.
    private func isOverMap(_ e: NSEvent) -> Bool {
        guard let view, let window = view.window, e.window === window else { return false }
        let p = view.convert(e.locationInWindow, from: nil)
        guard view.bounds.contains(p) else { return false }
        guard let hit = window.contentView?.hitTest(window.contentView!.convert(e.locationInWindow, from: nil)) else { return false }
        return hit === view || hit.isDescendant(of: view)
    }

    /// A HUD strip (e.g. a build palette) that scrolls itself is under the cursor.
    private func isOverScrollingHUD(_ e: NSEvent) -> Bool {
        guard let content = e.window?.contentView else { return false }
        let p = CGPoint(x: e.locationInWindow.x, y: content.bounds.height - e.locationInWindow.y)
        return session.hudScrollAreas.values.contains { $0.contains(p) }
    }

    private func handlePointer(_ e: NSEvent) -> Bool {
        switch e.type {
        case .rightMouseDown, .otherMouseDown:
            guard isOverMap(e) else { return false }
            isPanDragging = true
            return true
        case .rightMouseDragged, .otherMouseDragged:
            guard isPanDragging else { return false }
            pan(byViewDelta: e.deltaX, -e.deltaY)
            return true
        case .rightMouseUp, .otherMouseUp:
            guard isPanDragging else { return false }
            isPanDragging = false
            return true
        case .scrollWheel:
            guard isOverMap(e), !isOverScrollingHUD(e) else { return false }
            handleScroll(e)
            return true
        case .magnify:
            guard isOverMap(e) else { return false }
            handleMagnify(e)
            return true
        default:
            return false
        }
    }

    private static func keyName(_ e: NSEvent) -> String? {
        switch e.keyCode {
        case 123: return "left"
        case 124: return "right"
        case 125: return "down"
        case 126: return "up"
        case 53: return "escape"
        case 49: return "space"
        default: break
        }
        switch e.charactersIgnoringModifiers?.lowercased() {
        case "w": return "up"
        case "a": return "left"
        case "s": return "down"
        case "d": return "right"
        case "1": return "1"
        case "2": return "2"
        case "3": return "3"
        default: return nil
        }
    }

    /// Returns true if the key was consumed.
    func handleKey(_ e: NSEvent) -> Bool {
        guard let view, let window = view.window, e.window === window, window.isKeyWindow else { return false }
        if window.firstResponder is NSText { return false }  // typing in a text field
        if !e.modifierFlags.intersection([.command, .control, .option]).isEmpty { return false }
        guard let k = Self.keyName(e) else { return false }
        if e.type == .keyUp {
            heldKeys.remove(k)
            return ["left", "right", "up", "down"].contains(k)
        }
        switch k {
        case "left", "right", "up", "down":
            heldKeys.insert(k)
        default: return false
        }
        return true
    }

    // MARK: Mouse events (forwarded by SKView)

    public override func mouseMoved(with event: NSEvent) { tools.mouseMoved(event.location(in: self)) }
    public override func mouseEntered(with event: NSEvent) { tools.mouseMoved(event.location(in: self)) }
    public override func mouseExited(with event: NSEvent) { tools.mouseMoved(nil) }

    public override func mouseDown(with event: NSEvent) {
        if let v = view, let w = v.window, !(w.firstResponder is NSText) { w.makeFirstResponder(v) }
        tools.mouseDown(event.location(in: self))
    }
    public override func mouseDragged(with event: NSEvent) { tools.mouseDragged(event.location(in: self)) }
    public override func mouseUp(with event: NSEvent) { tools.mouseUp(event.location(in: self)) }

    // Fallbacks in case a host forwards these directly (the pointer monitor normally consumes them first).
    public override func rightMouseDragged(with event: NSEvent) { pan(byViewDelta: event.deltaX, -event.deltaY) }
    public override func otherMouseDragged(with event: NSEvent) { pan(byViewDelta: event.deltaX, -event.deltaY) }
    public override func scrollWheel(with event: NSEvent) { handleScroll(event) }
    public override func magnify(with event: NSEvent) { handleMagnify(event) }

    private func handleScroll(_ event: NSEvent) {
        let anchor = view.map { $0.convert(event.locationInWindow, from: nil) }
        if event.modifierFlags.contains(.command) || !event.hasPreciseScrollingDeltas {
            // Mouse wheel or ⌘-scroll: zoom about the cursor.
            let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 12
            zoom(by: pow(1.006, dy), anchorInView: anchor)
        } else {
            // Two-finger trackpad scroll: pan (content follows the fingers).
            pan(byViewDelta: event.scrollingDeltaX, -event.scrollingDeltaY)
        }
        tools.mouseMoved(event.location(in: self))
    }

    private func handleMagnify(_ event: NSEvent) {
        let anchor = view.map { $0.convert(event.locationInWindow, from: nil) }
        zoom(by: 1 + event.magnification, anchorInView: anchor)
    }
}
