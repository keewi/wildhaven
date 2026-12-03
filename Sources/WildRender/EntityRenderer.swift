import AppKit
import SpriteKit
import WildArt
import WildCore

/// Draws everything that stands on the ground: fences, objects, litter, animals, guests and staff.
/// Fences/objects are diffed when their revision changes; litter and characters are synced every frame by id.
final class EntityRenderer {
    let root = SKNode()        // z band 0+: depth-sorted world things
    let litterRoot = SKNode()  // flat ground decals

    struct StaticRecord {
        let node: SKSpriteNode
        var key: SpriteKey
    }

    final class CharRecord {
        let node = SKSpriteNode()
        var key: SpriteKey?
        var facingLeft = false
        var lastPos: Vec2
        var distance: Double = 0
        var seen = 0
        init(pos: Vec2) { lastPos = pos }
    }

    private(set) var fenceNodes: [EdgeKey: StaticRecord] = [:]
    private(set) var objectNodes: [Int: StaticRecord] = [:]
    private var litterNodes: [Int: StaticRecord] = [:]
    private(set) var animalNodes: [Int: CharRecord] = [:]
    private(set) var guestNodes: [Int: CharRecord] = [:]
    private(set) var staffNodes: [Int: CharRecord] = [:]

    private var fenceRevision = -1
    private var objectRevision = -1
    private var frameStamp = 0

    // Selection
    private let ring = SKSpriteNode(texture: HelperTextures.ring)
    private let selectionShape = SKShapeNode()
    private var selectionShapeFor: EntityRef?
    private var selectionShapeRevision = -1
    private var time: Double = 0

    init() {
        litterRoot.zPosition = ZBand.litter
        ring.colorBlendFactor = 1
        ring.color = Palette.select
        ring.isHidden = true
        root.addChild(ring)
        selectionShape.zPosition = ZBand.groundOverlay + 2
        selectionShape.lineWidth = 2.5
        selectionShape.strokeColor = Palette.selectEdge
        selectionShape.fillColor = Palette.rgb(0xFFF2D8, 0.18)
        selectionShape.glowWidth = 1
        selectionShape.lineJoin = .round
        selectionShape.isHidden = true
        root.addChild(selectionShape)
    }

    func reset() {
        for r in fenceNodes.values { r.node.removeFromParent() }
        for r in objectNodes.values { r.node.removeFromParent() }
        for r in litterNodes.values { r.node.removeFromParent() }
        for r in animalNodes.values { r.node.removeFromParent() }
        for r in guestNodes.values { r.node.removeFromParent() }
        for r in staffNodes.values { r.node.removeFromParent() }
        fenceNodes = [:]; objectNodes = [:]; litterNodes = [:]
        animalNodes = [:]; guestNodes = [:]; staffNodes = [:]
        fenceRevision = -1; objectRevision = -1
        selectionShapeFor = nil
    }

    // MARK: Sync

    func sync(world: GameWorld, dt: Double) {
        time += dt
        frameStamp &+= 1
        // Gates follow enclosures, so a new enclosure can restyle a fence without the fences changing.
        let fenceRev = world.fenceRevision &* 31 &+ world.enclosureRevision
        if fenceRev != fenceRevision {
            fenceRevision = fenceRev
            syncFences(world)
        }
        if world.objectRevision != objectRevision {
            objectRevision = world.objectRevision
            syncObjects(world)
        }
        syncLitter(world)
        syncAnimals(world)
        syncGuests(world)
        syncStaff(world)
    }

    static func fenceKey(_ f: Fence, _ e: EdgeKey, gate: Bool = false) -> SpriteKey {
        let damaged = GameWorld.fenceVisualState(f.health) >= 1
        return gate && !damaged ? .gate(f.type, side: e.side) : .fence(f.type, side: e.side, damaged: damaged)
    }

    private func syncFences(_ world: GameWorld) {
        for (e, r) in fenceNodes where world.fences[e] == nil {
            r.node.removeFromParent()
            fenceNodes[e] = nil
        }
        for (e, f) in world.fences {
            let key = Self.fenceKey(f, e, gate: world.gateEdges.contains(e))
            if var r = fenceNodes[e] {
                if r.key != key { r.node.apply(Sprites.get(key)); r.key = key; fenceNodes[e] = r }
                r.node.alpha = f.isBroken ? 0.45 : 1
                continue
            }
            let n = SKSpriteNode()
            n.apply(Sprites.get(key))
            n.position = e.midpoint.screen
            n.zPosition = Depth.z(Depth.fence(e))
            n.alpha = f.isBroken ? 0.45 : 1
            root.addChild(n)
            fenceNodes[e] = StaticRecord(node: n, key: key)
        }
    }

    private func syncObjects(_ world: GameWorld) {
        for (id, r) in objectNodes where world.objects[id] == nil {
            r.node.removeFromParent()
            objectNodes[id] = nil
        }
        for (id, o) in world.objects {
            let key = SpriteKey.object(o.defId, rotation: o.rotation)
            let n: SKSpriteNode
            if let r = objectNodes[id] {
                n = r.node
                if r.key != key { n.apply(Sprites.get(key)); objectNodes[id] = StaticRecord(node: n, key: key) }
            } else {
                n = SKSpriteNode()
                n.apply(Sprites.get(key))
                root.addChild(n)
                objectNodes[id] = StaticRecord(node: n, key: key)
            }
            n.position = Depth.objectCenter(o).screen
            n.zPosition = Depth.z(Depth.object(o), bias: 0.1)
        }
    }

    private func syncLitter(_ world: GameWorld) {
        if litterNodes.count != world.litter.count || !world.litter.keys.allSatisfy({ litterNodes[$0] != nil }) {
            for (id, r) in litterNodes where world.litter[id] == nil {
                r.node.removeFromParent()
                litterNodes[id] = nil
            }
            for (id, l) in world.litter where litterNodes[id] == nil {
                let key = SpriteKey.litter(l.kind)
                let n = SKSpriteNode()
                n.apply(Sprites.get(key))
                n.position = l.pos.screen
                n.zPosition = CGFloat(Iso.depth(l.pos)) * 0.01
                litterRoot.addChild(n)
                litterNodes[id] = StaticRecord(node: n, key: key)
            }
        }
    }

    // MARK: Characters

    private func update(_ r: CharRecord, pos: Vec2, facing: Facing, key: SpriteKey, bias: Double) {
        let n = r.node
        let left = facing == .left
        if r.key != key || r.facingLeft != left {
            // Left-facing sprites are baked separately so the drop shadow still falls away from the sun.
            let s = Sprites.get(key, facingLeft: left)
            n.texture = s.texture
            n.size = s.size
            n.anchorPoint = s.anchor
            r.key = key
            r.facingLeft = left
        }
        n.position = pos.screen
        n.zPosition = Depth.z(Depth.character(pos), bias: bias)
    }

    /// Accumulates distance walked (tile units) so walk frames are tied to movement, not time.
    private func advance(_ r: CharRecord, _ pos: Vec2) {
        let d = pos.distance(to: r.lastPos)
        if d < 2 { r.distance += d }  // ignore teleports
        r.lastPos = pos
        r.seen = frameStamp
    }

    private func walkFrame(_ r: CharRecord, stride: Double) -> Int {
        Int(r.distance / stride) % SpriteKey.walkFrames
    }

    private func record(_ dict: inout [Int: CharRecord], _ id: Int, _ pos: Vec2) -> CharRecord {
        if let r = dict[id] { return r }
        let r = CharRecord(pos: pos)
        root.addChild(r.node)
        dict[id] = r
        return r
    }

    private func prune(_ dict: inout [Int: CharRecord]) {
        for (id, r) in dict where r.seen != frameStamp {
            r.node.removeFromParent()
            dict[id] = nil
        }
    }

    static func animalPose(_ s: AnimalState) -> AnimalPose {
        switch s {
        case .wandering, .escaped: return .walk
        case .eating, .drinking: return .eat
        case .sleeping: return .sleep
        case .swimming: return .swim
        default: return .stand
        }
    }

    static func guestPose(_ s: GuestState) -> PersonPose {
        switch s {
        case .walking, .entering, .leaving: return .walk
        case .resting, .eating: return .sit
        default: return .stand
        }
    }

    static func staffPose(_ s: Staff) -> PersonPose {
        if s.isWorking { return .work }
        return s.path.isEmpty ? .stand : .walk
    }

    /// How far (in tiles) a species' body reaches from its feet; bigger animals are drawn further from a fence
    /// so their bodies don't poke through it.
    static func fenceClearance(_ species: String, baby: Bool) -> Double {
        if baby { return 0.5 }
        switch species {
        case "elephant": return 0.72
        case "giraffe": return 0.62
        case "hippo": return 0.68
        case "polarBear": return 0.64
        case "zebra", "lion", "kangaroo": return 0.58
        default: return 0.5
        }
    }

    /// Pushes a drawn position away from intact fences on its tile's sides.
    static func insetFromFences(_ p: Vec2, clearance m: Double, _ world: GameWorld) -> Vec2 {
        guard m > 0.5 else { return p }
        let t = p.tile
        var fx = p.x - Double(t.x), fy = p.y - Double(t.y)
        func fenced(_ e: EdgeKey) -> Bool { world.fences[e].map { !$0.isBroken } ?? false }
        let w = fenced(EdgeKey(t.x, t.y, .west)), e = fenced(EdgeKey(t.x + 1, t.y, .west))
        let n = fenced(EdgeKey(t.x, t.y, .north)), s = fenced(EdgeKey(t.x, t.y + 1, .north))
        if w && !e { fx = max(fx, m) } else if e && !w { fx = min(fx, 1 - m) }
        if n && !s { fy = max(fy, m) } else if s && !n { fy = min(fy, 1 - m) }
        return Vec2(Double(t.x) + fx, Double(t.y) + fy)
    }

    private func syncAnimals(_ world: GameWorld) {
        for (id, a) in world.animals {
            let r = record(&animalNodes, id, a.pos)
            advance(r, a.pos)
            let drawPos = a.state == .escaped ? a.pos
                : Self.insetFromFences(a.pos, clearance: Self.fenceClearance(a.speciesId, baby: a.isBaby), world)
            let pose = Self.animalPose(a.state)
            let frame: Int
            switch pose {
            case .walk: frame = walkFrame(r, stride: a.isBaby ? 0.12 : 0.2)
            case .swim: frame = Int(a.stateTime * 2.5) % SpriteKey.swimFrames
            default: frame = 0
            }
            update(r, pos: drawPos, facing: a.facing,
                   key: .animal(species: a.speciesId, pose: pose, frame: frame, baby: a.isBaby, female: a.sex == .female), bias: 0.2)
        }
        prune(&animalNodes)
    }

    private func syncGuests(_ world: GameWorld) {
        for (id, g) in world.guests {
            if g.state == .gone { continue }
            let r = record(&guestNodes, id, g.pos)
            advance(r, g.pos)
            let pose = Self.guestPose(g.state)
            let frame = pose == .walk ? walkFrame(r, stride: 0.13) : 0
            update(r, pos: g.pos, facing: g.facing, key: .person(.guest(look: g.look), pose: pose, frame: frame),
                   bias: 0.3 + Double(id % 100) * 0.0005)
        }
        prune(&guestNodes)
    }

    private func syncStaff(_ world: GameWorld) {
        for (id, s) in world.staff {
            let r = record(&staffNodes, id, s.pos)
            advance(r, s.pos)
            let pose = Self.staffPose(s)
            let frame = pose == .walk ? walkFrame(r, stride: 0.13) : 0
            update(r, pos: s.pos, facing: s.facing, key: .person(.staff(s.role), pose: pose, frame: frame),
                   bias: 0.35 + Double(id % 100) * 0.0005)
        }
        prune(&staffNodes)
    }

    // MARK: Picking

    /// Topmost character/object under a scene point, in priority order: animals, guests, staff, objects.
    func pick(at p: CGPoint) -> EntityRef? {
        func topmost(_ dict: [Int: CharRecord]) -> Int? {
            var best: (Int, CGFloat)?
            for (id, r) in dict where hit(r.node, p) {
                if best == nil || r.node.zPosition > best!.1 { best = (id, r.node.zPosition) }
            }
            return best?.0
        }
        if let id = topmost(animalNodes) { return .animal(id) }
        if let id = topmost(guestNodes) { return .guest(id) }
        if let id = topmost(staffNodes) { return .staff(id) }
        var best: (Int, CGFloat)?
        for (id, r) in objectNodes where hit(r.node, p) {
            if best == nil || r.node.zPosition > best!.1 { best = (id, r.node.zPosition) }
        }
        if let b = best { return .object(b.0) }
        return nil
    }

    /// Generous hit box: the sprite frame, grown a little for tiny characters.
    private func hit(_ n: SKSpriteNode, _ p: CGPoint) -> Bool {
        var f = n.frame
        let grow = max(0, 14 - min(f.width, f.height)) / 2
        f = f.insetBy(dx: -grow, dy: -grow)
        return f.contains(p)
    }

    // MARK: Selection highlight

    func updateSelection(_ sel: EntityRef?, world: GameWorld) {
        ring.isHidden = true
        var shapeNeeded = false
        switch sel {
        case .animal(let id): showRing(animalNodes[id]?.node, minWidth: 26)
        case .guest(let id): showRing(guestNodes[id]?.node, minWidth: 18)
        case .staff(let id): showRing(staffNodes[id]?.node, minWidth: 18)
        case .object(let id): showRing(objectNodes[id]?.node, minWidth: 34, maxWidth: 70)
        case .fence, .enclosure, .tile: shapeNeeded = true
        case nil: break
        }
        selectionShape.isHidden = !shapeNeeded
        guard shapeNeeded, let sel else { selectionShapeFor = nil; return }
        let rev = world.enclosureRevision &* 31 &+ world.fenceRevision
        if selectionShapeFor == sel && selectionShapeRevision == rev { return }
        selectionShapeFor = sel
        selectionShapeRevision = rev
        let path = CGMutablePath()
        switch sel {
        case .fence(let e):
            let (a, b) = e.endpoints
            path.move(to: a.screen)
            path.addLine(to: b.screen)
            selectionShape.zPosition = Depth.z(Depth.fence(e), bias: -0.05)
        case .enclosure(let id):
            if let enc = world.enclosures[id] {
                for t in enc.tiles {
                    let x = Double(t.x), y = Double(t.y)
                    if !enc.tiles.contains(TilePos(t.x, t.y - 1)) { path.move(to: Vec2(x, y).screen); path.addLine(to: Vec2(x + 1, y).screen) }
                    if !enc.tiles.contains(TilePos(t.x + 1, t.y)) { path.move(to: Vec2(x + 1, y).screen); path.addLine(to: Vec2(x + 1, y + 1).screen) }
                    if !enc.tiles.contains(TilePos(t.x, t.y + 1)) { path.move(to: Vec2(x, y + 1).screen); path.addLine(to: Vec2(x + 1, y + 1).screen) }
                    if !enc.tiles.contains(TilePos(t.x - 1, t.y)) { path.move(to: Vec2(x, y).screen); path.addLine(to: Vec2(x, y + 1).screen) }
                }
            }
            selectionShape.zPosition = ZBand.groundOverlay + 2
        case .tile(let t):
            path.addPath(tileDiamond(t))
            selectionShape.zPosition = ZBand.groundOverlay + 2
        default: break
        }
        selectionShape.path = path
    }

    private func showRing(_ n: SKSpriteNode?, minWidth: CGFloat, maxWidth: CGFloat = 80) {
        guard let n else { return }
        let w = min(maxWidth, max(minWidth, n.size.width * 0.85))
        ring.size = CGSize(width: w, height: w * 0.5)
        ring.position = n.position
        ring.zPosition = n.zPosition - 0.05
        ring.alpha = 0.75 + 0.2 * CGFloat(sin(time * 4))
        ring.isHidden = false
    }
}

func tileDiamond(_ t: TilePos) -> CGPath {
    let x = Double(t.x), y = Double(t.y)
    let p = CGMutablePath()
    p.addLines(between: [Vec2(x, y).screen, Vec2(x + 1, y).screen, Vec2(x + 1, y + 1).screen, Vec2(x, y + 1).screen])
    p.closeSubpath()
    return p
}
