import Foundation
import WildCore

/// Per-staff working memory (not saved; recreated lazily after loading).
final class StaffBrain {
    var target: TilePos?
    var needsPath = false
    var evalTimer: Double
    var idleTimer: Double = 0
    var lastRepath: Double = -1000
    var lastPreemptCheck: Double = -1000
    /// Tasks this worker couldn't reach -> game-second when it may retry.
    var unreachable: [StaffTask: Double] = [:]

    init(evalTimer: Double) { self.evalTimer = evalTimer }
}

/// Keepers (feed, clean dung, recapture) and maintenance workers (repair fences, empty trash cans,
/// clean restrooms, pick up litter). Each worker takes the nearest highest-priority unclaimed task.
public final class StaffSystem: GameSystem {
    static let walkSpeed = 1.6
    static let feedThreshold = 0.4
    static let fenceRepairThreshold = 0.6
    static let dirtyThreshold = 0.5
    static let unreachableRetry = 30.0
    static let maxPathNodes = 5000

    /// Pathfinding searches allowed per tick across all staff.
    public var maxPathSearchesPerTick = 6
    var rng: SeededRandom
    var brains: [Int: StaffBrain] = [:]
    var now: Double = 0
    private weak var lastWorld: GameWorld?

    public init(seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        rng = SeededRandom(seed: seed)
    }

    // MARK: Task facts

    static func priority(_ task: StaffTask, _ world: GameWorld) -> Int {
        switch task {
        case .recapture: return 3
        case .repairFence(let e): return (world.fence(at: e)?.isBroken ?? false) ? 3 : 2
        case .feed, .emptyTrash, .cleanRestroom: return 2
        case .cleanDung, .pickUpLitter: return 1
        case .wander: return 0
        }
    }

    /// Seconds of work once the worker has arrived.
    static func workDuration(_ task: StaffTask) -> Double {
        switch task {
        case .feed: return 3
        case .cleanDung: return 1.5
        case .repairFence: return 3
        case .emptyTrash: return 2
        case .cleanRestroom: return 3
        case .pickUpLitter: return 1
        case .recapture, .wander: return 0
        }
    }

    // MARK: Update

    public func update(world: GameWorld, ctx: TickContext) {
        if lastWorld !== world {
            lastWorld = world
            brains.removeAll()
        }
        now += ctx.dt
        var claimed = Set<StaffTask>()
        for s in world.staff.values { if let t = s.task, t != .wander { claimed.insert(t) } }
        var searches = 0

        for id in world.staff.keys.sorted() {
            guard let s = world.staff[id] else { continue }
            let b = brain(for: s)

            if let t = s.task, !isValid(t, s, world) { finish(s, b, &claimed) }

            if s.task == nil || s.task == .wander {
                b.evalTimer -= ctx.dt
                if b.evalTimer <= 0 {
                    b.evalTimer = 0.6 + Double.random(in: 0..<0.6, using: &rng)
                    if !assignBestTask(s, b, world, &claimed, minPriority: 1), s.task == nil {
                        startWander(s, b, world)
                    }
                }
            } else if let t = s.task, Self.priority(t, world) < 3, now - b.lastPreemptCheck > 2 {
                // Emergencies (escapes, broken fences) pre-empt routine work.
                b.lastPreemptCheck = now
                let old = t
                claimed.remove(old)
                if !assignBestTask(s, b, world, &claimed, minPriority: 3) { claimed.insert(old) }
            }

            // Recapture: follow the moving animal.
            if case .recapture(let aid) = s.task, let a = world.animals[aid], !b.needsPath,
               a.pos.tile != b.target, now - b.lastRepath > 1 {
                b.target = a.pos.tile
                b.needsPath = true
            }

            if b.needsPath {
                guard searches < maxPathSearchesPerTick else { continue }
                searches += 1
                planPath(s, b, world, &claimed)
            }
            advance(s, b, world, ctx.dt, &claimed)
        }
        if brains.count > world.staff.count {
            brains = brains.filter { world.staff[$0.key] != nil }
        }
    }

    func brain(for s: Staff) -> StaffBrain {
        if let b = brains[s.id] { return b }
        let b = StaffBrain(evalTimer: Double.random(in: 0..<0.5, using: &rng))
        if s.task != nil {
            // Loaded from a save: re-derive the destination.
            b.needsPath = true
        }
        brains[s.id] = b
        return b
    }

    // MARK: Task selection

    private struct Candidate {
        var task: StaffTask
        var priority: Int
        var point: Vec2
    }

    private func allowed(_ s: Staff, enclosureId: Int?) -> Bool {
        if s.assignedEnclosures.isEmpty { return true }
        guard let eid = enclosureId else { return true }
        return s.assignedEnclosures.contains(eid)
    }

    private func candidates(for s: Staff, _ world: GameWorld, minPriority: Int) -> [Candidate] {
        var out: [Candidate] = []
        switch s.role {
        case .keeper:
            for a in world.animals.values where a.state == .escaped && allowed(s, enclosureId: a.enclosureId) {
                out.append(Candidate(task: .recapture(animalId: a.id), priority: 3, point: a.pos))
            }
            guard minPriority <= 2 else { break }
            for e in world.enclosures.values where (world.lowestFeeder(in: e)?.level ?? 1) < Self.feedThreshold
                && allowed(s, enclosureId: e.id) {
                guard let p = feederSpot(e, s.pos, world) else { continue }  // no feeder, nothing to refill
                out.append(Candidate(task: .feed(enclosureId: e.id), priority: 2, point: p.center))
            }
            guard minPriority <= 1 else { break }
            for l in world.litter.values where l.kind == .dung {
                guard allowed(s, enclosureId: world.enclosure(at: l.pos.tile)?.id) else { continue }
                out.append(Candidate(task: .cleanDung(litterId: l.id), priority: 1, point: l.pos))
            }
        case .maintenance:
            for (e, f) in world.fences where f.health < Self.fenceRepairThreshold {
                let p = f.isBroken ? 3 : 2
                if p >= minPriority { out.append(Candidate(task: .repairFence(e), priority: p, point: e.midpoint)) }
            }
            guard minPriority <= 2 else { break }
            for o in world.objects.values where o.dirtiness > Self.dirtyThreshold {
                switch o.def?.category {
                case .trashCan: out.append(Candidate(task: .emptyTrash(objectId: o.id), priority: 2, point: o.origin.center))
                case .restroom: out.append(Candidate(task: .cleanRestroom(objectId: o.id), priority: 2, point: o.origin.center))
                default: break
                }
            }
            guard minPriority <= 1 else { break }
            for l in world.litter.values where l.kind == .trash {
                out.append(Candidate(task: .pickUpLitter(litterId: l.id), priority: 1, point: l.pos))
            }
        }
        return out
    }

    /// Takes the nearest highest-priority unclaimed task. Returns true if one was assigned.
    @discardableResult
    private func assignBestTask(_ s: Staff, _ b: StaffBrain, _ world: GameWorld, _ claimed: inout Set<StaffTask>,
                                minPriority: Int) -> Bool {
        var list = candidates(for: s, world, minPriority: minPriority).filter { c in
            !claimed.contains(c.task) && (b.unreachable[c.task].map { now >= $0 } ?? true)
        }
        guard !list.isEmpty else { return false }
        let here = s.pos
        list.sort { a, c in
            if a.priority != c.priority { return a.priority > c.priority }
            let da = a.point.distance(to: here), dc = c.point.distance(to: here)
            if da != dc { return da < dc }
            return "\(a.task)" < "\(c.task)"
        }
        for c in list.prefix(4) {
            guard let tile = destination(for: c.task, s, world) else {
                b.unreachable[c.task] = now + Self.unreachableRetry
                continue
            }
            if let old = s.task, old != .wander { claimed.remove(old) }
            s.task = c.task
            claimed.insert(c.task)
            s.taskProgress = 0
            s.isWorking = false
            s.path = []
            b.target = tile
            b.needsPath = true
            b.lastRepath = now
            return true
        }
        return false
    }

    private func walkable(_ t: TilePos, _ world: GameWorld) -> Bool {
        // Same rule as world.staffCanStep, independent of where we come from.
        world.staffCanStep(from: t, to: t)
    }

    private func nearestStandable(in tiles: Set<TilePos>, to p: Vec2, _ world: GameWorld) -> TilePos? {
        var best: (TilePos, Double)?
        for t in tiles where walkable(t, world) {
            let d = t.center.distance(to: p)
            if best == nil || d < best!.1 || (d == best!.1 && (t.y, t.x) < (best!.0.y, best!.0.x)) { best = (t, d) }
        }
        return best?.0
    }

    /// Where a keeper stands to refill an enclosure's feeders: beside the feeder nearest to them.
    private func feederSpot(_ e: Enclosure, _ from: Vec2, _ world: GameWorld) -> TilePos? {
        var spots = Set<TilePos>()
        for t in e.tiles where world.object(at: t)?.def?.category == .feeder {
            for n in t.neighbors4 where e.tiles.contains(n) && walkable(n, world) { spots.insert(n) }
        }
        return nearestStandable(in: spots, to: from, world)
    }

    private func nearestWalkable(_ tiles: [TilePos], to p: Vec2, _ world: GameWorld) -> TilePos? {
        tiles.filter { world.inBounds($0) && walkable($0, world) }
            .min { $0.center.distance(to: p) < $1.center.distance(to: p) }
    }

    /// Tile the worker should stand on to do the task.
    private func destination(for task: StaffTask, _ s: Staff, _ world: GameWorld) -> TilePos? {
        switch task {
        case .feed(let eid):
            guard let e = world.enclosures[eid] else { return nil }
            return feederSpot(e, s.pos, world)
        case .cleanDung(let lid), .pickUpLitter(let lid):
            guard let l = world.litter[lid] else { return nil }
            let t = l.pos.tile
            return walkable(t, world) ? t : nearestWalkable(t.neighbors4, to: s.pos, world)
        case .repairFence(let e):
            let (a, c) = e.tiles
            return nearestWalkable([a, c], to: s.pos, world)
        case .emptyTrash(let oid), .cleanRestroom(let oid):
            guard let o = world.objects[oid] else { return nil }
            if walkable(o.origin, world) { return o.origin }
            // Prefer standing on the path in front of the building.
            let around = o.origin.neighbors4
            return nearestWalkable(around.filter { world.isPath($0) }, to: s.pos, world)
                ?? nearestWalkable(around, to: s.pos, world)
        case .recapture(let aid):
            return world.animals[aid]?.pos.tile
        case .wander:
            return nil
        }
    }

    private func isValid(_ task: StaffTask, _ s: Staff, _ world: GameWorld) -> Bool {
        switch task {
        case .feed(let eid): return world.enclosures[eid] != nil && allowed(s, enclosureId: eid)
        case .cleanDung(let lid), .pickUpLitter(let lid): return world.litter[lid] != nil
        case .repairFence(let e): return (world.fence(at: e)?.health ?? 1) < 1
        case .emptyTrash(let oid), .cleanRestroom(let oid): return world.objects[oid] != nil
        case .recapture(let aid): return world.animals[aid]?.state == .escaped
        case .wander: return true
        }
    }

    // MARK: Idle wandering

    private func startWander(_ s: Staff, _ b: StaffBrain, _ world: GameWorld) {
        let here = s.pos.tile
        var pick: TilePos?
        for attempt in 0..<16 {
            let r = attempt < 12 ? 6 : 3
            let t = TilePos(here.x + Int.random(in: -r...r, using: &rng), here.y + Int.random(in: -r...r, using: &rng))
            guard world.inBounds(t), walkable(t, world) else { continue }
            if attempt >= 12 || world.isPath(t) || t.neighbors4.contains(where: { world.isPath($0) }) {
                pick = t
                break
            }
        }
        s.task = .wander
        s.isWorking = false
        s.taskProgress = 0
        b.idleTimer = 2 + Double.random(in: 0..<2, using: &rng)
        if let t = pick, t != here {
            b.target = t
            b.needsPath = true
        } else {
            b.target = nil
            b.needsPath = false
        }
    }

    // MARK: Movement & work

    private func planPath(_ s: Staff, _ b: StaffBrain, _ world: GameWorld, _ claimed: inout Set<StaffTask>) {
        b.needsPath = false
        b.lastRepath = now
        if b.target == nil, let t = s.task { b.target = destination(for: t, s, world) }
        guard let target = b.target else {
            if let t = s.task, t != .wander { b.unreachable[t] = now + Self.unreachableRetry }
            finish(s, b, &claimed)
            return
        }
        let start = s.pos.tile
        if let p = Pathfinder.findPath(from: start, to: target, maxNodes: Self.maxPathNodes,
                                       canStep: world.staffCanStep) {
            s.path = p
        } else {
            s.path = []
            if let t = s.task, t != .wander { b.unreachable[t] = now + Self.unreachableRetry }
            finish(s, b, &claimed)
        }
    }

    private func advance(_ s: Staff, _ b: StaffBrain, _ world: GameWorld, _ dt: Double, _ claimed: inout Set<StaffTask>) {
        if !s.path.isEmpty && !b.needsPath {
            let r = PathFollower.step(pos: s.pos, path: s.path, speed: Self.walkSpeed, dt: dt, facing: s.facing)
            s.pos = r.pos
            s.path = r.path
            s.facing = r.facing
            s.isWorking = false
            return
        }
        guard !b.needsPath, let task = s.task else {
            if s.task == nil { s.isWorking = false }
            return
        }
        switch task {
        case .wander:
            s.isWorking = false
            b.idleTimer -= dt
            if b.idleTimer <= 0 { s.task = nil; b.evalTimer = 0 }
        case .recapture(let aid):
            guard let a = world.animals[aid], a.state == .escaped else { finish(s, b, &claimed); return }
            let delta = a.pos - s.pos
            let d = delta.length
            s.facing = Facing.from(delta: delta, current: s.facing)
            if d > 0.4 && d < 1.6 {
                // Close the final gap directly (WildAnimals recaptures within 0.8 tiles).
                s.pos = s.pos + delta.normalized * min(d - 0.3, Self.walkSpeed * dt)
            } else if d >= 1.6, now - b.lastRepath > 0.5 {
                b.target = a.pos.tile
                b.needsPath = true
            }
            s.isWorking = d < 1
        default:
            s.isWorking = true
            if let p = workPoint(task, world) { s.facing = Facing.from(delta: p - s.pos, current: s.facing) }
            s.taskProgress += dt
            if s.taskProgress >= Self.workDuration(task) {
                complete(task, world)
                finish(s, b, &claimed)
            }
        }
    }

    private func workPoint(_ task: StaffTask, _ world: GameWorld) -> Vec2? {
        switch task {
        case .cleanDung(let id), .pickUpLitter(let id): return world.litter[id]?.pos
        case .repairFence(let e): return e.midpoint
        case .emptyTrash(let id), .cleanRestroom(let id): return world.objects[id]?.origin.center
        default: return nil
        }
    }

    private func complete(_ task: StaffTask, _ world: GameWorld) {
        switch task {
        case .feed(let eid): world.enclosures[eid]?.food = 1
        case .cleanDung(let lid), .pickUpLitter(let lid):
            // Scoop up everything of the same kind within reach, not just the one target.
            if let target = world.litter[lid] {
                for l in world.litter.values where l.kind == target.kind && l.pos.distance(to: target.pos) <= 1.6 {
                    world.litter[l.id] = nil
                }
            }
            world.litter[lid] = nil
        case .repairFence(let e): world.setFenceHealth(1, at: e)
        case .emptyTrash(let oid), .cleanRestroom(let oid): world.objects[oid]?.dirtiness = 0
        case .recapture, .wander: break
        }
    }

    private func finish(_ s: Staff, _ b: StaffBrain, _ claimed: inout Set<StaffTask>) {
        if let t = s.task, t != .wander { claimed.remove(t) }
        s.task = nil
        s.isWorking = false
        s.taskProgress = 0
        s.path = []
        b.target = nil
        b.needsPath = false
        b.evalTimer = 0
    }
}
