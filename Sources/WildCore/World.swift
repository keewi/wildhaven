import Foundation

/// The complete, saveable state of one zoo. Everything runs on the main thread.
public final class GameWorld: Codable {
    public let width: Int
    public let height: Int
    public private(set) var terrain: [Terrain]
    public private(set) var fences: [EdgeKey: Fence] = [:]
    public private(set) var objects: [Int: PlacedObject] = [:]
    public var animals: [Int: Animal] = [:]
    public var guests: [Int: Guest] = [:]
    public var staff: [Int: Staff] = [:]
    public var enclosures: [Int: Enclosure] = [:]
    public var litter: [Int: Litter] = [:]
    public var messages: [GameMessage] = []

    public var finance: Finance
    public var clock = ZooClock()
    public var scenario: ScenarioDef
    /// The player's title for this zoo (shown in the save list; need not be unique).
    public var zooName: String = ""
    /// Stable id for this zoo's save slot, so saving overwrites only its own file.
    public var zooId: String = UUID().uuidString
    /// 0...100, recomputed by WildSim.
    public var zooRating: Double = 50
    /// Tiles where guests appear/leave. The entrance gate object sits on `entranceTile`.
    public var entranceTile: TilePos
    /// Total guests who have ever visited.
    public var totalVisitors: Int = 0
    public var goalsMet: Bool = false
    public var scenarioFailed: Bool = false
    /// Which goals are done, how long held goals have held, babies born and the medal won.
    public var progress = ScenarioProgress()

    private var nextId: Int = 1

    // Revision counters let the renderer redraw only what changed.
    public private(set) var terrainRevision: Int = 0
    public private(set) var fenceRevision: Int = 0
    public private(set) var objectRevision: Int = 0
    public var enclosureRevision: Int = 0

    // Derived indexes (not saved).
    public private(set) var objectAt: [TilePos: Int] = [:]
    public private(set) var enclosureAt: [TilePos: Int] = [:]
    /// Fence edges that are enclosure keeper gates (staff pass, animals and guests do not).
    public private(set) var gateEdges: Set<EdgeKey> = []

    public init(scenario: ScenarioDef, fill: Terrain = .grass) {
        self.width = scenario.mapWidth
        self.height = scenario.mapHeight
        self.terrain = Array(repeating: fill, count: scenario.mapWidth * scenario.mapHeight)
        self.finance = Finance(cash: scenario.startingCash)
        self.scenario = scenario
        self.entranceTile = TilePos(scenario.mapWidth / 2, scenario.mapHeight - 1)
    }

    enum CodingKeys: String, CodingKey {
        case width, height, terrain, fences, objects, animals, guests, staff, enclosures, litter, messages
        case finance, clock, scenario, zooRating, entranceTile, totalVisitors, goalsMet, scenarioFailed, nextId
        case zooName, zooId, progress
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        width = try c.decode(Int.self, forKey: .width)
        height = try c.decode(Int.self, forKey: .height)
        terrain = try c.decode([Terrain].self, forKey: .terrain)
        fences = try c.decode([EdgeKey: Fence].self, forKey: .fences)
        objects = try c.decode([Int: PlacedObject].self, forKey: .objects)
        animals = try c.decode([Int: Animal].self, forKey: .animals)
        guests = try c.decode([Int: Guest].self, forKey: .guests)
        staff = try c.decode([Int: Staff].self, forKey: .staff)
        enclosures = try c.decode([Int: Enclosure].self, forKey: .enclosures)
        litter = try c.decode([Int: Litter].self, forKey: .litter)
        messages = try c.decode([GameMessage].self, forKey: .messages)
        finance = try c.decode(Finance.self, forKey: .finance)
        clock = try c.decode(ZooClock.self, forKey: .clock)
        scenario = try c.decode(ScenarioDef.self, forKey: .scenario)
        zooRating = try c.decode(Double.self, forKey: .zooRating)
        entranceTile = try c.decode(TilePos.self, forKey: .entranceTile)
        totalVisitors = try c.decode(Int.self, forKey: .totalVisitors)
        goalsMet = try c.decode(Bool.self, forKey: .goalsMet)
        scenarioFailed = try c.decode(Bool.self, forKey: .scenarioFailed)
        nextId = try c.decode(Int.self, forKey: .nextId)
        zooName = try c.decodeIfPresent(String.self, forKey: .zooName) ?? scenario.name
        zooId = try c.decodeIfPresent(String.self, forKey: .zooId) ?? UUID().uuidString
        progress = try c.decodeIfPresent(ScenarioProgress.self, forKey: .progress) ?? ScenarioProgress()
        // Older saves: the zoo kept its own copy of the scenario, so pick up campaign info added since.
        if let current = ScenarioCatalog.def(scenario.id), scenario.campaignStep == nil {
            scenario.campaignStep = current.campaignStep
            scenario.bonusGoals = current.bonusGoals
            for (i, g) in current.goals.enumerated() where i < scenario.goals.count && scenario.goals[i].kind == g.kind {
                scenario.goals[i].reward = g.reward
            }
        }
        // Gold used to mean "finish by a date"; it now has goals of its own. A gold medal already won keeps them done.
        if let current = ScenarioCatalog.def(scenario.id), scenario.goldGoals == nil, current.goldGoals != nil {
            scenario.goldGoals = current.goldGoals
            if progress.medal == .gold {
                for i in scenario.gold.indices { progress.goldDone[i] = clock.day }
            }
        }
        if goalsMet && progress.done.count < scenario.goals.count {
            for i in scenario.goals.indices { progress.done[i] = progress.done[i] ?? clock.day }
            progress.medal = progress.medal ?? .bronze
        }
        rebuildIndexes()
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(width, forKey: .width)
        try c.encode(height, forKey: .height)
        try c.encode(terrain, forKey: .terrain)
        try c.encode(fences, forKey: .fences)
        try c.encode(objects, forKey: .objects)
        try c.encode(animals, forKey: .animals)
        try c.encode(guests, forKey: .guests)
        try c.encode(staff, forKey: .staff)
        try c.encode(enclosures, forKey: .enclosures)
        try c.encode(litter, forKey: .litter)
        try c.encode(messages, forKey: .messages)
        try c.encode(finance, forKey: .finance)
        try c.encode(clock, forKey: .clock)
        try c.encode(scenario, forKey: .scenario)
        try c.encode(zooRating, forKey: .zooRating)
        try c.encode(entranceTile, forKey: .entranceTile)
        try c.encode(totalVisitors, forKey: .totalVisitors)
        try c.encode(zooName, forKey: .zooName)
        try c.encode(zooId, forKey: .zooId)
        try c.encode(progress, forKey: .progress)
        try c.encode(goalsMet, forKey: .goalsMet)
        try c.encode(scenarioFailed, forKey: .scenarioFailed)
        try c.encode(nextId, forKey: .nextId)
    }

    // MARK: Ids & messages

    public func makeId() -> Int {
        defer { nextId += 1 }
        return nextId
    }

    public func post(_ text: String, kind: GameMessage.Kind = .info, subject: EntityRef? = nil) {
        messages.append(GameMessage(id: makeId(), day: clock.day, kind: kind, text: text, subject: subject))
        if messages.count > 200 { messages.removeFirst(messages.count - 200) }
    }

    // MARK: Terrain

    public func inBounds(_ p: TilePos) -> Bool { p.x >= 0 && p.y >= 0 && p.x < width && p.y < height }

    public func terrain(at p: TilePos) -> Terrain? {
        inBounds(p) ? terrain[p.y * width + p.x] : nil
    }

    public func setTerrain(_ t: Terrain, at p: TilePos) {
        guard inBounds(p) else { return }
        let i = p.y * width + p.x
        if terrain[i] != t {
            terrain[i] = t
            terrainRevision += 1
        }
    }

    public func isPath(_ p: TilePos) -> Bool { terrain(at: p) == .path }

    // MARK: Fences

    public func fence(at e: EdgeKey) -> Fence? { fences[e] }

    public func fence(between a: TilePos, _ b: TilePos) -> Fence? {
        guard let e = EdgeKey.between(a, b) else { return nil }
        return fences[e]
    }

    public func setFence(_ f: Fence?, at e: EdgeKey) {
        fences[e] = f
        fenceRevision += 1
    }

    /// Update fence health without bumping the revision on every tiny decay step;
    /// the revision only changes when the fence crosses the "damaged" or "broken" thresholds.
    public func setFenceHealth(_ health: Double, at e: EdgeKey) {
        guard var f = fences[e] else { return }
        let before = Self.fenceVisualState(f.health)
        f.health = max(0, min(1, health))
        fences[e] = f
        if Self.fenceVisualState(f.health) != before { fenceRevision += 1 }
    }

    /// 0 = fine, 1 = damaged (< 0.4), 2 = broken.
    public static func fenceVisualState(_ h: Double) -> Int { h <= 0 ? 2 : (h < 0.4 ? 1 : 0) }

    /// True if an intact fence blocks movement between two adjacent tiles.
    public func isBlocked(_ a: TilePos, _ b: TilePos) -> Bool {
        if let f = fence(between: a, b), !f.isBroken { return true }
        return false
    }

    // MARK: Objects

    public func object(at p: TilePos) -> PlacedObject? {
        guard let id = objectAt[p] else { return nil }
        return objects[id]
    }

    public func addObject(_ o: PlacedObject) {
        objects[o.id] = o
        for t in o.tiles { objectAt[t] = o.id }
        objectRevision += 1
    }

    public func removeObject(_ id: Int) {
        guard let o = objects.removeValue(forKey: id) else { return }
        for t in o.tiles where objectAt[t] == id { objectAt[t] = nil }
        objectRevision += 1
    }

    public func objects(in category: ObjectCategory) -> [PlacedObject] {
        objects.values.filter { $0.def?.category == category }
    }

    // MARK: Enclosures

    public func enclosure(at p: TilePos) -> Enclosure? {
        guard let id = enclosureAt[p] else { return nil }
        return enclosures[id]
    }

    /// Replace all enclosures (called by WildSim after fences or terrain change).
    public func setEnclosures(_ list: [Enclosure]) {
        enclosures = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        rebuildEnclosureIndex()
        enclosureRevision += 1
    }

    public func rebuildIndexes() {
        objectAt = [:]
        for o in objects.values { for t in o.tiles { objectAt[t] = o.id } }
        rebuildEnclosureIndex()
    }

    private func rebuildEnclosureIndex() {
        enclosureAt = [:]
        for e in enclosures.values { for t in e.tiles { enclosureAt[t] = e.id } }
        gateEdges = Set(enclosures.values.compactMap(\.gate))
    }

    // MARK: Walkability

    /// Guests walk only on path tiles, never through intact fences.
    public func guestCanStep(from a: TilePos, to b: TilePos) -> Bool {
        isPath(b) && !isBlocked(a, b)
    }

    /// Staff walk on any land tile, but cross an intact fence only through an enclosure's keeper gate.
    public func staffCanStep(from a: TilePos, to b: TilePos) -> Bool {
        guard let t = terrain(at: b) else { return false }
        if a != b, isBlocked(a, b), let e = EdgeKey.between(a, b), !gateEdges.contains(e) { return false }
        if t == .water { return false }
        if let o = object(at: b), let c = o.def?.category, c.isGuestBuilding { return false }
        return true
    }

    /// Animals stay on their side of fences; only swimmers enter water.
    public func animalCanStep(from a: TilePos, to b: TilePos, species: SpeciesDef) -> Bool {
        guard let t = terrain(at: b) else { return false }
        if isBlocked(a, b) { return false }
        if t == .water && !species.swims { return false }
        if t == .path { return false }
        if let o = object(at: b), let c = o.def?.category, c != .scenery && c != .enrichment && c != .shelter { return false }
        return true
    }

    // MARK: Queries

    public var activeGuests: [Guest] { guests.values.filter { $0.state != .gone } }

    public var averageAnimalHappiness: Double {
        let a = animals.values
        guard !a.isEmpty else { return 0 }
        return a.map(\.happiness).reduce(0, +) / Double(a.count)
    }

    public var exhibitedSpecies: Set<String> {
        Set(animals.values.filter { $0.enclosureId != nil }.map(\.speciesId))
    }
}

public extension GameWorld {
    /// The kinds of feeder (object def ids) standing in an enclosure.
    func feederIds(in e: Enclosure) -> [String] {
        Set(e.tiles.compactMap { t -> String? in
            guard let o = object(at: t), o.def?.category == .feeder else { return nil }
            return o.defId
        }).sorted()
    }

    /// The emptiest feeder in an enclosure (nil if it has none).
    func lowestFeeder(in e: Enclosure) -> (id: String, level: Double)? {
        feederIds(in: e).map { ($0, e.food($0)) }.min { $0.1 < $1.1 }
    }
}

public extension GameWorld {
    /// How far (in tiles) a species' body reaches from its feet; bigger animals keep further from fences.
    static func fenceClearance(_ species: String, baby: Bool) -> Double {
        if baby { return 0.5 }
        switch species {
        case "elephant": return 0.72
        case "hippo": return 0.68
        case "polarBear": return 0.64
        case "giraffe": return 0.62
        case "zebra", "lion", "kangaroo": return 0.58
        default: return 0.5
        }
    }

    /// Where an animal's body actually is: its position pushed away from intact fences on its tile's sides,
    /// so big bodies don't poke through. Drawing, dung and clicks all use this.
    func bodyPosition(of a: Animal) -> Vec2 {
        if a.state == .escaped { return a.pos }
        let m = Self.fenceClearance(a.speciesId, baby: a.isBaby)
        guard m > 0.5 else { return a.pos }
        let p = a.pos, t = p.tile
        var fx = p.x - Double(t.x), fy = p.y - Double(t.y)
        func fenced(_ e: EdgeKey) -> Bool { fences[e].map { !$0.isBroken } ?? false }
        let w = fenced(EdgeKey(t.x, t.y, .west)), e = fenced(EdgeKey(t.x + 1, t.y, .west))
        let n = fenced(EdgeKey(t.x, t.y, .north)), s = fenced(EdgeKey(t.x, t.y + 1, .north))
        if w && !e { fx = max(fx, m) } else if e && !w { fx = min(fx, 1 - m) }
        if n && !s { fy = max(fy, m) } else if s && !n { fy = min(fy, 1 - m) }
        return Vec2(Double(t.x) + fx, Double(t.y) + fy)
    }
}

// MARK: - Scenario outcome

public extension GameWorld {
    /// True when a failed scenario failed because its deadline passed (otherwise it was debt).
    var failedOnTime: Bool {
        guard scenarioFailed, let d = scenario.deadlineDays else { return false }
        return clock.day >= d
    }
}

// MARK: - Fence strength

public extension FenceType {
    /// What to build for a species that needs at least `strength` ("a stone wall").
    static func needed(_ strength: Int) -> String {
        switch strength {
        case ...1: return "any fence"
        case 2: return "a chain-link fence, glass barrier or stone wall"
        default: return "a stone wall"
        }
    }
}

public extension GameWorld {
    /// The weakest intact fence on an enclosure's boundary (nil if it has none).
    func weakestFence(of enc: Enclosure) -> FenceType? {
        var weakest: FenceType?
        for t in enc.tiles {
            for n in t.neighbors4 where !enc.tiles.contains(n) {
                guard let f = fence(between: t, n) else { continue }
                if weakest == nil || f.type.strength < weakest!.strength { weakest = f.type }
            }
        }
        return weakest
    }
}


/// A zoo's progress through its scenario.
public struct ScenarioProgress: Codable, Sendable, Hashable {
    /// Goal index → game day it was completed.
    public var done: [Int: Double] = [:]
    public var bonusDone: [Int: Double] = [:]
    /// Goal index → days it has stayed met so far (for goals that must hold).
    public var held: [Int: Double] = [:]
    public var bonusHeld: [Int: Double] = [:]
    public var goldDone: [Int: Double] = [:]
    public var goldHeld: [Int: Double] = [:]
    public var babiesBorn = 0
    public var wonDay: Double?
    public var medal: Medal?
    /// The guided lesson's current step (First steps only); nil once finished or skipped, or in other scenarios.
    public var lessonStep: Int?

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        done = try c.decodeIfPresent([Int: Double].self, forKey: .done) ?? [:]
        bonusDone = try c.decodeIfPresent([Int: Double].self, forKey: .bonusDone) ?? [:]
        held = try c.decodeIfPresent([Int: Double].self, forKey: .held) ?? [:]
        bonusHeld = try c.decodeIfPresent([Int: Double].self, forKey: .bonusHeld) ?? [:]
        goldDone = try c.decodeIfPresent([Int: Double].self, forKey: .goldDone) ?? [:]
        goldHeld = try c.decodeIfPresent([Int: Double].self, forKey: .goldHeld) ?? [:]
        babiesBorn = try c.decodeIfPresent(Int.self, forKey: .babiesBorn) ?? 0
        wonDay = try c.decodeIfPresent(Double.self, forKey: .wonDay)
        medal = try c.decodeIfPresent(Medal.self, forKey: .medal)
        lessonStep = try c.decodeIfPresent(Int.self, forKey: .lessonStep)
    }

    /// Goal index → day completed, for one tier.
    public func done(_ t: GoalTier) -> [Int: Double] {
        switch t { case .bronze: return done; case .silver: return bonusDone; case .gold: return goldDone }
    }

    public func held(_ t: GoalTier) -> [Int: Double] {
        switch t { case .bronze: return held; case .silver: return bonusHeld; case .gold: return goldHeld }
    }

    public mutating func setDone(_ t: GoalTier, _ i: Int, _ day: Double) {
        switch t { case .bronze: done[i] = day; case .silver: bonusDone[i] = day; case .gold: goldDone[i] = day }
    }

    public mutating func setHeld(_ t: GoalTier, _ i: Int, _ v: Double?) {
        switch t { case .bronze: held[i] = v; case .silver: bonusHeld[i] = v; case .gold: goldHeld[i] = v }
    }
}

public extension GameWorld {
    /// True once every goal of `tier` is done (false for an empty tier above bronze).
    func tierComplete(_ t: GoalTier) -> Bool {
        let gs = scenario.goals(t)
        if t != .bronze && gs.isEmpty { return false }
        return gs.indices.allSatisfy { progress.done(t)[$0] != nil }
    }

    /// The current value a goal is measured against.
    func goalValue(_ kind: ScenarioGoal.Kind) -> Double {
        switch kind {
        case .zooRating: return zooRating
        case .guestsInZoo: return Double(activeGuests.count)
        case .cash: return finance.cash
        case .speciesCount: return Double(exhibitedSpecies.count)
        case .animalHappiness: return averageAnimalHappiness * 100
        case .totalVisitors: return Double(totalVisitors)
        case .monthlyProfit:
            guard let m = finance.history.last else { return 0 }
            return m.ledger.reduce(0) { $0 + ($1.key.isIncome ? $1.value : -$1.value) }
        case .standSales:
            let now = finance.thisMonth[.concessions] ?? 0
            return max(now, finance.history.last?.ledger[.concessions] ?? 0)
        case .babiesBorn: return Double(progress.babiesBorn)
        case .animalCount: return Double(animals.values.filter { $0.state != .escaped }.count)
        }
    }

    /// The medal earned so far: bronze for every main goal, silver adds the silver goals, gold adds the gold goals.
    func medalIfWonNow() -> Medal? {
        guard tierComplete(.bronze) else { return nil }
        guard tierComplete(.silver) else { return .bronze }
        return tierComplete(.gold) ? .gold : .silver
    }
}
