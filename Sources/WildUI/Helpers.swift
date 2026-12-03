import Foundation
import WildArt
import WildCore

// Formatting and read-only world queries used by the HUD. Nothing here mutates the world.

enum Fmt {
    private static let grouped: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        f.usesGroupingSeparator = true
        return f
    }()

    static func int(_ v: Double) -> String {
        grouped.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }

    static func int(_ v: Int) -> String { int(Double(v)) }

    /// "$12,500" or "−$300".
    static func money(_ v: Double) -> String {
        let s = "$" + int(abs(v))
        return v < -0.5 ? "−" + s : s
    }

    /// "+$300" / "−$300".
    static func signedMoney(_ v: Double) -> String {
        (v >= 0 ? "+" : "") + money(v)
    }

    /// "$12k" for chart axes.
    static func compactMoney(_ v: Double) -> String {
        let a = abs(v)
        let sign = v < 0 ? "−" : ""
        if a >= 1_000_000 { return "\(sign)$\(String(format: "%.1f", a / 1_000_000))m" }
        if a >= 1_000 { return "\(sign)$\(Int((a / 1_000).rounded()))k" }
        return "\(sign)$\(Int(a))"
    }

    static func percent(_ v: Double) -> String { "\(Int((max(0, min(1, v.isFinite ? v : 0)) * 100).rounded()))%" }

    /// "4 yrs 2 mo", "7 mo", "12 days".
    static func age(days: Double) -> String {
        let years = Int(days / 360)
        let months = Int(days.truncatingRemainder(dividingBy: 360) / 30)
        if years > 0 { return months > 0 ? "\(years) yr\(years == 1 ? "" : "s") \(months) mo" : "\(years) yr\(years == 1 ? "" : "s")" }
        if months > 0 { return "\(months) mo" }
        let d = max(0, Int(days))
        return "\(d) day\(d == 1 ? "" : "s")"
    }

    static func clock(day: Double) -> ZooClock {
        var c = ZooClock()
        c.day = day
        return c
    }

    /// "Mar 4"
    static func shortDate(day: Double) -> String {
        let c = clock(day: day)
        return "\(ZooClock.monthNames[c.month].prefix(3)) \(c.dayOfMonth)"
    }

    /// "Mar Y2"
    static func monthLabel(_ monthIndex: Int) -> String {
        "\(ZooClock.monthNames[((monthIndex % 12) + 12) % 12].prefix(3)) Y\(monthIndex / 12 + 1)"
    }

    /// "8 months, 12 days" style countdown.
    static func countdown(days: Double) -> String {
        let d = max(0, Int(days.rounded(.up)))
        let months = d / 30, rest = d % 30
        if months == 0 { return "\(rest) day\(rest == 1 ? "" : "s")" }
        if rest == 0 { return "\(months) month\(months == 1 ? "" : "s")" }
        return "\(months) mo \(rest) d"
    }
}

extension ObjectCategory {
    var displayName: String {
        switch self {
        case .scenery: return "Scenery"
        case .shelter: return "Shelter"
        case .enrichment: return "Enrichment toy"
        case .feeder: return "Feeder"
        case .waterTrough: return "Water trough"
        case .foodStand: return "Food stand"
        case .drinkStand: return "Drink stand"
        case .giftShop: return "Gift shop"
        case .restroom: return "Restroom"
        case .bench: return "Bench"
        case .trashCan: return "Trash can"
        case .entrance: return "Entrance"
        }
    }
}

extension AnimalState {
    var displayName: String {
        switch self {
        case .idle: return "Resting"
        case .wandering: return "Wandering"
        case .eating: return "Eating"
        case .drinking: return "Drinking"
        case .sleeping: return "Sleeping"
        case .playing: return "Playing"
        case .swimming: return "Swimming"
        case .socializing: return "Socializing"
        case .escaped: return "Escaped!"
        case .sick: return "Feeling sick"
        }
    }
}

extension GuestState {
    var displayName: String {
        switch self {
        case .entering: return "Arriving"
        case .walking: return "Exploring"
        case .viewing: return "Watching animals"
        case .buying: return "Buying something"
        case .eating: return "Eating"
        case .resting: return "Resting"
        case .usingRestroom: return "In the restroom"
        case .leaving: return "Heading home"
        case .gone: return "Gone home"
        }
    }
}

/// Read-only helpers over `GameWorld` for the HUD.
enum WorldQuery {
    static func taskDescription(_ task: StaffTask?, world: GameWorld) -> String {
        guard let task else { return "Idle" }
        switch task {
        case .feed(let id): return "Feeding \(world.enclosures[id]?.name ?? "an enclosure")"
        case .cleanDung: return "Cleaning up dung"
        case .repairFence: return "Repairing a fence"
        case .emptyTrash: return "Emptying a trash can"
        case .cleanRestroom: return "Cleaning a restroom"
        case .pickUpLitter: return "Picking up litter"
        case .recapture(let id): return "Catching \(world.animals[id]?.name ?? "an escaped animal")"
        case .wander: return "Looking for work"
        }
    }

    /// The tile the camera should centre on for a selection.
    static func locateTile(_ ref: EntityRef, world: GameWorld) -> TilePos? {
        switch ref {
        case .animal(let id): return world.animals[id]?.pos.tile
        case .guest(let id): return world.guests[id]?.pos.tile
        case .staff(let id): return world.staff[id]?.pos.tile
        case .object(let id): return world.objects[id]?.origin
        case .enclosure(let id):
            guard let e = world.enclosures[id], !e.tiles.isEmpty else { return nil }
            let cx = Double(e.tiles.map(\.x).reduce(0, +)) / Double(e.tiles.count)
            let cy = Double(e.tiles.map(\.y).reduce(0, +)) / Double(e.tiles.count)
            // Nearest tile of the enclosure to its centroid (centroid may be outside for odd shapes).
            return e.tiles.min { a, b in
                hypot(Double(a.x) - cx, Double(a.y) - cy) < hypot(Double(b.x) - cx, Double(b.y) - cy)
            }
        case .tile(let p): return p
        case .fence(let e): return e.tiles.1
        }
    }

    static func exists(_ ref: EntityRef, world: GameWorld) -> Bool {
        switch ref {
        case .animal(let id): return world.animals[id] != nil
        case .guest(let id): return world.guests[id].map { $0.state != .gone } ?? false
        case .staff(let id): return world.staff[id] != nil
        case .object(let id): return world.objects[id] != nil
        case .enclosure(let id): return world.enclosures[id] != nil
        case .tile(let p): return world.inBounds(p)
        case .fence(let e): return world.fence(at: e) != nil
        }
    }

    static func animals(in enclosureId: Int, world: GameWorld) -> [Animal] {
        world.animals.values.filter { $0.enclosureId == enclosureId }
            .sorted { ($0.speciesId, $0.name) < ($1.speciesId, $1.name) }
    }

    /// Terrain shares inside an enclosure, largest first.
    static func terrainMix(_ e: Enclosure, world: GameWorld) -> [(Terrain, Double)] {
        guard !e.tiles.isEmpty else { return [] }
        var counts: [Terrain: Int] = [:]
        for t in e.tiles { if let tr = world.terrain(at: t) { counts[tr, default: 0] += 1 } }
        let total = Double(e.tiles.count)
        return counts.map { ($0.key, Double($0.value) / total) }.sorted { $0.1 > $1.1 }
    }

    struct GoalProgress {
        var goal: ScenarioGoal
        var current: Double
        var fraction: Double
        var currentText: String
        var targetText: String
        /// Completed (it stays done even if the value later drops).
        var done: Bool
        /// Days held so far, for goals that must hold.
        var heldDays: Double
        var met: Bool { done }
    }

    /// Progress on main goal `index` (or bonus goal when `bonus`).
    static func progress(_ goal: ScenarioGoal, index: Int, bonus: Bool = false, world: GameWorld) -> GoalProgress {
        let current = world.goalValue(goal.kind)
        let cur: String, tgt: String
        switch goal.kind {
        case .zooRating:
            cur = "\(Int(current.rounded(.down)))"; tgt = "\(Int(goal.target))"
        case .cash, .monthlyProfit, .standSales:
            cur = Fmt.money(current); tgt = Fmt.money(goal.target)
        case .animalHappiness:
            cur = "\(Int(current.rounded(.down)))%"; tgt = "\(Int(goal.target))%"
        case .guestsInZoo, .speciesCount, .totalVisitors, .babiesBorn, .animalCount:
            cur = Fmt.int(current); tgt = Fmt.int(goal.target)
        }
        let p = world.progress
        let done = (bonus ? p.bonusDone[index] : p.done[index]) != nil
        let held = (bonus ? p.bonusHeld[index] : p.held[index]) ?? 0
        var frac = goal.target > 0 ? max(0, min(1, current / goal.target)) : 1
        if let h = goal.holdDays, h > 0, frac >= 1 { frac = 0.9 + 0.1 * min(1, held / h) }
        if done { frac = 1 }
        return GoalProgress(goal: goal, current: current, fraction: frac, currentText: cur, targetText: tgt,
                            done: done, heldDays: held)
    }

    /// Back-compat: progress for a main goal found by value.
    static func progress(_ goal: ScenarioGoal, world: GameWorld) -> GoalProgress {
        let i = world.scenario.goals.firstIndex(of: goal) ?? -1
        return progress(goal, index: i, world: world)
    }

    static func allowedSpecies(_ world: GameWorld) -> [SpeciesDef] {
        let allowed = world.scenario.allowedSpecies
        return SpeciesCatalog.all.filter { allowed.isEmpty || allowed.contains($0.id) }
    }

    static func monthNet(_ ledger: [LedgerCategory: Double]) -> Double {
        ledger.reduce(0) { $0 + ($1.key.isIncome ? $1.value : -$1.value) }
    }
}

extension EntityRef {
    /// A sprite to show next to a selection.
    func sprite(world: GameWorld) -> SpriteKey? {
        switch self {
        case .animal(let id):
            guard let a = world.animals[id] else { return nil }
            return .animal(species: a.speciesId, pose: .stand, frame: 0, baby: a.isBaby)
        case .guest(let id):
            guard let g = world.guests[id] else { return nil }
            return .person(.guest(look: g.look), pose: .stand, frame: 0)
        case .staff(let id):
            guard let s = world.staff[id] else { return nil }
            return .person(.staff(s.role), pose: .stand, frame: 0)
        case .object(let id):
            guard let o = world.objects[id] else { return nil }
            return .object(o.defId)
        case .enclosure(let id):
            guard let e = world.enclosures[id] else { return nil }
            if let a = WorldQuery.animals(in: id, world: world).first {
                return .animal(species: a.speciesId, pose: .stand, frame: 0, baby: false)
            }
            return .terrain(WorldQuery.terrainMix(e, world: world).first?.0 ?? .grass, variant: 0)
        case .tile(let p):
            return .terrain(world.terrain(at: p) ?? .grass, variant: 0)
        case .fence(let e):
            guard let f = world.fence(at: e) else { return nil }
            return .fence(f.type, side: e.side, damaged: f.health < 0.4)
        }
    }
}
