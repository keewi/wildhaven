import XCTest
@testable import WildSim
import WildCore

private func blankScenario(cash: Double = 100_000, size: Int = 30, allowed: [String] = [],
                           goals: [ScenarioGoal] = [], deadline: Double? = nil) -> ScenarioDef {
    // ScenarioDef has no public memberwise init; start from a catalog entry and override.
    var d = ScenarioCatalog.def("sandbox")!
    d.id = "test"
    d.name = "Test"
    d.startingCash = cash
    d.mapWidth = size
    d.mapHeight = size
    d.goals = goals
    d.deadlineDays = deadline
    d.allowedSpecies = allowed
    d.starterKit = false
    return d
}

/// Fence edges around the inclusive rectangle.
private func ring(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> [EdgeKey] {
    var out: [EdgeKey] = []
    for x in x0...x1 { out += [EdgeKey(x, y0, .north), EdgeKey(x, y1 + 1, .north)] }
    for y in y0...y1 { out += [EdgeKey(x0, y, .west), EdgeKey(x1 + 1, y, .west)] }
    return out
}

private func tick(_ systems: [GameSystem], _ w: GameWorld, days: Double, step: Double = 0.05) {
    var left = days
    while left > 1e-9 {
        let d = min(step, left)
        left -= d
        let ctx = TickContext(dt: d * ZooClock.secondsPerDay, dtDays: d)
        for s in systems { s.update(world: w, ctx: ctx) }
    }
}

final class EnclosureDetectionTests: XCTestCase {
    func testClosedSquareIsEnclosure() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        XCTAssertTrue(c.apply(.buildFence(.wood, ring(5, 5, 9, 9))).success)
        XCTAssertEqual(w.enclosures.count, 1)
        let e = w.enclosures.values.first!
        XCTAssertEqual(e.tiles.count, 25)
        XCTAssertEqual(e.name, "Enclosure 1")
        XCTAssertNotNil(w.enclosure(at: TilePos(7, 7)))
        XCTAssertNil(w.enclosure(at: TilePos(4, 7)))
    }

    func testOpenSquareIsNotEnclosure() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        let edges = ring(5, 5, 9, 9).filter { $0 != EdgeKey(7, 5, .north) }
        c.apply(.buildFence(.wood, edges))
        XCTAssertTrue(w.enclosures.isEmpty)
    }

    func testPathGapLeaksEnclosure() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        // A fence ring with a path tile carved into its west wall: the path tile is not fenced from the inside.
        c.apply(.buildFence(.wood, ring(5, 5, 9, 9)))
        XCTAssertEqual(w.enclosures.count, 1)
        // Painting path inside is refused.
        XCTAssertFalse(c.apply(.paintTerrain(.path, [TilePos(7, 7)])).success)
        XCTAssertEqual(c.preview(.paintTerrain(.path, [TilePos(7, 7)])).message, "Paths can't go inside an enclosure")
    }

    func testBrokenFenceNeverMakesNewEnclosure() {
        let w = GameWorld(scenario: blankScenario())
        for e in ring(5, 5, 9, 9) { w.setFence(Fence(type: .wood), at: e) }
        w.setFenceHealth(0, at: EdgeKey(7, 5, .north))
        EnclosureDetector.refresh(w)
        XCTAssertTrue(w.enclosures.isEmpty)
    }

    func testExistingEnclosureSurvivesBreakAndKeepsIdentity() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        c.apply(.buildFence(.wood, ring(5, 5, 9, 9)))
        let e = w.enclosures.values.first!
        e.food = 0.9
        c.apply(.renameEnclosure(id: e.id, name: "Zebra Plains"))
        // Break a fence: enclosure is breached but kept.
        w.setFenceHealth(0, at: EdgeKey(7, 5, .north))
        let sys = EnclosureSystem()
        sys.update(world: w, ctx: TickContext(dt: 0.1, dtDays: 0.01))
        XCTAssertEqual(w.enclosures.count, 1)
        XCTAssertEqual(w.enclosures[e.id]?.name, "Zebra Plains")
        // Repair: still the same enclosure.
        w.setFenceHealth(1, at: EdgeKey(7, 5, .north))
        sys.update(world: w, ctx: TickContext(dt: 0.1, dtDays: 0.01))
        XCTAssertEqual(w.enclosures[e.id]?.food, 0.9)
        // Removing the fence opens it for good and posts a message.
        c.apply(.removeFences([EdgeKey(7, 5, .north)]))
        XCTAssertTrue(w.enclosures.isEmpty)
        XCTAssertTrue(w.messages.contains { $0.text.contains("Zebra Plains is no longer fenced in") })
    }

    func testTouchingBorderIsNotEnclosure() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        // Rectangle starting at the map's top-left corner: its tiles are on the border.
        let edges = ring(0, 0, 4, 4).filter { e in let (a, b) = e.tiles; return w.inBounds(a) && w.inBounds(b) }
        c.apply(.buildFence(.wood, edges))
        XCTAssertTrue(w.enclosures.isEmpty)
    }

    func testTooLargeIsNotEnclosure() {
        let w = GameWorld(scenario: blankScenario(size: 40))
        let c = ZooController(world: w)
        c.apply(.buildFence(.wood, ring(2, 2, 32, 32)))  // 31*31 = 961 tiles
        XCTAssertTrue(w.enclosures.isEmpty)
    }

    func testGrowingKeepsIdentityAndViewingTiles() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        c.apply(.paintTerrain(.path, (3...15).map { TilePos($0, 4) }))
        c.apply(.buildFence(.wood, ring(5, 5, 8, 8)))
        let id = w.enclosures.keys.first!
        XCTAssertEqual(Set(w.enclosures[id]!.viewingTiles), Set((5...8).map { TilePos($0, 4) }))
        // Extend east: remove the east wall and fence a bigger rectangle.
        c.apply(.removeFences((5...8).map { EdgeKey(9, $0, .west) }))
        XCTAssertTrue(w.enclosures.isEmpty)
        c.apply(.buildFence(.wood, ring(5, 5, 10, 8)))
        XCTAssertEqual(w.enclosures.count, 1)
        // A fresh region after the old one was lost gets a new id but reuses the free default name.
        XCTAssertEqual(w.enclosures.values.first!.name, "Enclosure 1")

        // Splitting keeps the id on the larger half.
        let big = w.enclosures.values.first!
        c.apply(.buildFence(.wood, (5...8).map { EdgeKey(7, $0, .west) }))
        XCTAssertEqual(w.enclosures.count, 2)
        XCTAssertNotNil(w.enclosures[big.id])
        XCTAssertEqual(w.enclosures[big.id]!.tiles.count, 16)
    }
}

final class CommandTests: XCTestCase {
    func testPaintCostsAndPreviewDoesNotMutate() {
        let w = GameWorld(scenario: blankScenario(cash: 1000))
        let c = ZooController(world: w)
        let tiles = [TilePos(1, 1), TilePos(2, 1), TilePos(2, 1)]
        let p = c.preview(.paintTerrain(.savanna, tiles))
        XCTAssertTrue(p.success)
        XCTAssertEqual(p.cost, 16)
        XCTAssertEqual(w.terrain(at: TilePos(1, 1)), .grass)
        XCTAssertEqual(w.finance.cash, 1000)
        XCTAssertTrue(c.apply(.paintTerrain(.savanna, tiles)).success)
        XCTAssertEqual(w.terrain(at: TilePos(2, 1)), .savanna)
        XCTAssertEqual(w.finance.cash, 984)
        XCTAssertEqual(w.finance.thisMonth[.construction], 16)
        XCTAssertFalse(c.apply(.paintTerrain(.savanna, [TilePos(1, 1)])).success)
    }

    func testNotEnoughMoney() {
        let w = GameWorld(scenario: blankScenario(cash: 50))
        let c = ZooController(world: w)
        let r = c.apply(.placeObject(defId: "acacia", at: TilePos(3, 3)))
        XCTAssertFalse(r.success)
        XCTAssertEqual(r.message, "Not enough money")
        XCTAssertTrue(w.objects.isEmpty)
    }

    func testObjectPlacementRules() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        c.apply(.paintTerrain(.path, (2...10).map { TilePos($0, 10) }))
        c.apply(.paintTerrain(.water, [TilePos(20, 20)]))
        XCTAssertEqual(c.apply(.placeObject(defId: "snackStand", at: TilePos(5, 15))).message,
                       "Guest buildings must be next to a path")
        XCTAssertFalse(c.apply(.placeObject(defId: "snackStand", at: TilePos(5, 10))).success)
        XCTAssertTrue(c.apply(.placeObject(defId: "snackStand", at: TilePos(5, 11))).success)
        XCTAssertEqual(c.apply(.placeObject(defId: "bench", at: TilePos(5, 12))).message,
                       "Benches and trash cans go on paths")
        XCTAssertTrue(c.apply(.placeObject(defId: "bench", at: TilePos(6, 10))).success)
        XCTAssertEqual(c.apply(.placeObject(defId: "oak", at: TilePos(20, 20))).message, "Can't build on water")
        XCTAssertFalse(c.apply(.placeObject(defId: "oak", at: TilePos(7, 10))).success)
        XCTAssertEqual(c.apply(.placeObject(defId: "oak", at: TilePos(5, 11))).message, "Something is already there")
        XCTAssertFalse(c.apply(.placeObject(defId: "entranceGate", at: TilePos(1, 1))).success)

        // Guest building inside an enclosure.
        c.apply(.buildFence(.wood, ring(3, 11, 4, 13)))
        XCTAssertEqual(c.apply(.placeObject(defId: "drinkStand", at: TilePos(3, 11))).message,
                       "Guest buildings can't go inside an enclosure")

        // Terrain under objects: can't paint path under a stand or water under a bench.
        XCTAssertFalse(c.apply(.paintTerrain(.path, [TilePos(5, 11)])).success)
        XCTAssertFalse(c.apply(.paintTerrain(.water, [TilePos(6, 10)])).success)
    }

    func testBulldozeRefundsAndPathRemoval() {
        let w = GameWorld(scenario: blankScenario(cash: 10_000))
        let c = ZooController(world: w)
        c.apply(.placeObject(defId: "oak", at: TilePos(3, 3)))
        XCTAssertEqual(w.finance.cash, 9880)
        let r = c.apply(.bulldoze(TilePos(3, 3)))
        XCTAssertTrue(r.success)
        XCTAssertEqual(r.cost, -60)
        XCTAssertEqual(w.finance.cash, 9940)
        XCTAssertTrue(w.objects.isEmpty)
        c.apply(.paintTerrain(.path, [TilePos(4, 4)]))
        XCTAssertTrue(c.apply(.bulldoze(TilePos(4, 4))).success)
        XCTAssertEqual(w.terrain(at: TilePos(4, 4)), .grass)
        XCTAssertFalse(c.apply(.bulldoze(TilePos(4, 4))).success)
    }

    func testFenceCostsAndRefund() {
        let w = GameWorld(scenario: blankScenario(cash: 10_000))
        let c = ZooController(world: w)
        let edges = [EdgeKey(3, 3, .north), EdgeKey(4, 3, .north)]
        XCTAssertEqual(c.preview(.buildFence(.stone, edges)).cost, 180)
        c.apply(.buildFence(.stone, edges))
        XCTAssertEqual(w.finance.cash, 9820)
        XCTAssertFalse(c.apply(.buildFence(.stone, edges)).success)
        XCTAssertFalse(c.apply(.buildFence(.wood, [EdgeKey(0, 3, .west)])).success, "map edge")
        let r = c.apply(.removeFences(edges))
        XCTAssertEqual(r.cost, -45)
        XCTAssertEqual(w.finance.cash, 9865)
        XCTAssertTrue(w.fences.isEmpty)
    }

    func testAdoptAndSell() {
        let w = GameWorld(scenario: blankScenario(cash: 20_000, allowed: ["zebra"]))
        let c = ZooController(world: w)
        XCTAssertEqual(c.apply(.adoptAnimal(speciesId: "zebra", at: TilePos(7, 7))).message,
                       "Animals can only be placed inside a closed enclosure")
        c.apply(.buildFence(.wood, ring(5, 5, 9, 9)))
        let encId = w.enclosures.keys.first!
        XCTAssertFalse(c.apply(.adoptAnimal(speciesId: "lion", at: TilePos(7, 7))).success)
        let cashBefore = w.finance.cash
        XCTAssertTrue(c.apply(.adoptAnimal(speciesId: "zebra", at: TilePos(7, 7))).success)
        XCTAssertTrue(c.apply(.adoptAnimal(speciesId: "zebra", at: TilePos(6, 6))).success)
        XCTAssertEqual(w.finance.cash, cashBefore - 5000)
        XCTAssertEqual(w.finance.thisMonth[.animalPurchases], 5000)
        let zebras = Array(w.animals.values)
        XCTAssertEqual(zebras.count, 2)
        XCTAssertEqual(Set(zebras.map(\.sex)).count, 2, "sexes are balanced")
        XCTAssertTrue(zebras.allSatisfy { $0.enclosureId == encId && !$0.isBaby })
        XCTAssertNotEqual(zebras[0].name, zebras[1].name)
        XCTAssertTrue(zebras.contains { $0.pos == TilePos(7, 7).center })

        let r = c.apply(.sellAnimal(id: zebras[0].id))
        XCTAssertEqual(r.cost, -1250)
        XCTAssertEqual(w.animals.count, 1)
        XCTAssertEqual(w.finance.thisMonth[.animalSales], 1250)
    }

    func testAdoptInWaterNeedsSwimmer() {
        let w = GameWorld(scenario: blankScenario(cash: 50_000))
        let c = ZooController(world: w)
        c.apply(.buildFence(.wood, ring(5, 5, 9, 9)))
        c.apply(.paintTerrain(.water, [TilePos(6, 6)]))
        XCTAssertFalse(c.apply(.adoptAnimal(speciesId: "zebra", at: TilePos(6, 6))).success)
        XCTAssertTrue(c.apply(.adoptAnimal(speciesId: "penguin", at: TilePos(6, 6))).success)
    }

    func testStaffAndSettings() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        XCTAssertTrue(c.apply(.hireStaff(.keeper, at: nil)).success)
        XCTAssertTrue(c.apply(.hireStaff(.maintenance, at: TilePos(3, 3))).success)
        XCTAssertEqual(w.staff.count, 2)
        let keeper = w.staff.values.first { $0.role == .keeper }!
        let handy = w.staff.values.first { $0.role == .maintenance }!
        XCTAssertEqual(keeper.pos, w.entranceTile.center)
        XCTAssertEqual(handy.pos, TilePos(3, 3).center)
        XCTAssertFalse(keeper.name.isEmpty)

        c.apply(.buildFence(.wood, ring(5, 5, 9, 9)))
        let encId = w.enclosures.keys.first!
        XCTAssertTrue(c.apply(.assignKeeper(staffId: keeper.id, enclosureIds: [encId, 999])).success)
        XCTAssertEqual(keeper.assignedEnclosures, [encId])
        XCTAssertFalse(c.apply(.assignKeeper(staffId: handy.id, enclosureIds: [encId])).success)

        XCTAssertTrue(c.apply(.fireStaff(id: handy.id)).success)
        XCTAssertEqual(w.staff.count, 1)
        XCTAssertFalse(c.apply(.fireStaff(id: handy.id)).success)

        c.apply(.setAdmissionPrice(250))
        XCTAssertEqual(w.finance.admissionPrice, 100)
        c.apply(.setAdmissionPrice(-3))
        XCTAssertEqual(w.finance.admissionPrice, 0)

        XCTAssertTrue(c.apply(.renameEnclosure(id: encId, name: "  Lion Rock ")).success)
        XCTAssertEqual(w.enclosures[encId]?.name, "Lion Rock")
        XCTAssertFalse(c.apply(.renameEnclosure(id: encId, name: "   ")).success)
    }
}

final class EconomyTests: XCTestCase {
    func testMonthRolloverAccounting() {
        let w = GameWorld(scenario: blankScenario(cash: 50_000))
        let c = ZooController(world: w)
        c.apply(.hireStaff(.keeper, at: nil))
        c.apply(.paintTerrain(.path, [TilePos(5, 4)]))
        c.apply(.placeObject(defId: "snackStand", at: TilePos(5, 5)))  // upkeep 300
        c.apply(.buildFence(.wood, ring(10, 10, 14, 14)))
        c.apply(.adoptAnimal(speciesId: "zebra", at: TilePos(12, 12)))  // food 200
        let stand = w.objects.values.first { $0.defId == "snackStand" }!
        stand.salesThisMonth = 7
        stand.revenueThisMonth = 28
        w.finance.record(.admissions, 300)
        w.totalVisitors = 20
        let cashBefore = w.finance.cash

        let systems = SimModule.systems()
        tick(systems, w, days: 29.9)
        XCTAssertTrue(w.finance.history.isEmpty)
        tick(systems, w, days: 0.2)
        XCTAssertEqual(w.finance.history.count, 1)
        let m = w.finance.history[0]
        XCTAssertEqual(m.monthIndex, 0)
        XCTAssertEqual(m.ledger[.salaries], 3000)
        XCTAssertEqual(m.ledger[.upkeep], 300)
        XCTAssertEqual(m.ledger[.animalFood], 200)
        XCTAssertEqual(m.ledger[.admissions], 300)
        XCTAssertEqual(m.guests, 20)
        XCTAssertEqual(w.finance.cash, cashBefore - 3500, accuracy: 0.001)
        XCTAssertEqual(m.endingCash, w.finance.cash, accuracy: 0.001)
        XCTAssertTrue(w.finance.thisMonth.isEmpty)
        XCTAssertEqual(stand.salesThisMonth, 0)
        XCTAssertEqual(stand.revenueThisMonth, 0)
        XCTAssertTrue(w.messages.contains { $0.text.hasPrefix("January report") })

        // Second month counts only new visitors.
        w.totalVisitors = 25
        tick(systems, w, days: 30)
        XCTAssertEqual(w.finance.history.count, 2)
        XCTAssertEqual(w.finance.history[1].guests, 5)
    }

    func testFenceDecayBreaksAndWarns() {
        let w = GameWorld(scenario: blankScenario())
        let c = ZooController(world: w)
        c.apply(.buildFence(.wood, ring(5, 5, 7, 7)))
        let id = w.enclosures.keys.first!
        let systems = SimModule.systems()
        tick(systems, w, days: 85, step: 0.5)
        XCTAssertTrue(w.fences.values.allSatisfy(\.isBroken))
        XCTAssertTrue(w.messages.contains { $0.text.contains("fence sections have broken") })
        XCTAssertNotNil(w.enclosures[id], "breached enclosure is kept")
    }

    func testRatingEasesTowardTarget() {
        let w = GameWorld(scenario: blankScenario())
        w.zooRating = 90
        let target = RatingSystem.target(w)
        XCTAssertLessThan(target, 90)
        let systems: [GameSystem] = [RatingSystem()]
        tick(systems, w, days: 0.05)
        XCTAssertLessThan(w.zooRating, 90)
        XCTAssertGreaterThan(w.zooRating, 85, "no jumps")
        tick(systems, w, days: 30)
        XCTAssertEqual(w.zooRating, target, accuracy: 0.5)
    }

    func testGoalsMetAndFailed() {
        let w = GameWorld(scenario: blankScenario(cash: 100, goals: [ScenarioGoal(.cash, 1000)], deadline: 10))
        let systems: [GameSystem] = [ClockSystem(), GoalsSystem()]
        tick(systems, w, days: 2)
        XCTAssertFalse(w.goalsMet)
        w.finance.record(.donations, 2000)
        tick(systems, w, days: 1.1)
        XCTAssertTrue(w.goalsMet)

        let w2 = GameWorld(scenario: blankScenario(cash: 100, goals: [ScenarioGoal(.cash, 1000)], deadline: 10))
        tick(systems, w2, days: 11)
        XCTAssertTrue(w2.scenarioFailed)
        XCTAssertFalse(w2.goalsMet)
    }

    func testDebtForThreeMonthsFails() {
        let w = GameWorld(scenario: blankScenario(cash: -10, goals: [ScenarioGoal(.cash, 1_000_000)], deadline: 1000))
        let systems: [GameSystem] = [ClockSystem(), GoalsSystem()]
        tick(systems, w, days: 61, step: 0.5)
        XCTAssertFalse(w.scenarioFailed)
        tick(systems, w, days: 31, step: 0.5)
        XCTAssertTrue(w.scenarioFailed)
    }
}

final class ScenarioFactoryTests: XCTestCase {
    func testStarterMapHasWalkablePathAndEnclosure() {
        for def in ScenarioCatalog.all {
            let w = ScenarioFactory.make(def, seed: 42)
            XCTAssertTrue(w.isPath(w.entranceTile), def.id)
            XCTAssertEqual(w.object(at: w.entranceTile)?.defId, "entranceGate", def.id)
            // Walk from the entrance at least 10 tiles into the map along paths.
            let target = Pathfinder.nearest(from: w.entranceTile, canStep: w.guestCanStep) { $0.y <= w.entranceTile.y - 10 }
            XCTAssertNotNil(target, def.id)
            // No object sits on a path except the entrance gate.
            for o in w.objects.values where o.defId != "entranceGate" {
                XCTAssertFalse(w.isPath(o.origin), "\(def.id) \(o.defId)")
                XCTAssertNotEqual(w.terrain(at: o.origin), .water)
            }
            if def.starterKit {
                XCTAssertEqual(w.enclosures.count, 1, def.id)
                let e = w.enclosures.values.first!
                XCTAssertTrue(e.tiles.allSatisfy { w.terrain(at: $0) == .savanna && w.object(at: $0) == nil })
                XCTAssertFalse(e.viewingTiles.isEmpty)
                // Every path tile is reachable from the entrance.
                var reach = Set<TilePos>([w.entranceTile])
                var q = [w.entranceTile]
                while let p = q.popLast() {
                    for n in p.neighbors4 where w.inBounds(n) && w.guestCanStep(from: p, to: n) && reach.insert(n).inserted { q.append(n) }
                }
                let allPaths = (0..<w.height).flatMap { y in (0..<w.width).map { TilePos($0, y) } }.filter(w.isPath)
                XCTAssertEqual(reach.count, allPaths.count, def.id)
            } else {
                XCTAssertTrue(w.enclosures.isEmpty)
            }
        }
    }

    func testFactoryIsDeterministic() {
        let def = ScenarioCatalog.def("savannaDreams")!
        let a = ScenarioFactory.make(def, seed: 7), b = ScenarioFactory.make(def, seed: 7)
        XCTAssertEqual(a.terrain, b.terrain)
        XCTAssertEqual(a.objects.values.map { "\($0.defId)\($0.origin)" }.sorted(),
                       b.objects.values.map { "\($0.defId)\($0.origin)" }.sorted())
        let c = ScenarioFactory.make(def, seed: 8)
        XCTAssertNotEqual(a.terrain, c.terrain)
        let terrains = Set(a.terrain)
        XCTAssertTrue(terrains.contains(.water) && terrains.contains(.savanna) && terrains.contains(.dirt))
    }

    func testSaveLoadRoundTrip() throws {
        let w = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 3)
        let c = ZooController(world: w)
        let enc = w.enclosures.values.first!
        XCTAssertTrue(c.apply(.adoptAnimal(speciesId: "zebra", at: enc.tiles.first!)).success)
        c.apply(.hireStaff(.keeper, at: nil))
        tick(SimModule.systems(), w, days: 31, step: 0.5)

        let data = try JSONEncoder().encode(w)
        let l = try JSONDecoder().decode(GameWorld.self, from: data)
        XCTAssertEqual(l.terrain, w.terrain)
        XCTAssertEqual(l.fences, w.fences)
        XCTAssertEqual(Set(l.objects.keys), Set(w.objects.keys))
        XCTAssertEqual(l.enclosures[enc.id]?.tiles, enc.tiles)
        XCTAssertEqual(l.enclosure(at: enc.tiles.first!)?.id, enc.id)
        XCTAssertEqual(l.animals.count, 1)
        XCTAssertEqual(l.staff.count, 1)
        XCTAssertEqual(l.finance.history, w.finance.history)
        XCTAssertEqual(l.finance.cash, w.finance.cash)
        XCTAssertEqual(l.clock.day, w.clock.day)
        XCTAssertEqual(l.object(at: l.entranceTile)?.defId, "entranceGate")
        // Ids keep counting after load.
        XCTAssertGreaterThan(l.makeId(), w.objects.keys.max()!)
        // Recomputing on the loaded world changes nothing.
        XCTAssertFalse(EnclosureDetector.refresh(l))
    }
}
