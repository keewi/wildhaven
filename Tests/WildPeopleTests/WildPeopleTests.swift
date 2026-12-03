import XCTest
@testable import WildPeople
import WildCore

/// A small hand-built zoo:
///
///   - 20×20 grass, entrance at (10,19).
///   - Main path: column x=10 from y=3 to y=19; side path: row y=12 from x=4 to x=10.
///   - Enclosure: x 11...14, y 4...8, fenced (wood), viewed from path tiles (10,4...8). Two zebras inside.
///   - Snack stand (9,14), drink stand (11,16), restroom (9,17), trash can on path (10,15), bench on path (6,12).
final class PeopleTestZoo {
    let world: GameWorld
    let enclosure: Enclosure
    let snack: PlacedObject
    let drink: PlacedObject
    let restroom: PlacedObject
    let trashCan: PlacedObject
    let bench: PlacedObject

    init(animals: Bool = true) {
        var sc = ScenarioCatalog.def("sandbox")!
        sc.mapWidth = 20
        sc.mapHeight = 20
        sc.startingCash = 10_000
        world = GameWorld(scenario: sc)
        world.zooRating = 60
        for y in 3...19 { world.setTerrain(.path, at: TilePos(10, y)) }
        for x in 4...10 { world.setTerrain(.path, at: TilePos(x, 12)) }

        var tiles = Set<TilePos>()
        for y in 4...8 { for x in 11...14 { tiles.insert(TilePos(x, y)); world.setTerrain(.savanna, at: TilePos(x, y)) } }
        for y in 4...8 {
            world.setFence(Fence(type: .wood), at: EdgeKey(11, y, .west))
            world.setFence(Fence(type: .wood), at: EdgeKey(15, y, .west))
        }
        for x in 11...14 {
            world.setFence(Fence(type: .wood), at: EdgeKey(x, 4, .north))
            world.setFence(Fence(type: .wood), at: EdgeKey(x, 9, .north))
        }
        enclosure = Enclosure(id: world.makeId(), name: "Zebra plains", tiles: tiles)
        enclosure.viewingTiles = (4...8).map { TilePos(10, $0) }
        enclosure.gate = EdgeKey(15, 6, .west)  // keepers come in from the east side
        world.addObject(PlacedObject(id: world.makeId(), defId: "hayRack", origin: TilePos(13, 6)))
        world.setEnclosures([enclosure])

        if animals {
            for i in 0..<2 {
                let a = Animal(id: world.makeId(), speciesId: "zebra", name: "Z\(i)", sex: i == 0 ? .male : .female,
                               ageDays: 800, pos: TilePos(12 + i, 6).center)
                a.enclosureId = enclosure.id
                a.happiness = 0.85
                world.animals[a.id] = a
            }
        }

        let w = world
        func place(_ def: String, _ x: Int, _ y: Int) -> PlacedObject {
            let o = PlacedObject(id: w.makeId(), defId: def, origin: TilePos(x, y))
            w.addObject(o)
            return o
        }
        snack = place("snackStand", 9, 14)
        drink = place("drinkStand", 11, 16)
        restroom = place("restroom", 9, 17)
        trashCan = place("trashCan", 10, 15)
        bench = place("bench", 6, 12)
    }

    /// Adds a guest without paying admission (for targeted tests).
    @discardableResult
    func addGuest(at tile: TilePos, cash: Double = 50) -> Guest {
        let g = Guest(id: world.makeId(), name: "Test Guest", look: 0, pos: tile.center, cash: cash)
        world.guests[g.id] = g
        return g
    }

    @discardableResult
    func addStaff(_ role: StaffRole, at tile: TilePos) -> Staff {
        let s = Staff(id: world.makeId(), name: "Test \(role)", role: role, pos: tile.center)
        world.staff[s.id] = s
        return s
    }
}

final class WildPeopleTests: XCTestCase {
    let dt = 1.0 / 30.0

    /// Runs systems for `seconds` of game time; `each` is called after every tick and may return true to stop.
    func run(_ world: GameWorld, _ systems: [GameSystem], seconds: Double, each: (() -> Bool)? = nil) {
        let ctx = TickContext(dt: dt, dtDays: dt / ZooClock.secondsPerDay)
        for _ in 0..<Int(seconds / dt) {
            for s in systems { s.update(world: world, ctx: ctx) }
            world.clock.day += ctx.dtDays
            if each?() == true { return }
        }
    }

    /// A guest system that doesn't spawn new arrivals, for tests with hand-placed guests.
    func quietGuests(_ seed: UInt64) -> GuestSystem {
        let g = GuestSystem(seed: seed)
        g.spawningEnabled = false
        return g
    }

    func testModuleProvidesBothSystems() {
        let systems = PeopleModule.systems()
        XCTAssertEqual(systems.count, 2)
        XCTAssertTrue(systems[0] is GuestSystem)
        XCTAssertTrue(systems[1] is StaffSystem)
    }

    func testArrivalFormula() {
        XCTAssertEqual(GuestSystem.arrivalsPerDay(rating: 60, speciesCount: 0, admission: 15), 3.6, accuracy: 1e-9)
        XCTAssertEqual(GuestSystem.arrivalsPerDay(rating: 60, speciesCount: 20, admission: 15), 27, accuracy: 1e-9)
        XCTAssertEqual(GuestSystem.arrivalsPerDay(rating: 60, speciesCount: 0, admission: 60), 3.6 * 0.3, accuracy: 1e-9)
        XCTAssertEqual(GuestSystem.maxGuests(rating: 50), 300)
    }

    func testGuestsSpawnAndPayAdmission() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let startCash = w.finance.cash
        run(w, [GuestSystem(seed: 1)], seconds: 2 * GuestSystem.guestSecondsPerDay)
        // 18 × (0.4 + 0.6) × (0.2 + 0.15) = 6.3 per guest day (12 real seconds) → ~13 in two.
        XCTAssertGreaterThan(w.totalVisitors, 6)
        XCTAssertLessThan(w.totalVisitors, 20)
        XCTAssertEqual(w.finance.thisMonth[.admissions] ?? 0, Double(w.totalVisitors) * 15, accuracy: 1e-6)
        XCTAssertGreaterThanOrEqual(w.finance.cash, startCash + Double(w.totalVisitors) * 15)
        for g in w.guests.values {
            XCTAssertTrue((0..<8).contains(g.look))
            XCTAssertLessThanOrEqual(g.cash, 80 - 15)
            XCTAssertFalse(g.name.isEmpty)
        }
    }

    func testMaxGuestsRespected() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        w.zooRating = 0
        let sys = GuestSystem(seed: 2)
        for _ in 0..<100 { sys.spawnGuest(w) }
        let before = w.totalVisitors
        run(w, [sys], seconds: 1)
        XCTAssertEqual(w.totalVisitors, before)
    }

    func testGuestsWalkOnlyOnPaths() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        var checks = 0
        run(w, [GuestSystem(seed: 3)], seconds: 6 * ZooClock.secondsPerDay) {
            for g in w.guests.values {
                let t = g.pos.tile
                XCTAssertTrue(w.isPath(t) || t == w.entranceTile, "guest \(g.id) at \(t) in state \(g.state)")
                checks += 1
            }
            return false
        }
        XCTAssertGreaterThan(checks, 1000)
    }

    func testGuestViewsAnimalsAndGetsHappier() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let g = zoo.addGuest(at: TilePos(10, 18))
        g.happiness = 0.5
        var sawViewing = false
        run(w, [quietGuests(4)], seconds: 30) {
            if g.state == .viewing { sawViewing = true }
            return g.seenSpecies.contains("zebra")
        }
        XCTAssertTrue(sawViewing)
        XCTAssertTrue(g.seenSpecies.contains("zebra"))
        XCTAssertGreaterThan(g.happiness, 0.5)
        XCTAssertTrue((4...8).contains(g.pos.tile.y) && g.pos.tile.x == 10)
        XCTAssertEqual(g.facing, .right)   // looking into the enclosure to the east
    }

    func testGuestBuysFoodPaysAndLittersOrBins() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        w.removeObject(zoo.bench.id)   // no seat nearby: they eat standing by the stand
        let g = zoo.addGuest(at: TilePos(10, 18), cash: 30)
        g.hunger = 0.1
        let cashBefore = w.finance.cash
        var ate = false
        run(w, [quietGuests(5)], seconds: 40) {
            if g.state == .eating { ate = true }
            return ate && !g.carryingTrash && g.state == .walking && g.stateTime > 0.5
        }
        XCTAssertTrue(ate)
        XCTAssertEqual(g.cash, 26, accuracy: 1e-9)
        XCTAssertEqual(w.finance.thisMonth[.concessions] ?? 0, 4, accuracy: 1e-9)
        XCTAssertEqual(w.finance.cash, cashBefore + 4, accuracy: 1e-9)
        XCTAssertEqual(zoo.snack.salesThisMonth, 1)
        XCTAssertEqual(zoo.snack.revenueThisMonth, 4, accuracy: 1e-9)
        XCTAssertGreaterThan(g.hunger, 0.9)
        // The trash can is one tile from the stand, so the wrapper goes in the bin, not on the path.
        XCTAssertGreaterThan(zoo.trashCan.dirtiness, 0)
        XCTAssertTrue(w.litter.isEmpty)
    }

    func testGuestDropsLitterWithoutTrashCan() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        w.removeObject(zoo.trashCan.id)
        let g = zoo.addGuest(at: TilePos(10, 18))
        g.thirst = 0.1
        run(w, [quietGuests(6)], seconds: 40) { !w.litter.isEmpty }
        XCTAssertEqual(w.litter.count, 1)
        let l = w.litter.values.first!
        XCTAssertEqual(l.kind, .trash)
        XCTAssertTrue(w.isPath(l.pos.tile))
        XCTAssertEqual(zoo.drink.salesThisMonth, 1)
    }

    func testRestroomAndBench() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let g = zoo.addGuest(at: TilePos(10, 10))
        g.bladder = 0.05
        g.energy = 0.25
        var usedRestroom = false, rested = false
        run(w, [quietGuests(7)], seconds: 60) {
            if g.state == .usingRestroom { usedRestroom = true }
            if g.state == .resting { rested = true }
            return usedRestroom && rested
        }
        XCTAssertTrue(usedRestroom)
        XCTAssertTrue(rested)
        XCTAssertGreaterThan(zoo.restroom.dirtiness, 0)
        XCTAssertGreaterThan(g.bladder, 0.8)
    }

    func testTiredGuestLeavesAndIsRemoved() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let g = zoo.addGuest(at: TilePos(10, 6))
        g.energy = 0.05
        var sawLeaving = false, sawGone = false
        run(w, [quietGuests(8)], seconds: 30) {
            if g.state == .leaving { sawLeaving = true }
            if g.state == .gone { sawGone = true }
            return w.guests.isEmpty
        }
        XCTAssertTrue(sawLeaving)
        XCTAssertTrue(sawGone)
        XCTAssertTrue(w.guests.isEmpty)
        XCTAssertTrue(g.thoughts.contains("I'm worn out"))
    }

    func testGuestsEventuallyAllLeave() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let sys = GuestSystem(seed: 9)
        for _ in 0..<10 { sys.spawnGuest(w) }
        sys.spawningEnabled = false
        run(w, [sys], seconds: (GuestSystem.maxStayDays + 2) * ZooClock.secondsPerDay) { w.guests.isEmpty }
        XCTAssertTrue(w.guests.isEmpty)
        XCTAssertEqual(w.totalVisitors, 10)
    }

    func testEscapedAnimalScaresGuests() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let g = zoo.addGuest(at: TilePos(10, 10))
        g.happiness = 0.8
        let a = w.animals.values.first!
        a.state = .escaped
        a.pos = TilePos(9, 10).center
        run(w, [quietGuests(10)], seconds: 1.5)
        XCTAssertEqual(g.state, .leaving)
        XCTAssertLessThan(g.happiness, 0.6)
        XCTAssertTrue(g.thoughts.contains("Help! An animal got out!"))
    }

    func testKeeperFeedsAndCleansDung() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        zoo.enclosure.food = 0.1
        let dung = Litter(id: w.makeId(), kind: .dung, pos: Vec2(13.4, 7.6))
        w.litter[dung.id] = dung
        let keeper = zoo.addStaff(.keeper, at: TilePos(10, 14))
        var worked = false
        run(w, [StaffSystem(seed: 11)], seconds: 40) {
            if keeper.isWorking { worked = true }
            return zoo.enclosure.food == 1 && w.litter[dung.id] == nil
        }
        XCTAssertTrue(worked)
        XCTAssertEqual(zoo.enclosure.food, 1)
        XCTAssertNil(w.litter[dung.id])
    }

    func testKeeperRespectsAssignment() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        zoo.enclosure.food = 0.1
        let keeper = zoo.addStaff(.keeper, at: TilePos(10, 14))
        keeper.assignedEnclosures = [9999]
        run(w, [StaffSystem(seed: 12)], seconds: 15)
        XCTAssertEqual(zoo.enclosure.food, 0.1)
    }

    func testTwoKeepersDoNotClaimSameTask() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        zoo.enclosure.food = 0.1
        let k1 = zoo.addStaff(.keeper, at: TilePos(10, 14))
        let k2 = zoo.addStaff(.keeper, at: TilePos(10, 13))
        var overlap = false
        run(w, [StaffSystem(seed: 13)], seconds: 20) {  // includes the walk round to the gate
            if let t1 = k1.task, t1 != .wander, t1 == k2.task { overlap = true }
            return false
        }
        XCTAssertFalse(overlap)
        XCTAssertEqual(zoo.enclosure.food, 1)
    }

    func testMaintenanceRepairsFenceEmptiesBinAndPicksUpLitter() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let edge = EdgeKey(11, 6, .west)
        w.setFenceHealth(0.3, at: edge)
        zoo.trashCan.dirtiness = 0.8
        zoo.restroom.dirtiness = 0.9
        let trash = Litter(id: w.makeId(), kind: .trash, pos: Vec2(7.5, 12.4))
        w.litter[trash.id] = trash
        let worker = zoo.addStaff(.maintenance, at: TilePos(10, 18))
        run(w, [StaffSystem(seed: 14)], seconds: 90) {
            w.fence(at: edge)!.health == 1 && w.litter.isEmpty && zoo.trashCan.dirtiness == 0 && zoo.restroom.dirtiness == 0
        }
        XCTAssertEqual(w.fence(at: edge)!.health, 1)
        XCTAssertTrue(w.litter.isEmpty)
        XCTAssertEqual(zoo.trashCan.dirtiness, 0)
        XCTAssertEqual(zoo.restroom.dirtiness, 0)
        XCTAssertFalse(worker.isWorking)
    }

    func testIdleStaffWanderNearPaths() {
        let zoo = PeopleTestZoo()
        let w = zoo.world
        let s = zoo.addStaff(.maintenance, at: TilePos(10, 10))
        let start = s.pos
        var moved = false
        run(w, [StaffSystem(seed: 15)], seconds: 20) {
            if s.pos.distance(to: start) > 0.5 { moved = true }
            return false
        }
        XCTAssertTrue(moved)
        XCTAssertFalse(s.isWorking)
    }

    func testLargeCrowdStaysCheap() {
        var sc = ScenarioCatalog.def("sandbox")!
        sc.mapWidth = 64
        sc.mapHeight = 64
        let w = GameWorld(scenario: sc)
        w.zooRating = 100
        // A grid of paths every 4 tiles.
        for y in 2..<64 { for x in 2..<62 where x % 4 == 2 || y % 4 == 2 { w.setTerrain(.path, at: TilePos(x, y)) } }
        for y in 2..<64 { w.setTerrain(.path, at: TilePos(32, y)) }
        // Several enclosures with animals.
        var encs: [Enclosure] = []
        for i in 0..<5 {
            let ox = 3 + i * 12
            var tiles = Set<TilePos>()
            for y in 3...5 { for x in ox...(ox + 2) { tiles.insert(TilePos(x, y)) } }
            let e = Enclosure(id: w.makeId(), name: "E\(i)", tiles: tiles)
            e.viewingTiles = [TilePos(ox, 2), TilePos(ox + 1, 2)]
            encs.append(e)
            let sp = SpeciesCatalog.all[i].id
            let a = Animal(id: w.makeId(), speciesId: sp, name: "A", sex: .female, ageDays: 900, pos: TilePos(ox + 1, 4).center)
            a.enclosureId = e.id
            w.animals[a.id] = a
        }
        w.setEnclosures(encs)
        for (i, (x, y)) in [(11, 11), (23, 15), (35, 27), (7, 31)].enumerated() {
            w.addObject(PlacedObject(id: w.makeId(), defId: i % 2 == 0 ? "snackStand" : "drinkStand", origin: TilePos(x, y)))
        }
        let sys = GuestSystem(seed: 16)
        sys.spawningEnabled = false
        for _ in 0..<350 { sys.spawnGuest(w) }
        let staff = StaffSystem(seed: 17)
        let t0 = Date()
        run(w, [sys, staff], seconds: 20)
        let elapsed = Date().timeIntervalSince(t0)
        // 600 ticks × 350 guests. Generous bound for debug builds; typically well under a second.
        XCTAssertLessThan(elapsed, 8)
        XCTAssertLessThan(sys.nav.buildCount, 40)
        for g in w.guests.values where g.state != .gone {
            XCTAssertTrue(w.isPath(g.pos.tile) || g.pos.tile == w.entranceTile)
        }
    }
}
