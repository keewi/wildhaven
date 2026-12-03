import Foundation
import WildCore

/// Per-animal behaviour memory that doesn't need saving (rebuilt after load).
final class AnimalBrain {
    enum Intent { case none, wander, eat, drink, sleep, play, swim, socialize, escape }

    var intent: Intent = .none
    /// Seconds left in the current pause or activity.
    var timer: Double = 0
    /// Enclosure id this animal calls home (may refer to a cached, breached enclosure).
    var homeId: Int?
    var troughDrink = false
    var friendId: Int?
    /// How much the animal enjoys the toy it is heading to / playing with (ToyFit multiplier).
    var toyFun: Double = 1
    var toyId: String?
    // Day-based countdowns, staggered so work spreads over frames.
    var dungIn: Double
    var dailyIn: Double
    var thoughtsIn: Double
    var escapeCheckIn: Double

    init<R: RandomNumberGenerator>(rng: inout R) {
        dungIn = Double.random(in: 0.1...0.5, using: &rng)
        dailyIn = Double.random(in: 0...1, using: &rng)
        thoughtsIn = Double.random(in: 0...0.05, using: &rng)
        escapeCheckIn = Double.random(in: 0...0.2, using: &rng)
        timer = Double.random(in: 0...1.5, using: &rng)
    }
}

/// Needs, behaviour, dung, breeding, aging, escapes, recapture, thoughts and enclosure suitability.
public final class AnimalSystem: GameSystem {
    var rng: SeededRandom
    var brains: [Int: AnimalBrain] = [:]
    var infos: [Int: EnclosureInfo] = [:]
    private var seenRevisions: (Int, Int, Int) = (-1, -1, -1)
    private var suitabilityIn: Double = 0
    private var pathBudget = 0
    /// Game day each warning ("hungry"/"thirsty"/"sick" per enclosure and species) was last posted.
    private var warnedDay: [String: Double] = [:]
    /// Max path searches per tick, so many animals stay cheap.
    public var pathBudgetPerTick = 8

    // Per-tick scratch.
    private var groupCounts: [Int: [String: Int]] = [:]
    private var members: [Int: [Int]] = [:]

    public init(seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        rng = SeededRandom(seed: seed)
    }

    var isNight: Bool = false

    public func update(world: GameWorld, ctx: TickContext) {
        pathBudget = pathBudgetPerTick
        let tod = world.clock.timeOfDay
        isNight = tod > 0.8 || tod < 0.2

        let refreshed = refreshInfosIfNeeded(world)
        suitabilityIn -= ctx.dtDays
        if refreshed || suitabilityIn <= 0 {
            suitabilityIn = 0.1
            recomputeSuitability(world)
        }

        // Sorted for determinism (dictionary order varies between runs).
        let ids = world.animals.keys.sorted()
        brains = brains.filter { world.animals[$0.key] != nil }

        // Group sizes by home enclosure.
        groupCounts.removeAll(keepingCapacity: true)
        members.removeAll(keepingCapacity: true)
        for id in ids {
            guard let a = world.animals[id] else { continue }
            let b = brain(for: a, world: world)
            guard a.state != .escaped, let h = b.homeId else { continue }
            groupCounts[h, default: [:]][a.speciesId, default: 0] += 1
            members[h, default: []].append(id)
        }

        var removed: [Int] = []
        var born: [Animal] = []
        for id in ids {
            guard let a = world.animals[id], let sp = a.species, let b = brains[id] else { continue }
            locate(a, sp, b, world)
            updateNeeds(a, sp, b, world, ctx)
            warnIfSuffering(a, sp, b, world)
            if a.state == .escaped {
                checkRecapture(a, sp, b, world)
            }
            if a.state == .escaped {
                behaveEscaped(a, sp, b, world, ctx)
            } else {
                behave(a, sp, b, world, ctx)
                checkEscape(a, sp, b, world, ctx)
            }
            a.stateTime += ctx.dt
            dropDung(a, b, world, ctx)
            if let baby = lifeCycle(a, sp, b, world, ctx) { born.append(baby) }
            if a.health <= 0 {
                world.post("\(AnimalText.label(a, sp)) has died. Give it the right feeder, a water trough or pond, a keeper, and a clean enclosure.",
                           kind: .bad, subject: a.enclosureId.map { .enclosure($0) })
                removed.append(id)
                continue
            }
            if b.dailyIn <= 0, oldAgeDeath(a, sp) {
                world.post("\(AnimalText.label(a, sp)) passed away peacefully of old age after a long, happy life.",
                           kind: .info, subject: a.enclosureId.map { .enclosure($0) })
                removed.append(id)
                continue
            }
            if b.dailyIn <= 0 { b.dailyIn += 1 }
            b.thoughtsIn -= ctx.dtDays
            if b.thoughtsIn <= 0 {
                b.thoughtsIn = 0.25
                a.thoughts = thoughts(for: a, sp, b)
            }
        }
        for id in removed {
            world.animals[id] = nil
            brains[id] = nil
        }
        for baby in born { world.animals[baby.id] = baby }
    }

    // MARK: - Enclosure cache & suitability

    @discardableResult
    func refreshInfosIfNeeded(_ world: GameWorld) -> Bool {
        let rev = (world.enclosureRevision, world.terrainRevision, world.objectRevision)
        guard rev != seenRevisions else { return false }
        seenRevisions = rev
        var next: [Int: EnclosureInfo] = [:]
        for enc in world.enclosures.values {
            next[enc.id] = EnclosureInfo.analyze(enc, world: world)
        }
        // Keep vanished enclosures that animals still call home (breached by a broken or removed fence).
        let homes = Set(brains.values.compactMap(\.homeId))
        for (id, info) in infos where next[id] == nil && homes.contains(id) {
            info.inWorld = false
            next[id] = info
        }
        infos = next
        return true
    }

    func recomputeSuitability(_ world: GameWorld) {
        for info in infos.values { info.dungCount = 0 }
        for l in world.litter.values where l.kind == .dung {
            if let id = world.enclosureAt[l.pos.tile], let info = infos[id] {
                info.dungCount += 1
            } else {
                for info in infos.values where !info.inWorld && info.tiles.contains(l.pos.tile) {
                    info.dungCount += 1
                }
            }
        }
        var counts: [Int: [String: Int]] = [:]
        for a in world.animals.values where a.state != .escaped {
            if let id = a.enclosureId ?? brains[a.id]?.homeId { counts[id, default: [:]][a.speciesId, default: 0] += 1 }
        }
        for enc in world.enclosures.values {
            guard let info = infos[enc.id] else { continue }
            var issues: [String] = []
            for sp in SpeciesCatalog.all {
                let n = counts[enc.id]?[sp.id] ?? 0
                let r = Suitability.evaluate(info, species: sp, count: n)
                enc.suitability[sp.id] = r.score
                if n > 0 {
                    for i in r.issues where !issues.contains(i) { issues.append(i) }
                }
            }
            if let c = counts[enc.id], !c.isEmpty {
                let diets = Set(c.keys.compactMap { SpeciesCatalog.def($0)?.feederId })
                for fid in info.feeders.keys.sorted() where diets.contains(fid) && enc.food(fid) < 0.15 {
                    issues.append("The \(ObjectCatalog.def(fid)?.name.lowercased() ?? "feeder") is nearly empty")
                }
            }
            enc.issues = issues
        }
    }

    // MARK: - Location / home tracking

    private func brain(for a: Animal, world: GameWorld) -> AnimalBrain {
        if let b = brains[a.id] { return b }
        let b = AnimalBrain(rng: &rng)
        b.homeId = world.enclosureAt[a.pos.tile] ?? a.enclosureId
        brains[a.id] = b
        return b
    }

    /// Keeps `enclosureId` = `world.enclosureAt[tile]` and notices escapes.
    private func locate(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld) {
        let tile = a.pos.tile
        let encId = world.enclosureAt[tile]
        a.enclosureId = encId
        if let encId {
            b.homeId = encId
            if a.state == .escaped { setState(a, .idle); b.intent = .none; a.path = [] }
            return
        }
        guard a.state != .escaped else { return }
        if let h = b.homeId, let info = infos[h], info.tiles.contains(tile) {
            return // inside a breached home: still home until it walks out
        }
        becomeEscaped(a, sp, b, world)
    }

    private func becomeEscaped(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld) {
        setState(a, .escaped)
        a.path = []
        a.enclosureId = nil
        b.intent = .none
        b.timer = 0
        world.post("\(AnimalText.label(a, sp)) has escaped! Send a keeper to bring it back.", kind: .bad,
                   subject: .animal(a.id))
    }

    /// The region an animal lives in (its enclosure, or its breached old enclosure).
    private func region(_ b: AnimalBrain) -> EnclosureInfo? {
        guard let h = b.homeId else { return nil }
        return infos[h]
    }

    // MARK: - Needs

    private func updateNeeds(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld, _ ctx: TickContext) {
        let dt = ctx.dtDays
        let info = a.state == .escaped ? nil : region(b)

        a.hunger -= 0.3 * dt
        a.thirst -= 0.35 * dt
        if a.state == .sleeping {
            a.energy += 2.0 * dt
        } else {
            a.energy -= (isNight ? 0.8 : 0.45) * dt
        }

        if a.state == .eating, let enc = info?.enclosure, enc.food(sp.feederId) > 0 {
            let gain = 3.0 * dt
            a.hunger += gain
            let size = max(0.4, min(2.5, Double(sp.tilesPerAnimal) / 12))
            enc.setFood(enc.food(sp.feederId) - gain * 0.1 * size, for: sp.feederId)
        }
        if a.state == .drinking {
            a.thirst += 4.0 * dt
        }

        // Boredom builds while awake (not in their sleep); a toy session clears a good chunk of it.
        // A toy they love keeps them busy between play sessions, so boredom builds more slowly.
        let lovedToy = info?.bestToy(for: sp) == .loves
        if a.state != .sleeping { a.fun -= (lovedToy ? 0.25 : 0.4) * dt }
        switch a.state {
        case .playing: a.fun += 4.0 * (brains[a.id]?.toyFun ?? 1) * dt
        case .swimming: a.fun += 1.5 * dt; a.thirst += 0.3 * dt
        case .socializing: a.fun += 0.6 * dt
        default: break
        }
        if let info {
            let liked = sp.likedObjects.filter { info.objectDefIds.contains($0) }.count
            a.fun += min(0.24, 0.08 * Double(liked)) * dt
        }
        if lovedToy { a.fun += 0.1 * dt }

        var socialTarget: Double
        if a.state == .escaped {
            socialTarget = 0.2
        } else {
            let n = b.homeId.flatMap { groupCounts[$0]?[sp.id] } ?? 1
            socialTarget = Suitability.socialTarget(n, sp)
            if a.state == .socializing { socialTarget = min(1, socialTarget + 0.15) }
        }
        a.social += (socialTarget - a.social) * min(1, 1.5 * dt)

        let envTarget = a.state == .escaped ? 0.1 : (info?.enclosure.suitability[sp.id] ?? 0.5)
        a.environment += (envTarget - a.environment) * min(1, 1.0 * dt)

        if a.hunger < 0.08 || a.thirst < 0.08 {
            // Slow enough that the player has a couple of weeks (and several warnings) to fix it.
            a.health -= 0.06 * dt
        } else if (info?.dirtiness ?? 0) > 0.9 {
            a.health -= 0.03 * dt
        } else if a.hunger > 0.3 && a.thirst > 0.3 {
            a.health += 0.1 * dt
        }

        a.hunger = clamp(a.hunger); a.thirst = clamp(a.thirst); a.energy = clamp(a.energy)
        a.fun = clamp(a.fun); a.social = clamp(a.social); a.environment = clamp(a.environment)
        a.health = clamp(a.health)
        a.happiness = clamp(0.2 * a.hunger + 0.15 * a.thirst + 0.15 * a.social + 0.25 * a.environment
                            + 0.1 * a.fun + 0.15 * a.health + (lovedToy ? 0.05 : 0))
    }

    // MARK: - Warnings

    /// Posts at most one warning every few days per enclosure, species and problem, before an animal starves.
    private func warnIfSuffering(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld) {
        guard a.state != .escaped else { return }
        let info = region(b)
        let enc = info?.enclosure
        let place = enc?.name ?? "their enclosure"
        let group = AnimalText.plural(sp.name)
        let feeder = ObjectCatalog.def(sp.feederId)?.name.lowercased() ?? "feeder"
        let hasKeeper = world.staff.values.contains { $0.role == .keeper }
        func post(_ kind: String, _ text: String, _ level: GameMessage.Kind) {
            let key = "\(enc?.id ?? -1)|\(sp.id)|\(kind)"
            if let last = warnedDay[key], world.clock.day - last < 3 { return }
            warnedDay[key] = world.clock.day
            world.post(text, kind: level, subject: enc.map { .enclosure($0.id) } ?? .animal(a.id))
        }
        if a.health < 0.5 && (a.hunger < 0.08 || a.thirst < 0.08) {
            post("sick", "\(AnimalText.label(a, sp)) is getting sick from \(a.hunger < a.thirst ? "hunger" : "thirst"). Act fast or it will die.", .bad)
            return
        }
        if a.hunger < 0.2 {
            let why: String
            if info?.hasFeeder(sp) != true { why = "\(place) has no \(feeder). Add one from Care." }
            else if !hasKeeper { why = "Hire a keeper to fill the \(feeder)." }
            else if (enc?.food(sp.feederId) ?? 0) < 0.05 { why = "The \(feeder) in \(place) is empty." }
            else { why = "Make sure they can reach the \(feeder)." }
            post("hungry", "The \(group.lowercased()) are hungry. \(why)", .warning)
        }
        if a.thirst < 0.2 {
            let why = (info?.drinkTiles.isEmpty ?? true) ? "\(place) needs a water trough or a pond." : "Make sure they can reach the water."
            post("thirsty", "The \(group.lowercased()) are thirsty. \(why)", .warning)
        }
        if a.fun < 0.15, let info {
            let fav = AnimalText.withArticle(AnimalText.favoriteToy(sp).name)
            let why = info.toyTiles.isEmpty
                ? "Add \(fav) from Care so they have something to play with."
                : info.bestToy(for: sp) == .meh
                    ? "They don't care for their toys. They'd love \(fav)."
                    : "Add another toy they love, like \(fav)."
            post("bored", "The \(group.lowercased()) in \(place) are bored. \(why)", .warning)
        }
    }

    // MARK: - Behaviour (inside an enclosure)

    private func behave(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld, _ ctx: TickContext) {
        guard let info = region(b) else { return }

        if !a.path.isEmpty {
            let speed = sp.walkSpeed * (a.isBaby ? 0.8 : 1)
            let r = PathFollower.step(pos: a.pos, path: a.path, speed: speed, dt: ctx.dt, facing: a.facing)
            a.pos = r.pos; a.path = r.path; a.facing = r.facing
            let inWater = world.terrain(at: a.pos.tile) == .water
            if b.intent != .escape {
                setState(a, inWater && sp.swims ? .swimming : .wandering)
            }
            if a.path.isEmpty { arrive(a, sp, b, world, info) }
            return
        }

        b.timer -= ctx.dt
        switch a.state {
        case .eating:
            let full = a.hunger >= 0.98
            if full || info.enclosure.food(sp.feederId) <= 0 || b.timer <= 0 { finish(a, b) }
        case .drinking:
            if a.thirst >= 0.98 || b.timer <= 0 { finish(a, b) }
        case .sleeping:
            let urgent = (a.hunger < 0.25 && canEat(sp, info)) || (a.thirst < 0.25 && !info.drinkTiles.isEmpty)
            if urgent || (!isNight && a.energy >= 0.95) || (!isNight && b.timer <= 0 && a.energy > 0.6) {
                finish(a, b)
            }
        case .playing, .swimming, .socializing, .sick:
            if b.timer <= 0 { finish(a, b) }
        case .wandering, .escaped:
            finish(a, b)
        case .idle:
            if b.timer <= 0 { decide(a, sp, b, world, info) }
        }
    }

    private func finish(_ a: Animal, _ b: AnimalBrain) {
        setState(a, .idle)
        b.intent = .none
        b.troughDrink = false
        b.timer = Double.random(in: 1.0...3.5, using: &rng)
    }

    private func decide(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld, _ info: EnclosureInfo) {
        if a.health < 0.25 && chance(0.5) {
            setState(a, .sick); b.timer = Double.random(in: 3...6, using: &rng); return
        }
        let canEat = canEat(sp, info)
        let canDrink = !info.drinkTiles.isEmpty
        if a.thirst < 0.25 && canDrink { return go(.drink, a, sp, b, world, info) }
        if a.hunger < 0.25 && canEat { return go(.eat, a, sp, b, world, info) }
        if a.energy < 0.25 { return go(.sleep, a, sp, b, world, info) }
        if a.thirst < 0.4 && canDrink { return go(.drink, a, sp, b, world, info) }
        if a.hunger < 0.45 && canEat { return go(.eat, a, sp, b, world, info) }
        if isNight && a.energy < 0.85 && chance(0.7) { return go(.sleep, a, sp, b, world, info) }
        // A bored animal goes looking for its toy.
        let toyLevel = info.bestToy(for: sp)
        // Animals go looking for a toy they love long before boredom sets in.
        if let toyLevel, toyLevel > .meh, a.fun < (toyLevel == .loves ? 0.6 : 0.35), chance(0.6) {
            return go(.play, a, sp, b, world, info)
        }

        let others = (groupCounts[info.id]?[sp.id] ?? 1) > 1
        var options: [(AnimalBrain.Intent, Double)] = [(.wander, 40), (.none, 18)]
        // Animals seek out toys they love far more often than ones they merely tolerate.
        if let toyLevel { options.append((.play, (5 + 15 * (1 - a.fun)) * (toyLevel == .meh ? 0.4 : toyLevel.multiplier))) }
        if sp.swims && !info.waterTiles.isEmpty { options.append((.swim, 15)) }
        if others { options.append((.socialize, 5 + 15 * (1 - a.social))) }
        if a.hunger < 0.7 && canEat { options.append((.eat, 8)) }
        if a.thirst < 0.75 && canDrink { options.append((.drink, 6)) }
        let total = options.reduce(0) { $0 + $1.1 }
        var roll = Double.random(in: 0..<total, using: &rng)
        for (intent, w) in options {
            roll -= w
            if roll < 0 {
                if intent == .none {
                    b.timer = Double.random(in: 1.5...4.5, using: &rng)
                } else {
                    go(intent, a, sp, b, world, info)
                }
                return
            }
        }
    }

    /// Picks a destination for the intent, finds a path (budgeted) and starts walking.
    private func go(_ intent: AnimalBrain.Intent, _ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain,
                    _ world: GameWorld, _ info: EnclosureInfo) {
        guard pathBudget > 0 else { b.timer = 0.05; return } // try again next tick
        let here = a.pos.tile
        var target: TilePos?
        b.troughDrink = false
        b.friendId = nil
        switch intent {
        case .wander:
            for _ in 0..<4 {
                guard let t = info.tileList.randomElement(using: &rng) else { break }
                if t.manhattan(to: here) <= 10, t != here, canStand(t, sp, world) { target = t; break }
            }
        case .eat:
            let spots = info.eatTiles(sp)
            target = chance(0.5) ? spots.min { $0.manhattan(to: here) < $1.manhattan(to: here) }
                                 : spots.randomElement(using: &rng)
        case .drink:
            target = info.drinkTiles.min { $0.manhattan(to: here) < $1.manhattan(to: here) }
            if chance(0.5), let r = info.drinkTiles.randomElement(using: &rng) { target = r }
        case .sleep:
            if let s = info.shelterTiles.randomElement(using: &rng) {
                target = nearSpot(s, sp, world, info)
            } else {
                target = here
            }
        case .play:
            // Pick a toy, favouring the ones this species enjoys most.
            let picks = info.toyAt.sorted { ($0.key.y, $0.key.x) < ($1.key.y, $1.key.x) }
            let weights = picks.map { ToyFit.multiplier($0.value, sp.id) }
            var roll = Double.random(in: 0..<max(0.001, weights.reduce(0, +)), using: &rng)
            for (k, p) in picks.enumerated() {
                roll -= weights[k]
                if roll < 0 || k == picks.count - 1 {
                    b.toyFun = weights[k]; b.toyId = p.value
                    target = p.key   // toys don't block their tile: stand on or right at it
                    if !canStand(p.key, sp, world) { target = nearSpot(p.key, sp, world, info) }
                    break
                }
            }
        case .swim:
            target = info.waterTiles.randomElement(using: &rng)
        case .socialize:
            let friends = (members[info.id] ?? []).filter { id in
                id != a.id && world.animals[id]?.speciesId == sp.id && world.animals[id]?.state != .sleeping
            }
            if let f = friends.randomElement(using: &rng), let fa = world.animals[f] {
                b.friendId = f
                target = nearSpot(fa.pos.tile, sp, world, info)
            }
        case .none, .escape:
            break
        }
        guard let goal = target else { b.timer = Double.random(in: 1...2.5, using: &rng); return }
        b.intent = intent
        if goal == here {
            a.path = []
            arrive(a, sp, b, world, info)
            return
        }
        pathBudget -= 1
        let region = info.tiles
        if let p = Pathfinder.findPath(from: here, to: goal, maxNodes: 900, canStep: { from, to in
            region.contains(to) && world.animalCanStep(from: from, to: to, species: sp)
        }), !p.isEmpty {
            a.path = p
            setState(a, .wandering)
        } else {
            b.intent = .none
            b.timer = Double.random(in: 1...2.5, using: &rng)
        }
    }

    private func arrive(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld, _ info: EnclosureInfo) {
        switch b.intent {
        case .eat:
            setState(a, .eating); b.timer = Double.random(in: 6...10, using: &rng)
            faceToward(a, a.pos.tile.neighbors4.first { info.feeders[sp.feederId]?.contains($0) == true })
        case .drink:
            setState(a, .drinking); b.timer = Double.random(in: 4...8, using: &rng)
            if !b.troughDrink {
                faceToward(a, a.pos.tile.neighbors4.first { world.terrain(at: $0) == .water })
            }
        case .sleep:
            setState(a, .sleeping); b.timer = Double.random(in: 6...12, using: &rng)
        case .play:
            setState(a, .playing); b.timer = Double.random(in: 6...10, using: &rng)
        case .swim:
            if world.terrain(at: a.pos.tile) == .water {
                setState(a, .swimming); b.timer = Double.random(in: 4...9, using: &rng)
            } else { finish(a, b) }
        case .socialize:
            setState(a, .socializing); b.timer = Double.random(in: 3...6, using: &rng)
            if let f = b.friendId.flatMap({ world.animals[$0] }) {
                faceToward(a, f.pos.tile)
                // The friend turns to say hello too, if it isn't busy.
                if f.state == .idle && f.path.isEmpty, let fb = brains[f.id] {
                    setState(f, .socializing); fb.timer = b.timer; fb.intent = .socialize
                    faceToward(f, a.pos.tile)
                }
            }
        case .escape:
            break
        case .wander, .none:
            finish(a, b)
        }
    }

    // MARK: - Escapes

    private func checkEscape(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld, _ ctx: TickContext) {
        b.escapeCheckIn -= ctx.dtDays
        guard b.escapeCheckIn <= 0 else { return }
        b.escapeCheckIn = 0.2
        guard a.happiness < 0.5, a.state != .sleeping, b.intent != .escape, let info = region(b) else { return }
        guard chance((0.5 - a.happiness) * 1.2) else { return }

        var gaps: [(inside: TilePos, outside: TilePos)] = []
        var weak: [EdgeKey] = []
        for t in info.tileList {
            for n in t.neighbors4 where !info.tiles.contains(n) {
                guard let e = EdgeKey.between(t, n) else { continue }
                let f = world.fence(at: e)
                if f == nil || f!.isBroken {
                    if escapeCanEnter(n, world) && world.enclosureAt[n] == nil { gaps.append((t, n)) }
                } else if let f, f.type.strength < sp.minFenceStrength, a.happiness < 0.3 {
                    weak.append(e)
                }
            }
        }
        if gaps.isEmpty, let e = weak.randomElement(using: &rng), chance(0.3) {
            world.setFenceHealth(0, at: e)
            world.post("\(AnimalText.label(a, sp)) broke through a weak fence. \(AnimalText.plural(sp.name)) need a stronger one.",
                       kind: .bad, subject: .fence(e))
            let (t1, t2) = e.tiles
            let inside = info.tiles.contains(t1) ? t1 : t2
            let outside = inside == t1 ? t2 : t1
            if escapeCanEnter(outside, world) && world.enclosureAt[outside] == nil { gaps.append((inside, outside)) }
        }
        guard !gaps.isEmpty, pathBudget > 0 else { return }
        let here = a.pos.tile
        let gap = gaps.min { $0.inside.manhattan(to: here) < $1.inside.manhattan(to: here) }!
        pathBudget -= 1
        let region = info.tiles
        if let p = Pathfinder.findPath(from: here, to: gap.outside, maxNodes: 900, canStep: { from, to in
            if to == gap.outside { return from == gap.inside && !world.isBlocked(from, to) }
            return region.contains(to) && world.animalCanStep(from: from, to: to, species: sp)
        }), !p.isEmpty {
            a.path = p
            b.intent = .escape
            setState(a, .wandering)
        }
    }

    /// Escaped animals roam any land tile (paths included) outside enclosures.
    private func escapeCanEnter(_ t: TilePos, _ world: GameWorld) -> Bool {
        guard let ter = world.terrain(at: t), ter != .water else { return false }
        if let o = world.object(at: t), let c = o.def?.category, c.isGuestBuilding || c == .entrance { return false }
        return true
    }

    private func behaveEscaped(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld, _ ctx: TickContext) {
        if !a.path.isEmpty {
            let r = PathFollower.step(pos: a.pos, path: a.path, speed: sp.walkSpeed, dt: ctx.dt, facing: a.facing)
            a.pos = r.pos; a.path = r.path; a.facing = r.facing
            return
        }
        b.timer -= ctx.dt
        guard b.timer <= 0 else { return }
        guard pathBudget > 0 else { return }
        let here = a.pos.tile
        let home = region(b)?.tiles ?? []
        var goal: TilePos?
        for _ in 0..<5 {
            let t = TilePos(here.x + Int.random(in: -5...5, using: &rng), here.y + Int.random(in: -5...5, using: &rng))
            if t != here, escapeCanEnter(t, world), world.enclosureAt[t] == nil, !home.contains(t) { goal = t; break }
        }
        b.timer = Double.random(in: 0.3...1.2, using: &rng)
        guard let goal else { return }
        pathBudget -= 1
        if let p = Pathfinder.findPath(from: here, to: goal, maxNodes: 400, canStep: { from, to in
            self.escapeCanEnter(to, world) && !world.isBlocked(from, to) && world.enclosureAt[to] == nil
                && !home.contains(to)
        }) {
            a.path = p
        }
    }

    private func checkRecapture(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld) {
        let caught = world.staff.values.contains { s in
            s.task == .recapture(animalId: a.id) && s.pos.distance(to: a.pos) <= 0.8
        }
        guard caught else { return }
        var dest = region(b)
        if dest == nil {
            // Home is gone: the best enclosure for this species, preferring one with its own kind.
            let withKind = world.animals.values.compactMap { o -> Int? in
                o.speciesId == sp.id && o.id != a.id ? o.enclosureId : nil
            }
            if let id = withKind.first { dest = infos[id] }
            if dest == nil {
                dest = infos.values.filter(\.inWorld)
                    .max { ($0.enclosure.suitability[sp.id] ?? 0, -$0.id) < ($1.enclosure.suitability[sp.id] ?? 0, -$1.id) }
            }
        }
        guard let info = dest else { return }
        let spots = info.tileList.filter { canStand($0, sp, world) && world.terrain(at: $0) != .water }
        guard let t = spots.randomElement(using: &rng) ?? info.tileList.randomElement(using: &rng) else { return }
        a.pos = t.center
        a.path = []
        b.homeId = info.id
        b.intent = .none
        b.timer = Double.random(in: 1...3, using: &rng)
        b.escapeCheckIn = 1 // settle in before considering another escape
        a.enclosureId = world.enclosureAt[t]
        setState(a, .idle)
        world.post("\(AnimalText.label(a, sp)) is safely back home.", kind: .good, subject: .animal(a.id))
    }

    // MARK: - Dung, breeding, aging

    private func dropDung(_ a: Animal, _ b: AnimalBrain, _ world: GameWorld, _ ctx: TickContext) {
        b.dungIn -= ctx.dtDays
        guard b.dungIn <= 0 else { return }
        b.dungIn = Double.random(in: 0.95...1.05, using: &rng) * (a.isBaby ? 2 : 1)  // adults: once a game day
        if world.terrain(at: a.pos.tile) == .water { return }
        let id = world.makeId()
        let jitter = Vec2(Double.random(in: -0.2...0.2, using: &rng), Double.random(in: -0.2...0.2, using: &rng))
        world.litter[id] = Litter(id: id, kind: .dung, pos: world.bodyPosition(of: a) + jitter)
    }

    static func maturityDays(_ sp: SpeciesDef) -> Double { Breeding.maturityDays(sp) }

    /// Ages the animal, runs pregnancy and the daily breeding check. Returns a newborn, if any.
    private func lifeCycle(_ a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain, _ world: GameWorld,
                           _ ctx: TickContext) -> Animal? {
        a.ageDays += ctx.dtDays
        b.dailyIn -= ctx.dtDays
        if let r = a.breedRestDays { a.breedRestDays = r - ctx.dtDays > 0 ? r - ctx.dtDays : nil }

        if let days = a.pregnancyDays {
            let left = days - ctx.dtDays
            if left > 0 { a.pregnancyDays = left; return nil }
            a.pregnancyDays = nil
            a.breedRestDays = sp.gestationDays
            let used = Set(world.animals.values.filter { $0.speciesId == sp.id }.map(\.name))
            let name = Names.animal.filter { !used.contains($0) }.randomElement(using: &rng)
                ?? Names.animal.randomElement(using: &rng)!
            let baby = Animal(id: world.makeId(), speciesId: sp.id, name: name,
                              sex: chance(0.5) ? .female : .male, ageDays: 0, pos: a.pos)
            baby.enclosureId = a.enclosureId
            baby.facing = a.facing
            baby.hunger = 0.9; baby.thirst = 0.9; baby.energy = 0.9
            baby.social = a.social; baby.environment = a.environment; baby.happiness = a.happiness
            let nb = AnimalBrain(rng: &rng)
            nb.homeId = b.homeId
            brains[baby.id] = nb
            world.progress.babiesBorn += 1
            world.post("\(AnimalText.label(a, sp)) had a baby! Say hello to little \(name).", kind: .good,
                       subject: .animal(baby.id))
            return baby
        }

        guard b.dailyIn <= 0 else { return nil }
        // Daily breeding check.
        guard a.sex == .female, a.state != .escaped, a.happiness > Breeding.minHappiness, a.breedRestDays == nil,
              a.ageDays >= Self.maturityDays(sp), let h = b.homeId, let info = infos[h], info.inWorld else { return nil }
        let n = groupCounts[h]?[sp.id] ?? 1
        guard n < sp.groupMax, info.tiles.count >= sp.tilesPerAnimal * (n + 1) else { return nil }
        let hasMate = (members[h] ?? []).contains { id in
            guard let m = world.animals[id] else { return false }
            return m.speciesId == sp.id && m.sex == .male && m.ageDays >= Self.maturityDays(sp) && m.state != .escaped
        }
        guard hasMate, chance(Breeding.dailyChance) else { return nil }
        a.pregnancyDays = sp.gestationDays
        world.post("\(AnimalText.label(a, sp)) is expecting a baby.", kind: .info, subject: .animal(a.id))
        return nil
    }

    private func oldAgeDeath(_ a: Animal, _ sp: SpeciesDef) -> Bool {
        let over = a.ageDays / 360 - sp.lifespanYears
        guard over > 0 else { return false }
        return chance(min(0.5, 0.02 + 0.03 * over))
    }

    // MARK: - Thoughts

    func thoughts(for a: Animal, _ sp: SpeciesDef, _ b: AnimalBrain) -> [String] {
        var bad: [String] = []
        var good: [String] = []
        let info = a.state == .escaped ? nil : region(b)
        let n = b.homeId.flatMap { groupCounts[$0]?[sp.id] } ?? 1

        if a.state == .escaped {
            bad.append("Where am I? I want to go home")
            if a.hunger < 0.5 { bad.append("I can't find any food out here") }
        }
        if a.health < 0.3 { bad.append("I don't feel well") }
        if a.hunger < 0.3 { bad.append("I'm hungry") }
        if a.thirst < 0.3 { bad.append("I'm so thirsty") }
        if a.energy < 0.2 { bad.append("I'm exhausted") }
        if a.state != .escaped {
            if n < sp.groupMin { bad.append("I wish I had more friends") }
            if n > sp.groupMax { bad.append("It's too crowded in here") }
        }
        if let info {
            if let missing = sp.terrainPrefs.sorted(by: { $0.value > $1.value }).first(where: {
                $0.value >= 0.25 && (info.terrainShares[$0.key] ?? 0) < $0.value * 0.4
            }) {
                bad.append("I miss the \(AnimalText.terrainNoun(missing.key))")
            } else if a.environment < 0.4 {
                bad.append("This place doesn't feel like home")
            }
            if info.dirtiness > 0.5 { bad.append("It's getting smelly in here") }
        }
        if a.fun < 0.25 { bad.append(info.map { $0.toyTiles.isEmpty } == true ? "I'm bored. I wish I had a toy" : "I'm bored") }

        if a.pregnancyDays != nil { good.append("I'm expecting a little one!") }
        if a.isBaby { good.append("Everything is so new and exciting!") }
        if let info {
            if (sp.terrainPrefs[.water] ?? 0) > 0, !info.waterTiles.isEmpty {
                switch sp.id {
                case "penguin", "polarBear": good.append("I love a cold swim")
                case "hippo": good.append("I love a good wallow")
                case "flamingo": good.append("I love wading in the shallows")
                default: good.append("I love this waterhole")
                }
            }
            if let liked = sp.likedObjects.first(where: { info.objectDefIds.contains($0) }),
               let def = ObjectCatalog.def(liked) {
                good.append("I love the \(def.name.lowercased())")
            }
            if a.state == .playing, let toy = b.toyId.flatMap(ObjectCatalog.def) {
                switch ToyFit.level(toy.id, sp.id) {
                case .loves: good.append("I love playing with the \(toy.name.lowercased())!")
                case .likes: good.append("This \(toy.name.lowercased()) is fun")
                case .meh: bad.append("This \(toy.name.lowercased()) is boring")
                }
            }
            if a.hunger > 0.8 && info.enclosure.food(sp.feederId) > 0 { good.append("That was a tasty meal") }
            if n >= sp.groupMin && n <= sp.groupMax && n > 1 { good.append("It's nice to be with my \(AnimalText.groupNoun(sp))") }
        }
        if a.happiness > 0.8 { good.append("Life is good") }
        if a.state == .sleeping { good.append("Zzz...") }

        var out = Array(bad.prefix(3))
        for g in good where out.count < 3 { out.append(g) }
        if out.isEmpty { out.append("Just taking it easy") }
        return out
    }

    // MARK: - Helpers

    private func setState(_ a: Animal, _ s: AnimalState) {
        if a.state != s {
            a.state = s
            a.stateTime = 0
        }
    }

    private func faceToward(_ a: Animal, _ t: TilePos?) {
        guard let t else { return }
        a.facing = Facing.from(delta: t.center - a.pos, current: a.facing)
    }

    private func canStand(_ t: TilePos, _ sp: SpeciesDef, _ world: GameWorld) -> Bool {
        world.animalCanStep(from: t, to: t, species: sp)
    }

    /// A standable tile at or next to `spot` inside the region, chosen at random so animals spread out.
    private func nearSpot(_ spot: TilePos?, _ sp: SpeciesDef, _ world: GameWorld, _ info: EnclosureInfo) -> TilePos? {
        guard let spot else { return nil }
        var options = ([spot] + spot.neighbors8).filter {
            info.tiles.contains($0) && canStand($0, sp, world) && world.terrain(at: $0) != .water
        }
        if options.isEmpty { options = [spot] }
        return options.randomElement(using: &rng)
    }

    /// Food is out and this species has its own kind of feeder to eat from.
    private func canEat(_ sp: SpeciesDef, _ info: EnclosureInfo) -> Bool {
        info.enclosure.food(sp.feederId) > 0.02 && !info.eatTiles(sp).isEmpty
    }

    private func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < p }

    private func clamp(_ v: Double) -> Double { max(0, min(1, v)) }
}
