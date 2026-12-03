import Foundation
import WildCore

/// What a guest is currently trying to do. Kept outside `Guest` because it's derived and rebuildable.
enum GuestPlan: Equatable {
    case none
    case see(enclosureId: Int)
    case visit(ObjectCategory)   // foodStand, drinkStand, giftShop, restroom, bench, trashCan
    case wander
    case leave

    var fieldKey: String? {
        switch self {
        case .see(let id): return "enc:\(id)"
        case .visit(let c): return "cat:\(c.rawValue)"
        case .leave: return "exit"
        case .none, .wander: return nil
        }
    }
}

/// Per-guest working memory (not saved; recreated lazily after loading).
final class GuestBrain {
    var speed: Double
    var offset: Vec2
    var tile: TilePos
    var prevTile: TilePos?
    var next: TilePos?
    var plan: GuestPlan = .none
    var field: FlowField?
    var fieldGen = -1
    var wanderSteps = 0
    /// Field key -> game-second when the guest may try it again.
    var unreachable: [String: Double] = [:]
    var days: Double = 0
    var minStayDays: Double
    var daysSinceFun: Double = 0
    var hurry = false
    var activityDuration: Double = 0
    var serviceObject: Int?
    var serviceCategory: ObjectCategory?
    var viewingEnclosure: Int?
    var checkTimer: Double
    var lastScare: Double = -1000
    var lastReplan: Double = -1000
    var boughtGift = false
    /// Carrying food or a drink to a seat to enjoy it there.
    var mealToSeat = false
    var trashSince: Double = 0
    var goneTime: Double = 0

    init(tile: TilePos, speed: Double, offset: Vec2, checkTimer: Double, minStayDays: Double) {
        self.tile = tile
        self.speed = speed
        self.offset = offset
        self.checkTimer = checkTimer
        self.minStayDays = minStayDays
    }
}

/// Guest arrival, needs, goals, movement, spending, litter and thoughts.
public final class GuestSystem: GameSystem {
    // MARK: Tuning
    static let walkSpeed = 0.8                 // tiles per game-second: an unhurried stroll
    static let hurryFactor = 1.7
    static let maxStayDays = 14.0
    static let removeDelay = 2.0               // seconds a `.gone` guest stays in `world.guests`
    static let trashCanRange = 6               // path steps
    static let unreachableRetry = 20.0         // seconds before retrying an unreachable destination
    static let scareRadius = 5.0
    static let fairAdmission = 25.0
    // Need decay per game day.
    static let hungerDecay = 0.10, thirstDecay = 0.13, bladderDecay = 0.11, energyDecay = 0.07

    public var spawningEnabled = true
    var rng: SeededRandom
    let nav = GuestNavigator()
    var brains: [Int: GuestBrain] = [:]
    var spawnAccumulator: Double = 0
    /// Game seconds since this system started (for timers).
    var now: Double = 0
    private weak var lastWorld: GameWorld?

    // Per-tick caches.
    var animalsByEnclosure: [Int: [Animal]] = [:]
    var escapedPositions: [Vec2] = []
    var exhibited: Set<String> = []
    var trashGrid: [TilePos: Int] = [:]
    private var trashGridTimer: Double = 0
    var objectsByCategory: [ObjectCategory: [PlacedObject]] = [:]
    private var objectRevisionSeen = -1
    var enclosureCentres: [Int: Vec2] = [:]
    private var enclosureRevisionSeen = -1

    public init(seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        rng = SeededRandom(seed: seed)
    }

    // MARK: Formulas

    /// Guests arriving per game day (GAME_DESIGN "Guests").
    public static func arrivalsPerDay(rating: Double, speciesCount: Int, admission: Double) -> Double {
        // Tuned so a one-species zoo just about pays its way; each new species brings noticeably more guests.
        let base = 18 * (0.4 + max(0, rating) / 100)
        let variety = min(1.5, 0.2 + 0.15 * Double(speciesCount))
        var price = 1.0
        if admission > 25 { price = max(0.3, 1 - 0.7 * (admission - 25) / 35) }
        return base * variety * price
    }

    public static func maxGuests(rating: Double) -> Int { 100 + Int(4 * max(0, rating)) }

    // MARK: Update

    public func update(world: GameWorld, ctx: TickContext) {
        if lastWorld !== world {
            lastWorld = world
            brains.removeAll()
            nav.reset()
            spawnAccumulator = 0
            objectRevisionSeen = -1
            enclosureRevisionSeen = -1
        }
        now += ctx.dt
        nav.beginTick(world: world)
        refreshCaches(world, ctx)

        var active = 0
        for g in world.guests.values where g.state != .gone { active += 1 }
        if spawningEnabled { spawn(world, ctx, active: active) }

        var removals: [Int] = []
        for id in world.guests.keys.sorted() {
            guard let g = world.guests[id] else { continue }
            if updateGuest(g, world, ctx) { removals.append(id) }
        }
        for id in removals {
            world.guests[id] = nil
            brains[id] = nil
        }
        if brains.count > world.guests.count + 16 {
            brains = brains.filter { world.guests[$0.key] != nil }
        }
    }

    private func refreshCaches(_ world: GameWorld, _ ctx: TickContext) {
        animalsByEnclosure.removeAll(keepingCapacity: true)
        escapedPositions.removeAll(keepingCapacity: true)
        exhibited.removeAll(keepingCapacity: true)
        for a in world.animals.values {
            if a.state == .escaped {
                escapedPositions.append(a.pos)
            } else if let eid = a.enclosureId {
                animalsByEnclosure[eid, default: []].append(a)
                exhibited.insert(a.speciesId)
            }
        }
        trashGridTimer -= ctx.dt
        if trashGridTimer <= 0 {
            trashGridTimer = 0.5
            trashGrid.removeAll(keepingCapacity: true)
            for l in world.litter.values where l.kind == .trash { trashGrid[l.pos.tile, default: 0] += 1 }
        }
        if world.objectRevision != objectRevisionSeen {
            objectRevisionSeen = world.objectRevision
            objectsByCategory = Dictionary(grouping: world.objects.values.filter { $0.def != nil }) { $0.def!.category }
        }
        if world.enclosureRevision != enclosureRevisionSeen {
            enclosureRevisionSeen = world.enclosureRevision
            enclosureCentres = [:]
            for e in world.enclosures.values where !e.tiles.isEmpty {
                var sx = 0.0, sy = 0.0
                for t in e.tiles { sx += Double(t.x) + 0.5; sy += Double(t.y) + 0.5 }
                enclosureCentres[e.id] = Vec2(sx / Double(e.tiles.count), sy / Double(e.tiles.count))
            }
        }
    }

    /// Guest needs, visit length and arrivals are tuned in "guest days" of 12 real seconds, independent of
    /// the calendar's day length, so visits keep the same real-time pacing however long a game day is.
    static let guestSecondsPerDay: Double = 12
    static func guestDays(_ ctx: TickContext) -> Double { ctx.dt / guestSecondsPerDay }

    // MARK: Spawning

    private func spawn(_ world: GameWorld, _ ctx: TickContext, active: Int) {
        let rate = Self.arrivalsPerDay(rating: world.zooRating, speciesCount: exhibited.count,
                                       admission: world.finance.admissionPrice)
        spawnAccumulator += rate * Self.guestDays(ctx)
        var count = active
        let cap = Self.maxGuests(rating: world.zooRating)
        while spawnAccumulator >= 1 {
            guard count < cap else { spawnAccumulator = min(spawnAccumulator, 1); return }
            spawnAccumulator -= 1
            if spawnGuest(world) != nil { count += 1 }
        }
    }

    /// Creates a guest at the entrance and charges admission. Returns nil if they can't afford it.
    @discardableResult
    func spawnGuest(_ world: GameWorld) -> Guest? {
        let cash = Double(Int.random(in: 20...80, using: &rng))
        let price = max(0, world.finance.admissionPrice)
        guard cash >= price else { return nil }
        let g = Guest(id: world.makeId(), name: Names.person(&rng), look: Int.random(in: 0..<8, using: &rng),
                      pos: world.entranceTile.center, cash: cash - price)
        g.hunger = rand(0.5, 0.95)
        g.thirst = rand(0.5, 0.95)
        g.bladder = rand(0.7, 1)
        g.energy = rand(0.85, 1)
        g.happiness = rand(0.65, 0.8)
        if price > 0 { world.finance.record(.admissions, price) }
        world.totalVisitors += 1
        if price > Self.fairAdmission {
            g.happiness -= min(0.3, 0.2 * (price / Self.fairAdmission - 1))
            think(g, "That was expensive")
        }
        world.guests[g.id] = g
        let b = brain(for: g, world)
        g.pos = world.entranceTile.center + b.offset
        return g
    }

    func brain(for g: Guest, _ world: GameWorld) -> GuestBrain {
        if let b = brains[g.id] { return b }
        let b = GuestBrain(tile: g.pos.tile,
                           speed: Self.walkSpeed * rand(0.85, 1.15),
                           offset: Vec2(rand(-0.2, 0.2), rand(-0.2, 0.2)),
                           checkTimer: rand(0, 1),
                           minStayDays: rand(1.5, 3))
        if g.state == .leaving { b.plan = .leave }
        brains[g.id] = b
        return b
    }

    // MARK: Per guest

    /// Returns true when the guest should be removed from the world.
    private func updateGuest(_ g: Guest, _ world: GameWorld, _ ctx: TickContext) -> Bool {
        let b = brain(for: g, world)
        g.stateTime += ctx.dt
        if g.state == .gone {
            b.goneTime += ctx.dt
            return b.goneTime >= Self.removeDelay
        }
        let gd = Self.guestDays(ctx)
        b.days += gd
        b.daysSinceFun += gd
        g.minutesInZoo += ctx.dt / 60
        g.hunger = max(0, g.hunger - Self.hungerDecay * gd)
        g.thirst = max(0, g.thirst - Self.thirstDecay * gd)
        g.bladder = max(0, g.bladder - Self.bladderDecay * gd)
        if g.state != .resting { g.energy = max(0, g.energy - Self.energyDecay * gd) }

        b.checkTimer -= ctx.dt
        if b.checkTimer <= 0 {
            b.checkTimer += 1
            periodicCheck(g, b, world, periodDays: 1 / Self.guestSecondsPerDay)
        }
        if g.carryingTrash && now - b.trashSince > 12 && b.plan != .visit(.trashCan) {
            dropTrash(g, b, world)
        }

        switch g.state {
        case .entering:
            chooseGoal(g, b, world)
        case .walking, .leaving:
            walk(g, b, world, dt: ctx.dt)
        case .viewing:
            if g.stateTime >= b.activityDuration {
                finishViewing(g, b, world)
                chooseGoal(g, b, world)
            }
        case .buying:
            if g.stateTime >= 1 { finishBuying(g, b, world) }
        case .eating:
            if g.stateTime >= b.activityDuration {
                g.carryingTrash = true
                b.trashSince = now
                chooseGoal(g, b, world)
            }
        case .resting:
            let seat = b.serviceObject.flatMap { world.objects[$0]?.def }
            g.energy = min(1, g.energy + 0.1 * (seat?.restRate ?? 1) * ctx.dt)
            let eatingHere = b.mealToSeat
            if g.stateTime >= b.activityDuration || (!eatingHere && g.energy >= 1) {
                g.happiness = min(1, g.happiness + 0.03)
                if eatingHere {
                    b.mealToSeat = false
                    g.happiness = min(1, g.happiness + (seat?.isTable == true ? 0.06 : 0.03))
                    think(g, seat?.isTable == true ? "What a lovely spot for a meal" : "It's nice to sit down and eat")
                    g.carryingTrash = true
                    b.trashSince = now
                }
                chooseGoal(g, b, world)
            }
        case .usingRestroom:
            if g.stateTime >= b.activityDuration { finishRestroom(g, b, world) }
        case .gone:
            break
        }
        g.happiness = max(0, min(1, g.happiness))
        return false
    }

    private func setState(_ g: Guest, _ s: GuestState) {
        if g.state != s {
            g.state = s
            g.stateTime = 0
        }
    }

    private func periodicCheck(_ g: Guest, _ b: GuestBrain, _ world: GameWorld, periodDays: Double) {
        // Escaped animals nearby: fright, then hurry out.
        if !escapedPositions.isEmpty, now - b.lastScare > 10,
           escapedPositions.contains(where: { $0.distance(to: g.pos) <= Self.scareRadius }) {
            b.lastScare = now
            g.happiness -= 0.25
            think(g, "Help! An animal got out!")
            b.hurry = true
            startLeaving(g, b, world, thought: nil)
        }
        // Litter around the guest.
        var litterCount = 0
        for dy in -2...2 {
            for dx in -2...2 { litterCount += trashGrid[TilePos(b.tile.x + dx, b.tile.y + dy)] ?? 0 }
        }
        if litterCount > 0 {
            g.happiness -= 0.06 * Double(min(litterCount, 6)) * periodDays
            if litterCount >= 3 { think(g, "This path is so dirty") }
        }
        // Unmet needs.
        var unmet = 0
        if g.hunger < 0.15 { unmet += 1; think(g, "I'm hungry") }
        if g.thirst < 0.15 { unmet += 1; think(g, "I'm so thirsty") }
        if g.bladder < 0.15 { unmet += 1; think(g, "I really need a restroom") }
        if g.energy < 0.2 { unmet += 1; think(g, "My feet hurt") }
        g.happiness -= 0.12 * Double(unmet) * periodDays
        // Long walks with nothing to see.
        if b.daysSinceFun > 2.5 {
            g.happiness -= 0.08 * periodDays
            think(g, "There's not much to see here")
        }
    }

    // MARK: Goals

    static func money(_ v: Double) -> String {
        v == v.rounded() ? "$\(Int(v))" : String(format: "$%.2f", v)
    }

    private func chooseGoal(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        // Plans changed before reaching a seat: they finished the snack on the way.
        if b.mealToSeat { b.mealToSeat = false; g.carryingTrash = true; b.trashSince = now }
        b.field = nil
        b.fieldGen = -1
        b.lastReplan = now
        if b.plan == .leave {
            setState(g, .leaving)
            return
        }
        if let reason = leaveReason(g, b, world) {
            startLeaving(g, b, world, thought: reason)
            return
        }
        if g.state == .entering { setState(g, .walking) }

        // Urgent needs, most desperate first.
        var needs: [(Double, ObjectCategory)] = []
        if g.bladder < 0.3 { needs.append((g.bladder, .restroom)) }
        if g.thirst < 0.35 { needs.append((g.thirst, .drinkStand)) }
        if g.hunger < 0.35 { needs.append((g.hunger, .foodStand)) }
        if g.energy < 0.3 { needs.append((g.energy, .bench)) }
        needs.sort { $0.0 < $1.0 }
        for (_, cat) in needs where canVisit(cat, g, b) {
            setPlan(g, b, .visit(cat), world)
            return
        }
        for (_, cat) in needs { think(g, Self.missingThought(cat, broke: !canAfford(cat, g))) }

        // Animals not seen yet, nearest enclosure first.
        if let e = nearestUnseenEnclosure(g, b) {
            setPlan(g, b, .see(enclosureId: e), world)
            return
        }
        // Treats and souvenirs: guests buy on a whim more often when prices are kind.
        if g.hunger < 0.6, rand() < 0.3 * priceAppeal(.foodStand), canVisit(.foodStand, g, b) {
            setPlan(g, b, .visit(.foodStand), world); return
        }
        if g.thirst < 0.6, rand() < 0.3 * priceAppeal(.drinkStand), canVisit(.drinkStand, g, b) {
            setPlan(g, b, .visit(.drinkStand), world); return
        }
        if !b.boughtGift, g.happiness > 0.6, g.cash > 20, rand() < 0.2 * priceAppeal(.giftShop), canVisit(.giftShop, g, b) {
            setPlan(g, b, .visit(.giftShop), world); return
        }
        // Revisit a favourite, or stroll.
        if rand() < 0.35 {
            let options = animalsByEnclosure.keys.filter { world.enclosures[$0] != nil && !isUnreachable("enc:\($0)", b) }.sorted()
            if let e = options.randomElement(using: &rng) {
                setPlan(g, b, .see(enclosureId: e), world)
                return
            }
        }
        setPlan(g, b, .wander, world)
        b.wanderSteps = Int.random(in: 5...12, using: &rng)
    }

    private func leaveReason(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) -> String? {
        if g.happiness < 0.15 { return "I'm not having fun. Time to go home" }
        if g.energy < 0.1 { return "I'm worn out" }
        if b.days > Self.maxStayDays { return "What a long day! Time to go home" }
        if g.cash < 2 && (g.hunger < 0.3 || g.thirst < 0.3) { return "I've run out of money" }
        if b.days > b.minStayDays {
            if exhibited.isEmpty { return "There's nothing to see here" }
            if nearestUnseenEnclosure(g, b) == nil {
                return g.happiness > 0.6 ? "What a great day at the zoo!" : "I think I've seen everything"
            }
        }
        return nil
    }

    private func startLeaving(_ g: Guest, _ b: GuestBrain, _ world: GameWorld, thought: String?) {
        if let t = thought { think(g, t) }
        b.plan = .leave
        b.field = nil
        b.fieldGen = -1
        g.goal = .tile(world.entranceTile)
        if g.state != .gone { setState(g, .leaving) }
    }

    private func setPlan(_ g: Guest, _ b: GuestBrain, _ plan: GuestPlan, _ world: GameWorld) {
        b.plan = plan
        b.field = nil
        b.fieldGen = -1
        switch plan {
        case .see(let id): g.goal = .enclosure(id)
        case .visit(let cat):
            let near = objectsByCategory[cat]?.min { $0.origin.center.distance(to: g.pos) < $1.origin.center.distance(to: g.pos) }
            g.goal = near.map { .object($0.id) }
        case .leave: g.goal = .tile(world.entranceTile)
        case .wander, .none: g.goal = nil
        }
        setState(g, plan == .leave ? .leaving : .walking)
    }

    private func nearestUnseenEnclosure(_ g: Guest, _ b: GuestBrain) -> Int? {
        var best: (Int, Double)?
        for (eid, animals) in animalsByEnclosure {
            guard animals.contains(where: { !g.seenSpecies.contains($0.speciesId) }),
                  !isUnreachable("enc:\(eid)", b), let c = enclosureCentres[eid] else { continue }
            let d = c.distance(to: g.pos)
            if best == nil || d < best!.1 || (d == best!.1 && eid < best!.0) { best = (eid, d) }
        }
        return best?.0
    }

    private func canAfford(_ cat: ObjectCategory, _ g: Guest) -> Bool {
        guard let objs = objectsByCategory[cat], !objs.isEmpty else { return true }
        let cheapest = objs.map(\.price).min() ?? 0
        return cheapest <= g.cash
    }

    /// 1 at fair prices; up to 1.4 when the best deal is cheap, down to 0.15 when everything is overpriced.
    private func priceAppeal(_ cat: ObjectCategory) -> Double {
        guard let objs = objectsByCategory[cat], !objs.isEmpty else { return 1 }
        let best = objs.map { o -> Double in
            guard let fair = o.def?.fairPrice, fair > 0 else { return 1 }
            return o.price / fair
        }.min() ?? 1
        return max(0.15, min(1.4, 1.8 - 0.8 * best))
    }

    private func canVisit(_ cat: ObjectCategory, _ g: Guest, _ b: GuestBrain) -> Bool {
        guard let objs = objectsByCategory[cat], !objs.isEmpty else { return false }
        return canAfford(cat, g) && !isUnreachable("cat:\(cat.rawValue)", b)
    }

    static func missingThought(_ cat: ObjectCategory, broke: Bool) -> String {
        if broke { return "I can't afford anything here" }
        switch cat {
        case .restroom: return "I can't find a restroom"
        case .drinkStand: return "I'm thirsty, where are the drinks?"
        case .foodStand: return "I can't find anything to eat"
        case .bench: return "I wish there was somewhere to sit"
        default: return "I can't find what I'm looking for"
        }
    }

    private func isUnreachable(_ key: String, _ b: GuestBrain) -> Bool {
        guard let until = b.unreachable[key] else { return false }
        return now < until
    }

    private func markUnreachable(_ key: String, _ b: GuestBrain) {
        b.unreachable[key] = now + Self.unreachableRetry
    }

    // MARK: Movement

    private func walk(_ g: Guest, _ b: GuestBrain, _ world: GameWorld, dt: Double) {
        var budget = b.speed * (b.hurry ? Self.hurryFactor : 1) * dt
        var iterations = 0
        while budget > 1e-9, iterations < 4 {
            iterations += 1
            if b.next == nil {
                guard g.state == .walking || g.state == .leaving else { break }
                guard let n = decideNextStep(g, b, world) else { break }
                b.next = n
            }
            let target = b.next!.center + b.offset
            let delta = target - g.pos
            let d = delta.length
            g.facing = Facing.from(delta: delta, current: g.facing)
            if d <= budget {
                g.pos = target
                budget -= d
                b.prevTile = b.tile
                b.tile = b.next!
                b.next = nil
                onTileReached(g, b, world)
            } else {
                g.pos = g.pos + delta.normalized * budget
                budget = 0
            }
        }
        g.path = b.next.map { [$0] } ?? []
    }

    /// Picks the adjacent tile to move to, or handles arrival / failure and returns nil.
    private func decideNextStep(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) -> TilePos? {
        let canStep = { (n: TilePos) in GuestNavigator.guestCanStep(world, b.tile, n) }
        switch b.plan {
        case .none:
            chooseGoal(g, b, world)
            return nil
        case .wander:
            if b.wanderSteps <= 0 {
                chooseGoal(g, b, world)
                return nil
            }
            b.wanderSteps -= 1
            let options = b.tile.neighbors4.filter(canStep)
            if options.isEmpty {
                b.wanderSteps = 0
                if b.days > b.minStayDays { startLeaving(g, b, world, thought: "I'm stuck!") }
                return nil
            }
            let forward = options.filter { $0 != b.prevTile }
            return (forward.isEmpty ? options : forward).randomElement(using: &rng)
        case .see, .visit, .leave:
            let key = b.plan.fieldKey!
            if b.field == nil || b.fieldGen != nav.generation {
                switch nav.field(key, world: world, targets: { targets(for: b.plan, world) }) {
                case .pending:
                    return nil
                case .none:
                    return failPlan(g, b, key, world)
                case .ready(let f):
                    b.field = f
                    b.fieldGen = nav.generation
                }
            }
            let f = b.field!
            let d = f.distance(b.tile)
            if d == 0 {
                arrive(g, b, world)
                return nil
            }
            if d < 0 { return failPlan(g, b, key, world) }
            let options = b.tile.neighbors4.filter { n in
                let dn = f.distance(n)
                return dn >= 0 && dn < d && canStep(n)
            }
            if options.isEmpty { return failPlan(g, b, key, world) }
            return options.randomElement(using: &rng)
        }
    }

    private func failPlan(_ g: Guest, _ b: GuestBrain, _ key: String, _ world: GameWorld) -> TilePos? {
        markUnreachable(key, b)
        if b.plan == .leave {
            // No way out (path removed under them): quietly leave the zoo.
            setState(g, .gone)
            g.goal = nil
            g.path = []
            return nil
        }
        if case .visit(let cat) = b.plan { think(g, Self.missingThought(cat, broke: false)) }
        chooseGoal(g, b, world)
        return nil
    }

    private func targets(for plan: GuestPlan, _ world: GameWorld) -> [TilePos] {
        switch plan {
        case .leave:
            return [world.entranceTile]
        case .see(let id):
            guard let e = world.enclosures[id] else { return [] }
            if !e.viewingTiles.isEmpty { return e.viewingTiles.filter { world.isPath($0) } }
            // Fallback if viewing tiles weren't computed: any path tile beside the enclosure.
            var out = Set<TilePos>()
            for t in e.tiles { for n in t.neighbors4 where world.isPath(n) { out.insert(n) } }
            return Array(out)
        case .visit(let cat):
            let objs = objectsByCategory[cat] ?? []
            if cat.isPathFurniture { return objs.flatMap(\.tiles).filter { world.isPath($0) } }
            var out = Set<TilePos>()
            for o in objs {
                for t in o.tiles {
                    for n in t.neighbors4 where world.isPath(n) && !world.isBlocked(n, t) { out.insert(n) }
                }
            }
            return Array(out)
        case .none, .wander:
            return []
        }
    }

    private func onTileReached(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        if g.carryingTrash { handleTrash(g, b, world) }
        guard g.state == .walking, now - b.lastReplan > 3 else { return }
        // Drop low-priority plans when a need becomes urgent.
        switch b.plan {
        case .wander, .see:
            if g.bladder < 0.2 || g.thirst < 0.2 || g.hunger < 0.2 || g.energy < 0.2 { chooseGoal(g, b, world) }
        default:
            break
        }
    }

    // MARK: Arrival & activities

    private func arrive(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        switch b.plan {
        case .see(let id):
            guard let e = world.enclosures[id] else { chooseGoal(g, b, world); return }
            if let inside = b.tile.neighbors4.first(where: { e.tiles.contains($0) }) {
                g.facing = Facing.from(delta: inside.center - g.pos, current: g.facing)
            } else if let c = enclosureCentres[id] {
                g.facing = Facing.from(delta: c - g.pos, current: g.facing)
            }
            b.viewingEnclosure = id
            b.activityDuration = rand(4, 7)
            setState(g, .viewing)
        case .visit(let cat):
            guard let obj = serviceObject(at: b.tile, cat, world) else {
                markUnreachable("cat:\(cat.rawValue)", b)
                chooseGoal(g, b, world)
                return
            }
            g.goal = .object(obj.id)
            g.facing = Facing.from(delta: obj.origin.center - g.pos, current: g.facing)
            b.serviceObject = obj.id
            b.serviceCategory = cat
            switch cat {
            case .foodStand, .drinkStand, .giftShop:
                let price = obj.price
                let fair = obj.def?.fairPrice ?? price
                guard g.cash >= price else {
                    think(g, "I can't afford that")
                    markUnreachable("cat:\(cat.rawValue)", b)
                    chooseGoal(g, b, world)
                    return
                }
                // Far too expensive: they walk away (unless they're desperate).
                let desperate = (cat == .foodStand && g.hunger < 0.15) || (cat == .drinkStand && g.thirst < 0.15)
                if fair > 0, price > fair * 2, !desperate {
                    g.happiness -= 0.04
                    think(g, "\(Self.money(price)) for that? No thanks!")
                    markUnreachable("cat:\(cat.rawValue)", b)
                    chooseGoal(g, b, world)
                    return
                }
                if price > 0 {
                    g.cash -= price
                    world.finance.record(.concessions, price)
                    obj.salesThisMonth += 1
                    obj.revenueThisMonth += price
                }
                if fair > 0, price > fair {
                    g.happiness -= min(0.25, 0.15 * (price / fair - 1))
                    think(g, "That was expensive")
                } else if fair > 0, price <= fair * 0.7 {
                    g.happiness += price == 0 ? 0.04 : 0.02
                    think(g, price == 0 ? "Free treats? Wonderful!" : "What a bargain!")
                }
                setState(g, .buying)
            case .restroom:
                b.activityDuration = rand(2.5, 4)
                setState(g, .usingRestroom)
            case .bench:
                b.activityDuration = b.mealToSeat ? rand(5, 8) : rand(5, 8) / (obj.def?.restRate ?? 1)
                // Sit on the seat, facing the way the bench faces (rotations 0 and 3 face screen-left).
                g.pos = obj.origin.center
                g.facing = (obj.rotation == 0 || obj.rotation == 3) ? .left : .right
                setState(g, .resting)
            case .trashCan:
                handleTrash(g, b, world)
                chooseGoal(g, b, world)
            default:
                chooseGoal(g, b, world)
            }
        case .leave:
            setState(g, .gone)
            g.goal = nil
            g.path = []
            b.goneTime = 0
        case .wander, .none:
            chooseGoal(g, b, world)
        }
    }

    private func serviceObject(at tile: TilePos, _ cat: ObjectCategory, _ world: GameWorld) -> PlacedObject? {
        if cat.isPathFurniture {
            if let o = world.object(at: tile), o.def?.category == cat { return o }
            return nil
        }
        for n in tile.neighbors4 {
            if let o = world.object(at: n), o.def?.category == cat, !world.isBlocked(tile, n) { return o }
        }
        return nil
    }

    private func finishViewing(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        guard let eid = b.viewingEnclosure else { return }
        b.viewingEnclosure = nil
        let animals = animalsByEnclosure[eid] ?? []
        guard !animals.isEmpty else {
            g.happiness -= 0.02
            think(g, "I couldn't see any animals there")
            return
        }
        b.daysSinceFun = 0
        var donated = false
        let groups = Dictionary(grouping: animals, by: \.speciesId)
        for sid in groups.keys.sorted() {
            let list = groups[sid]!
            let pop = SpeciesCatalog.def(sid)?.popularity ?? 0.5
            let plural = Self.plural(sid)
            let avg = list.map(\.happiness).reduce(0, +) / Double(list.count)
            let firstTime = !g.seenSpecies.contains(sid)
            g.happiness += 0.22 * pop * (avg - 0.35) * (firstTime ? 1 : 0.35)
            g.seenSpecies.insert(sid)
            if avg >= 0.6 && firstTime { think(g, "I loved the \(plural)!") }
            if avg < 0.35 { think(g, "The \(plural) look unhappy") }
            if !donated, avg > 0.6, g.cash >= 1, rand() < 0.35 * avg * pop {
                donated = true
                let amount = min(g.cash.rounded(.down), Double(Int.random(in: 1...5, using: &rng)))
                g.cash -= amount
                world.finance.record(.donations, amount)
            }
        }
    }

    static func plural(_ speciesId: String) -> String {
        let name = (SpeciesCatalog.def(speciesId)?.name ?? speciesId).lowercased()
        return name.hasSuffix("s") ? name : name + "s"
    }

    private func finishBuying(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        switch b.serviceCategory {
        case .foodStand, .drinkStand:
            let d = b.serviceObject.flatMap { world.objects[$0]?.def }
            let food = b.serviceCategory == .foodStand
            if food { g.hunger = min(1, g.hunger + (d?.fill ?? 1)) } else {
                g.thirst = min(1, g.thirst + (d?.fill ?? 1))
                g.bladder = max(0, g.bladder - 0.15)
            }
            g.energy = min(1, g.energy + (d?.energyBoost ?? 0))
            g.happiness += d?.joy ?? 0.03
            if let d, d.energyBoost > 0 { think(g, "That coffee hit the spot") }
            if d?.id == "iceCreamCart" { think(g, "Mmm, ice cream!") }
            // Take it to a seat nearby if there is one; otherwise eat standing up.
            if hasSeatNear(g, world), canVisit(.bench, g, b) {
                b.mealToSeat = true
                setPlan(g, b, .visit(.bench), world)
            } else {
                if food, objectsByCategory[.bench]?.isEmpty != false, rand() < 0.25 { think(g, "I wish there was somewhere to sit and eat") }
                b.activityDuration = food ? rand(4, 6) : rand(2.5, 4)
                setState(g, .eating)
            }
        case .giftShop:
            b.boughtGift = true
            let d = b.serviceObject.flatMap { world.objects[$0]?.def }
            g.happiness += d?.joy ?? 0.06
            think(g, d?.id == "balloonCart" ? "I got a balloon!" : "I got a lovely souvenir")
            chooseGoal(g, b, world)
        default:
            chooseGoal(g, b, world)
        }
    }

    /// A seat within a short walk of where the guest is standing.
    private func hasSeatNear(_ g: Guest, _ world: GameWorld) -> Bool {
        let here = g.pos.tile
        return (objectsByCategory[.bench] ?? []).contains { $0.origin.manhattan(to: here) <= 7 }
    }

    private func finishRestroom(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        g.bladder = 1
        if let id = b.serviceObject, let o = world.objects[id] {
            if o.dirtiness > 0.7 {
                g.happiness -= 0.12
                think(g, "That restroom was filthy")
            } else {
                g.happiness += 0.02
            }
            o.dirtiness = min(1, o.dirtiness + 0.04)
        }
        chooseGoal(g, b, world)
    }

    // MARK: Trash

    private func handleTrash(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        guard g.carryingTrash else { return }
        if let o = world.object(at: b.tile), o.def?.category == .trashCan {
            if o.dirtiness >= 1 {
                think(g, "The trash can is overflowing")
                dropTrash(g, b, world)
            } else {
                o.dirtiness = min(1, o.dirtiness + 0.08)
                g.carryingTrash = false
            }
            if b.plan == .visit(.trashCan) { b.plan = .none }
            return
        }
        guard b.plan != .visit(.trashCan), g.state == .walking || g.state == .leaving || g.state == .eating else { return }
        guard objectsByCategory[.trashCan]?.isEmpty == false, !isUnreachable("cat:trashCan", b) else {
            dropTrash(g, b, world)
            return
        }
        switch nav.field("cat:trashCan", world: world, targets: { targets(for: .visit(.trashCan), world) }) {
        case .pending:
            return
        case .none:
            dropTrash(g, b, world)
        case .ready(let f):
            let d = f.distance(b.tile)
            if d >= 0 && d <= Self.trashCanRange {
                if b.plan != .leave {
                    setPlan(g, b, .visit(.trashCan), world)
                    b.lastReplan = now
                }
            } else {
                dropTrash(g, b, world)
            }
        }
    }

    private func dropTrash(_ g: Guest, _ b: GuestBrain, _ world: GameWorld) {
        guard g.carryingTrash else { return }
        g.carryingTrash = false
        let tile = world.isPath(g.pos.tile) ? g.pos.tile : b.tile
        guard world.isPath(tile) else { return }   // never litter off the paths
        let pos = Vec2(Double(tile.x) + rand(0.2, 0.8), Double(tile.y) + rand(0.2, 0.8))
        let l = Litter(id: world.makeId(), kind: .trash, pos: pos)
        world.litter[l.id] = l
        trashGrid[tile, default: 0] += 1
        think(g, "There's nowhere to put my trash")
    }

    // MARK: Helpers

    func think(_ g: Guest, _ text: String) {
        if g.thoughts.first == text { return }
        g.thoughts.removeAll { $0 == text }
        g.thoughts.insert(text, at: 0)
        if g.thoughts.count > 3 { g.thoughts.removeLast(g.thoughts.count - 3) }
    }

    private func rand() -> Double { Double.random(in: 0..<1, using: &rng) }
    private func rand(_ lo: Double, _ hi: Double) -> Double { Double.random(in: lo..<hi, using: &rng) }
}
