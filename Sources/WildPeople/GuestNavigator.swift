import Foundation
import WildCore

/// Distance-to-goal map over the guest path network (BFS from a set of target tiles).
/// Any number of guests can walk "downhill" on one field, so guest movement costs O(1) per step.
final class FlowField {
    let width: Int
    let height: Int
    private(set) var dist: [Int32]

    init(width: Int, height: Int, dist: [Int32]) {
        self.width = width
        self.height = height
        self.dist = dist
    }

    /// Steps to the nearest target, or -1 if the tile cannot reach one.
    func distance(_ p: TilePos) -> Int {
        guard p.x >= 0, p.y >= 0, p.x < width, p.y < height else { return -1 }
        return Int(dist[p.y * width + p.x])
    }
}

/// Caches flow fields per destination key ("exit", "enc:3", "cat:foodStand"…). All fields are dropped whenever
/// terrain, fences, objects or enclosures change. Building is capped per tick so big crowds stay cheap.
final class GuestNavigator {
    enum Lookup {
        case ready(FlowField)
        case pending   // build budget for this tick is used up; try again next tick
        case none      // no target tiles at all
    }

    private(set) var generation = 0
    private var signature: [Int] = []
    private var fields: [String: FlowField] = [:]
    private var budget = 0
    var maxBuildsPerTick = 4
    /// Total fields built (for tests and profiling).
    private(set) var buildCount = 0

    func reset() {
        fields.removeAll()
        signature = []
        generation += 1
    }

    func beginTick(world: GameWorld) {
        var viewSig = 0
        for e in world.enclosures.values {
            viewSig = viewSig &* 31 &+ e.id &* 7 &+ e.viewingTiles.count
            if let f = e.viewingTiles.first { viewSig = viewSig &+ f.x &* 131 &+ f.y }
        }
        let sig = [world.terrainRevision, world.fenceRevision, world.objectRevision, world.enclosureRevision,
                   viewSig, world.entranceTile.x, world.entranceTile.y]
        if sig != signature {
            signature = sig
            fields.removeAll()
            generation += 1
        }
        budget = maxBuildsPerTick
    }

    func field(_ key: String, world: GameWorld, targets: () -> [TilePos]) -> Lookup {
        if let f = fields[key] { return .ready(f) }
        guard budget > 0 else { return .pending }
        budget -= 1
        let t = targets()
        guard !t.isEmpty else { return .none }
        let f = Self.build(world: world, targets: t)
        fields[key] = f
        buildCount += 1
        return .ready(f)
    }

    /// Guests may walk on paths, plus the entrance tile itself (where they appear and vanish).
    static func guestCanStep(_ world: GameWorld, _ a: TilePos, _ b: TilePos) -> Bool {
        if world.guestCanStep(from: a, to: b) { return true }
        return b == world.entranceTile && world.inBounds(b) && !world.isBlocked(a, b)
    }

    static func build(world: GameWorld, targets: [TilePos]) -> FlowField {
        let w = world.width, h = world.height
        var dist = [Int32](repeating: -1, count: w * h)
        var queue: [TilePos] = []
        queue.reserveCapacity(256)
        for t in targets where world.inBounds(t) && dist[t.y * w + t.x] < 0 {
            dist[t.y * w + t.x] = 0
            queue.append(t)
        }
        var head = 0
        while head < queue.count {
            let cur = queue[head]
            head += 1
            let d = dist[cur.y * w + cur.x]
            for n in cur.neighbors4 where world.inBounds(n) && dist[n.y * w + n.x] < 0 {
                // Reverse search: n is a predecessor if a guest can step from n into cur.
                if guestCanStep(world, n, cur) {
                    dist[n.y * w + n.x] = d + 1
                    queue.append(n)
                }
            }
        }
        return FlowField(width: w, height: h, dist: dist)
    }
}
