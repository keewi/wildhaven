import AppKit
import SpriteKit
import WildArt
import WildCore

/// Turns mouse input into tool previews and `ZooCommand`s.
final class ToolController {
    unowned let scene: GameScene

    let groundRoot = SKNode()   // tinted diamonds / terrain ghosts on the ground
    let ghostRoot = SKNode()    // ghost sprites drawn on top of everything
    private var diamondPool: [SKSpriteNode] = []
    private var ghostPool: [SKSpriteNode] = []
    private let edgeShape = SKShapeNode()

    /// Cursor position in tile space (nil when the cursor is off the map view).
    private(set) var cursor: Vec2?
    private var dragStart: Vec2?
    private var dragStartPoint: CGPoint?
    private var isDragging = false
    private var lastTool: Tool?
    private var lastRotation = 0
    private var lastPreviewSignature: String?
    private var lastWorldRevision = (-1, -1, -1, -1)
    var needsRefresh = true

    init(scene: GameScene) {
        self.scene = scene
        groundRoot.zPosition = ZBand.groundOverlay
        ghostRoot.zPosition = ZBand.preview
        edgeShape.lineWidth = 3
        edgeShape.lineCap = .round
        edgeShape.glowWidth = 1.5
        edgeShape.zPosition = 1
        ghostRoot.addChild(edgeShape)
    }

    var world: GameWorld { scene.engine.world }
    var session: SessionState { scene.session }

    // MARK: Mouse

    func mouseMoved(_ p: CGPoint?) {
        cursor = p?.tileSpace
        needsRefresh = true
    }

    func mouseDown(_ p: CGPoint) {
        cursor = p.tileSpace
        dragStart = cursor
        dragStartPoint = p
        isDragging = false
        needsRefresh = true
    }

    func mouseDragged(_ p: CGPoint) {
        cursor = p.tileSpace
        if let s = dragStartPoint, hypot(p.x - s.x, p.y - s.y) > 4 * max(1, scene.cameraScale) { isDragging = true }
        needsRefresh = true
    }

    func mouseUp(_ p: CGPoint) {
        cursor = p.tileSpace
        defer {
            dragStart = nil
            dragStartPoint = nil
            isDragging = false
            needsRefresh = true
        }
        if session.tool == .select {
            if !isDragging { select(at: p) }
            return
        }
        guard let cmd = command() else { return }
        let r = scene.commands.apply(cmd)
        if !r.success { session.showToast(r.message ?? "You can't do that here.") }
        lastPreviewSignature = nil
    }

    func cancelDrag() {
        dragStart = nil
        dragStartPoint = nil
        isDragging = false
        needsRefresh = true
    }

    // MARK: Selection

    private func select(at p: CGPoint) {
        let v = p.tileSpace
        if let ref = scene.entities.pick(at: p) {
            session.selection = ref
            return
        }
        if let e = nearestEdge(v), world.fences[e] != nil, edgeDistance(v, e) < 0.18 {
            session.selection = .fence(e)
            return
        }
        let t = v.tile
        guard world.inBounds(t) else { session.selection = nil; return }
        if let o = world.object(at: t) { session.selection = .object(o.id); return }
        if let enc = world.enclosure(at: t) { session.selection = .enclosure(enc.id); return }
        session.selection = .tile(t)
    }

    // MARK: Geometry

    private func clampTile(_ t: TilePos) -> TilePos {
        TilePos(max(0, min(world.width - 1, t.x)), max(0, min(world.height - 1, t.y)))
    }

    /// Rectangle of tiles between the drag start and the cursor (or just the hover tile).
    func rectTiles() -> [TilePos] {
        guard let c = cursor else { return [] }
        let a = (dragStart ?? c).tile, b = c.tile
        if dragStart == nil && !world.inBounds(b) { return [] }
        let ca = clampTile(a), cb = clampTile(b)
        var out: [TilePos] = []
        for y in min(ca.y, cb.y)...max(ca.y, cb.y) {
            for x in min(ca.x, cb.x)...max(ca.x, cb.x) { out.append(TilePos(x, y)) }
        }
        return out
    }

    /// The north or west edge nearest a tile-space point.
    func nearestEdge(_ v: Vec2) -> EdgeKey? {
        let ny = Int(v.y.rounded()), nx = Int(v.x.rounded())
        let dN = abs(v.y - Double(ny)), dW = abs(v.x - Double(nx))
        let e = dN <= dW ? EdgeKey(Int(v.x.rounded(.down)), ny, .north) : EdgeKey(nx, Int(v.y.rounded(.down)), .west)
        return validEdge(e) ? e : nil
    }

    private func edgeDistance(_ v: Vec2, _ e: EdgeKey) -> Double {
        e.side == .north ? abs(v.y - Double(e.y)) : abs(v.x - Double(e.x))
    }

    private func validEdge(_ e: EdgeKey) -> Bool {
        switch e.side {
        case .north: return e.x >= 0 && e.x < world.width && e.y >= 0 && e.y <= world.height
        case .west: return e.y >= 0 && e.y < world.height && e.x >= 0 && e.x <= world.width
        }
    }

    /// The fence edge under the mouse, if there is one nearby.
    func hoverEdge() -> EdgeKey? {
        guard let c = cursor, let e = nearestEdge(c), world.fences[e] != nil else { return nil }
        return e
    }

    /// Straight line of edges from the drag start to the cursor, snapped to the dominant axis.
    func lineEdges() -> [EdgeKey] {
        guard let c = cursor else { return [] }
        guard let s = dragStart, isDragging else { return nearestEdge(c).map { [$0] } ?? [] }
        let dx = c.x - s.x, dy = c.y - s.y
        var out: [EdgeKey] = []
        if abs(dx) >= abs(dy) {
            // Along x: north edges on the grid line nearest the start.
            let y = max(0, min(world.height, Int(s.y.rounded())))
            let x0 = max(0, min(world.width - 1, Int(min(s.x, c.x).rounded(.down))))
            let x1 = max(0, min(world.width - 1, Int(max(s.x, c.x).rounded(.down))))
            for x in x0...x1 { out.append(EdgeKey(x, y, .north)) }
        } else {
            let x = max(0, min(world.width, Int(s.x.rounded())))
            let y0 = max(0, min(world.height - 1, Int(min(s.y, c.y).rounded(.down))))
            let y1 = max(0, min(world.height - 1, Int(max(s.y, c.y).rounded(.down))))
            for y in y0...y1 { out.append(EdgeKey(x, y, .west)) }
        }
        return out
    }

    var hoverTile: TilePos? {
        guard let c = cursor, world.inBounds(c.tile) else { return nil }
        return c.tile
    }

    /// The command the current tool would issue right now.
    func command() -> ZooCommand? {
        switch session.tool {
        case .select: return nil
        case .terrain(let t):
            let tiles = rectTiles(); return tiles.isEmpty ? nil : .paintTerrain(t, tiles)
        case .path:
            let tiles = rectTiles(); return tiles.isEmpty ? nil : .paintTerrain(.path, tiles)
        case .fence(let type):
            let e = lineEdges(); return e.isEmpty ? nil : .buildFence(type, e)
        case .removeFence:
            let e = lineEdges()
            let existing = e.filter { world.fences[$0] != nil }
            return e.isEmpty ? nil : .removeFences(existing.isEmpty ? e : existing)
        case .gate:
            return hoverEdge().map { .setGate($0) }
        case .object(let id):
            return hoverTile.map { .placeObject(defId: id, at: $0, rotation: session.placementRotation) }
        case .animal(let id):
            return hoverTile.map { .adoptAnimal(speciesId: id, at: $0) }
        case .staff(let role):
            return hoverTile.map { .hireStaff(role, at: $0) }
        case .bulldoze:
            return hoverTile.map { .bulldoze($0) }
        }
    }

    // MARK: Preview

    func update() {
        let tool = session.tool
        if tool != lastTool {
            lastTool = tool
            if tool == .select { session.previewCost = nil }
            cancelDrag()
        }
        if session.placementRotation != lastRotation { lastRotation = session.placementRotation; needsRefresh = true }
        let rev = (world.terrainRevision, world.fenceRevision, world.objectRevision, world.enclosureRevision)
        if rev != lastWorldRevision { lastWorldRevision = rev; needsRefresh = true }
        guard needsRefresh else { return }
        needsRefresh = false

        let hover = hoverTile
        if session.hoverTile != hover { session.hoverTile = hover }

        var diamonds: [(TilePos, NSColor, SpriteKey?)] = []
        var ghosts: [(SpriteKey, CGPoint, NSColor)] = []
        var edgeColor: NSColor?
        var edges: [EdgeKey] = []
        var cost: Double?

        let result = command().map { scene.commands.preview($0) }
        let color = (result?.success ?? false) ? Palette.valid : Palette.invalid
        if let r = result { cost = r.cost }

        switch tool {
        case .select:
            if let h = hover { diamonds.append((h, Palette.hover, nil)) }
        case .terrain(let t):
            for tile in rectTiles() { diamonds.append((tile, color, .terrain(t, variant: TerrainRenderer.variant(tile.x, tile.y)))) }
        case .path:
            for tile in rectTiles() { diamonds.append((tile, color, .terrain(.path, variant: TerrainRenderer.variant(tile.x, tile.y)))) }
        case .fence(let type):
            edges = lineEdges()
            edgeColor = color
            for e in edges { ghosts.append((.fence(type, side: e.side, damaged: false), e.midpoint.screen, color)) }
        case .removeFence:
            edges = lineEdges()
            edgeColor = (result?.success ?? false) ? Palette.invalid : Palette.rgb(0x9A8E80)
        case .gate:
            if let e = hoverEdge() {
                edges = [e]
                edgeColor = color
                ghosts.append((.gate(world.fences[e]?.type ?? .wood, side: e.side), e.midpoint.screen, color))
            }
        case .object(let id):
            if let h = hover { diamonds.append((h, color, nil)); ghosts.append((.object(id, rotation: session.placementRotation), h.center.screen, color)) }
        case .animal(let id):
            if let h = hover {
                diamonds.append((h, color, nil))
                ghosts.append((.animal(species: id, pose: .stand, frame: 0, baby: false), h.center.screen, color))
            }
        case .staff(let role):
            if let h = hover {
                diamonds.append((h, color, nil))
                ghosts.append((.person(.staff(role), pose: .stand, frame: 0), h.center.screen, color))
            }
        case .bulldoze:
            if let h = hover { diamonds.append((h, (result?.success ?? false) ? Palette.invalid : Palette.rgb(0x9A8E80), nil)) }
        }

        // Cost only matters for build tools with something under the cursor.
        let newCost: Double? = tool == .select ? nil : cost
        if session.previewCost != newCost { session.previewCost = newCost }

        draw(diamonds: diamonds, ghosts: ghosts, edges: edges, edgeColor: edgeColor)
    }

    private func draw(diamonds: [(TilePos, NSColor, SpriteKey?)], ghosts: [(SpriteKey, CGPoint, NSColor)],
                      edges: [EdgeKey], edgeColor: NSColor?) {
        // Ground diamonds (and terrain ghosts under them).
        let needed = diamonds.count * 2
        while diamondPool.count < needed {
            let n = SKSpriteNode()
            groundRoot.addChild(n)
            diamondPool.append(n)
        }
        for (i, d) in diamonds.enumerated() {
            let pos = d.0.center.screen
            let ghost = diamondPool[i * 2], rim = diamondPool[i * 2 + 1]
            if let key = d.2 {
                ghost.apply(Sprites.get(key))
                ghost.position = pos
                ghost.color = d.1
                ghost.colorBlendFactor = 0.25
                ghost.alpha = 0.85
                ghost.zPosition = 0
                ghost.isHidden = false
            } else {
                ghost.isHidden = true
            }
            rim.texture = HelperTextures.diamond
            rim.size = CGSize(width: Iso.tileWidth, height: Iso.tileHeight)
            rim.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            rim.position = pos
            rim.color = d.1
            rim.colorBlendFactor = 1
            rim.alpha = d.2 == nil ? 0.9 : 0.6
            rim.zPosition = 1
            rim.isHidden = false
        }
        for i in needed..<diamondPool.count { diamondPool[i].isHidden = true }

        // Ghost sprites on top.
        while ghostPool.count < ghosts.count {
            let n = SKSpriteNode()
            ghostRoot.addChild(n)
            ghostPool.append(n)
        }
        for (i, g) in ghosts.enumerated() {
            let n = ghostPool[i]
            n.apply(Sprites.get(g.0))
            n.position = g.1
            n.color = g.2
            n.colorBlendFactor = 0.45
            n.alpha = 0.72
            // Keep ghosts depth-ordered among themselves.
            n.zPosition = 2 + CGFloat(Iso.depth(g.1.tileSpace)) * 0.01
            n.isHidden = false
        }
        for i in ghosts.count..<ghostPool.count { ghostPool[i].isHidden = true }

        if let c = edgeColor, !edges.isEmpty {
            let p = CGMutablePath()
            for e in edges {
                let (a, b) = e.endpoints
                p.move(to: a.screen)
                p.addLine(to: b.screen)
            }
            edgeShape.path = p
            edgeShape.strokeColor = c.withAlphaComponent(0.85)
            edgeShape.isHidden = false
        } else {
            edgeShape.isHidden = true
        }
    }
}
