import XCTest
@testable import WildAnimals
import WildCore

final class WildAnimalsTests: XCTestCase {
    // MARK: Helpers

    private func makeWorld(size: Int = 40) -> GameWorld {
        var sc = ScenarioCatalog.def("sandbox")!
        sc.mapWidth = size
        sc.mapHeight = size
        return GameWorld(scenario: sc)
    }

    /// Paints and fences a w×h square at (x0, y0) and returns its tiles.
    @discardableResult
    private func fencedSquare(_ world: GameWorld, x0: Int, y0: Int, w: Int, h: Int, terrain: Terrain,
                              fence: FenceType = .stone) -> Set<TilePos> {
        var tiles: Set<TilePos> = []
        for y in y0..<(y0 + h) {
            for x in x0..<(x0 + w) {
                world.setTerrain(terrain, at: TilePos(x, y))
                tiles.insert(TilePos(x, y))
            }
        }
        for x in x0..<(x0 + w) {
            world.setFence(Fence(type: fence), at: EdgeKey(x, y0, .north))
            world.setFence(Fence(type: fence), at: EdgeKey(x, y0 + h, .north))
        }
        for y in y0..<(y0 + h) {
            world.setFence(Fence(type: fence), at: EdgeKey(x0, y, .west))
            world.setFence(Fence(type: fence), at: EdgeKey(x0 + w, y, .west))
        }
        return tiles
    }

    /// A pen with every kind of feeder and a water trough along its far edge (animals are added at the near edge).
    private func makeEnclosure(_ world: GameWorld, _ tiles: Set<TilePos>, name: String = "Pen",
                               feeders: Bool = true) -> Enclosure {
        if feeders, tiles.count >= 12 {
            let far = tiles.filter { world.terrain(at: $0) != .water }.sorted { ($0.y, $0.x) > ($1.y, $1.x) }
            for (i, id) in ["hayRack", "meatTray", "fishBucket", "waterTrough"].enumerated() where i * 2 < far.count {
                world.addObject(PlacedObject(id: world.makeId(), defId: id, origin: far[i * 2]))
            }
        }
        return Enclosure(id: world.makeId(), name: name, tiles: tiles)
    }

    @discardableResult
    private func addAnimals(_ world: GameWorld, _ species: String, _ n: Int, in enc: Enclosure,
                            ageDays: Double = 1500) -> [Animal] {
        let spots = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        return (0..<n).map { i in
            let t = spots[(i * 7) % spots.count]
            let a = Animal(id: world.makeId(), speciesId: species, name: "A\(i)", sex: i % 2 == 0 ? .female : .male,
                           ageDays: ageDays, pos: t.center)
            a.enclosureId = enc.id
            world.animals[a.id] = a
            return a
        }
    }

    private func run(_ sys: AnimalSystem, _ world: GameWorld, days: Double, each: ((GameWorld) -> Void)? = nil) {
        let dt = 1.0 / 30.0
        let ticks = Int(days * ZooClock.secondsPerDay / dt)
        for _ in 0..<ticks {
            let ctx = TickContext(dt: dt, dtDays: dt / ZooClock.secondsPerDay)
            world.clock.day += ctx.dtDays
            sys.update(world: world, ctx: ctx)
            each?(world)
        }
    }

    // MARK: Tests

    func testModuleProvidesSystem() {
        XCTAssertEqual(AnimalsModule.systems().count, 1)
    }

    func testAnimalsStayInsideAndMove() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 10, h: 10, terrain: .savanna)
        let enc = makeEnclosure(world, tiles)
        world.setEnclosures([enc])
        let zebras = addAnimals(world, "zebra", 4, in: enc)
        let start = zebras.map(\.pos)
        let sys = AnimalSystem(seed: 1)
        var states: Set<AnimalState> = []
        run(sys, world, days: 4) { w in
            enc.food = max(enc.food, 0.5)
            for a in w.animals.values {
                XCTAssertTrue(tiles.contains(a.pos.tile), "animal left the enclosure at \(a.pos.tile)")
                states.insert(a.state)
            }
        }
        for a in world.animals.values {
            XCTAssertEqual(a.enclosureId, enc.id)
            XCTAssertNotEqual(a.state, .escaped)
            XCTAssertFalse(a.thoughts.isEmpty)
            XCTAssertLessThanOrEqual(a.thoughts.count, 3)
        }
        XCTAssertTrue(states.contains(.wandering))
        XCTAssertTrue(states.contains(.eating))
        XCTAssertTrue(states.contains(.sleeping))
        XCTAssertTrue(zip(start, zebras.map(\.pos)).contains { $0.distance(to: $1) > 0.5 })
    }

    func testEachDietUsesItsOwnFeeder() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 10, h: 10, terrain: .savanna)
        let enc = makeEnclosure(world, tiles)   // has a hay rack, meat tray, fish bucket and trough
        world.setEnclosures([enc])
        let zebras = addAnimals(world, "zebra", 3, in: enc)
        for z in zebras { z.hunger = 0.1 }
        enc.food = 1
        run(AnimalSystem(seed: 5), world, days: 1)
        XCTAssertLessThan(enc.food("hayRack"), 1, "zebras eat hay")
        XCTAssertEqual(enc.food("meatTray"), 1, "nobody touched the meat")
        XCTAssertEqual(enc.food("fishBucket"), 1)
    }

    func testBoxedInFeederIsReported() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 6, h: 6, terrain: .savanna)
        let enc = Enclosure(id: world.makeId(), name: "Tight", tiles: tiles)
        world.addObject(PlacedObject(id: world.makeId(), defId: "hayRack", origin: TilePos(7, 7)))
        for n in TilePos(7, 7).neighbors4 { world.addObject(PlacedObject(id: world.makeId(), defId: "fishBucket", origin: n)) }
        world.setEnclosures([enc])
        addAnimals(world, "zebra", 2, in: enc)
        run(AnimalSystem(seed: 6), world, days: 0.2)
        XCTAssertTrue(enc.issues.contains { $0.contains("hay rack is boxed in") }, "\(enc.issues)")
    }

    func testHungerDropsWithoutFoodAndRecoversWithFood() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 10, h: 10, terrain: .savanna)
        let enc = makeEnclosure(world, tiles)
        world.setEnclosures([enc])
        let zebras = addAnimals(world, "zebra", 3, in: enc)
        let sys = AnimalSystem(seed: 2)
        enc.food = 0
        let before = zebras.map(\.hunger).reduce(0, +) / 3
        run(sys, world, days: 1)
        let starving = zebras.map(\.hunger).reduce(0, +) / 3
        XCTAssertLessThan(starving, before - 0.25)  // hunger falls 0.3 per day
        XCTAssertTrue(enc.issues.contains("The hay rack is nearly empty"), "\(enc.issues)")

        enc.food = 1
        run(sys, world, days: 1.5)
        let fed = zebras.map(\.hunger).reduce(0, +) / 3
        XCTAssertGreaterThan(fed, starving + 0.2)
        XCTAssertLessThan(enc.food("hayRack"), 1, "eating should use up food")
    }

    func testSocialReflectsGroupSize() {
        let world = makeWorld(size: 50)
        let aTiles = fencedSquare(world, x0: 3, y0: 3, w: 10, h: 10, terrain: .savanna)
        let bTiles = fencedSquare(world, x0: 20, y0: 3, w: 10, h: 10, terrain: .savanna)
        let lonelyPen = makeEnclosure(world, aTiles, name: "Lonely")
        let herdPen = makeEnclosure(world, bTiles, name: "Herd")
        world.setEnclosures([lonelyPen, herdPen])
        let lone = addAnimals(world, "zebra", 1, in: lonelyPen)[0]
        let herd = addAnimals(world, "zebra", 4, in: herdPen)
        let sys = AnimalSystem(seed: 3)
        run(sys, world, days: 2) { _ in lonelyPen.food = 1; herdPen.food = 1 }
        let herdSocial = herd.map(\.social).reduce(0, +) / Double(herd.count)
        XCTAssertLessThan(lone.social, 0.4)
        XCTAssertGreaterThan(herdSocial, 0.9)
        XCTAssertTrue(lonelyPen.issues.contains("Zebras feel lonely — add 2 more"), "\(lonelyPen.issues)")
        XCTAssertTrue(lone.thoughts.contains("I wish I had more friends"))
    }

    func testSuitabilityPrefersMatchingTerrain() {
        let world = makeWorld(size: 50)
        let savTiles = fencedSquare(world, x0: 3, y0: 3, w: 10, h: 10, terrain: .savanna)
        let snowTiles = fencedSquare(world, x0: 20, y0: 3, w: 10, h: 10, terrain: .snow)
        let savanna = makeEnclosure(world, savTiles, name: "Savanna")
        let snow = makeEnclosure(world, snowTiles, name: "Snow")
        world.setEnclosures([savanna, snow])
        addAnimals(world, "penguin", 4, in: savanna)
        let sys = AnimalSystem(seed: 4)
        run(sys, world, days: 0.01)

        XCTAssertGreaterThan(savanna.suitability["zebra"]!, snow.suitability["zebra"]!)
        XCTAssertGreaterThan(snow.suitability["penguin"]!, savanna.suitability["penguin"]!)
        XCTAssertEqual(savanna.suitability.count, SpeciesCatalog.all.count)
        XCTAssertTrue(savanna.issues.contains("Penguins need snow"), "\(savanna.issues)")
        XCTAssertTrue(snow.issues.isEmpty, "no animals live there, so no issues")

        let zebra = SpeciesCatalog.def("zebra")!
        let good = AnimalsModule.suitability(of: savanna, for: zebra, in: world)
        let bad = AnimalsModule.suitability(of: snow, for: zebra, in: world)
        XCTAssertGreaterThan(good.score, bad.score)
        XCTAssertTrue(bad.issues.contains("Zebras need savanna grass"), "\(bad.issues)")

        // Too many lions for the space.
        let lion = SpeciesCatalog.def("lion")!
        addAnimals(world, "lion", 6, in: snow)
        let crowded = AnimalsModule.suitability(of: snow, for: lion, in: world)
        XCTAssertTrue(crowded.issues.contains("Too small for 6 lions"), "\(crowded.issues)")
    }

    func testBrokenFenceAllowsUnhappyAnimalToEscapeAndKeeperRecaptures() {
        for simDropsEnclosure in [false, true] {
            let world = makeWorld()
            let tiles = fencedSquare(world, x0: 5, y0: 5, w: 6, h: 6, terrain: .grass)
            let enc = makeEnclosure(world, tiles)
            world.setEnclosures([enc])
            let penguin = addAnimals(world, "penguin", 1, in: enc)[0]
            penguin.hunger = 0.05
            enc.food = 0
            let sys = AnimalSystem(seed: 5)
            run(sys, world, days: 0.5)
            XCTAssertNotEqual(penguin.state, .escaped, "intact fences hold")

            world.setFenceHealth(0, at: EdgeKey(7, 5, .north))
            if simDropsEnclosure { world.setEnclosures([]) } // what WildSim does for a broken ring
            var escapedAt: Double?
            run(sys, world, days: 4) { w in
                if escapedAt == nil, penguin.state == .escaped { escapedAt = w.clock.day }
            }
            XCTAssertNotNil(escapedAt, "unhappy animal should walk out through the gap")
            XCTAssertEqual(penguin.state, .escaped)
            XCTAssertFalse(tiles.contains(penguin.pos.tile))
            XCTAssertNil(penguin.enclosureId)
            XCTAssertTrue(world.messages.contains { $0.kind == .bad && $0.subject == .animal(penguin.id) })

            if !simDropsEnclosure {
                let keeper = Staff(id: world.makeId(), name: "Kim", role: .keeper, pos: penguin.pos)
                keeper.task = .recapture(animalId: penguin.id)
                world.staff[keeper.id] = keeper
                run(sys, world, days: 0.01)
                XCTAssertEqual(penguin.state == .escaped, false)
                XCTAssertTrue(tiles.contains(penguin.pos.tile))
                XCTAssertEqual(penguin.enclosureId, enc.id)
            }
        }
    }

    func testHappyAnimalsStayBehindBrokenFence() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 10, h: 10, terrain: .savanna)
        world.setTerrain(.water, at: TilePos(9, 9))
        world.setTerrain(.dirt, at: TilePos(10, 9))
        let enc = makeEnclosure(world, tiles)
        world.setEnclosures([enc])
        world.addObject(PlacedObject(id: world.makeId(), defId: "acacia", origin: TilePos(12, 12)))
        let zebras = addAnimals(world, "zebra", 4, in: enc)
        for z in zebras { z.hunger = 1; z.thirst = 1; z.environment = 0.9; z.social = 1; z.fun = 1 }
        let sys = AnimalSystem(seed: 6)
        world.setFenceHealth(0, at: EdgeKey(7, 5, .north))
        run(sys, world, days: 1) { _ in enc.food = 1 }
        XCTAssertTrue(zebras.allSatisfy { $0.state != .escaped && tiles.contains($0.pos.tile) })
    }

    func testDungAppears() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 10, h: 10, terrain: .savanna)
        let enc = makeEnclosure(world, tiles)
        world.setEnclosures([enc])
        addAnimals(world, "zebra", 3, in: enc)
        let sys = AnimalSystem(seed: 7)
        run(sys, world, days: 2) { _ in enc.food = 1 }
        let dung = world.litter.values.filter { $0.kind == .dung }
        // About one dropping per animal per game day.
        XCTAssertGreaterThanOrEqual(dung.count, 4)
        XCTAssertLessThanOrEqual(dung.count, 8)
        XCTAssertTrue(dung.allSatisfy { tiles.contains($0.pos.tile) })
    }

    func testBreedingProducesBaby() {
        let world = makeWorld()
        let tiles = fencedSquare(world, x0: 5, y0: 5, w: 12, h: 12, terrain: .savanna)
        for y in 8...9 { for x in 8...9 { world.setTerrain(.water, at: TilePos(x, y)) } }
        for x in 5..<17 { world.setTerrain(.dirt, at: TilePos(x, 15)) }
        let enc = makeEnclosure(world, tiles)
        world.setEnclosures([enc])
        world.addObject(PlacedObject(id: world.makeId(), defId: "acacia", origin: TilePos(14, 13)))
        world.addObject(PlacedObject(id: world.makeId(), defId: "tallGrass", origin: TilePos(6, 13)))
        let zebras = addAnimals(world, "zebra", 4, in: enc)
        let sys = AnimalSystem(seed: 8)
        // Pretend the mother is already well along.
        run(sys, world, days: 0.1)
        zebras[0].pregnancyDays = 0.2
        run(sys, world, days: 0.5) { _ in enc.food = 1 }
        XCTAssertEqual(world.animals.count, 5)
        let baby = world.animals.values.first { $0.ageDays < 1 }
        XCTAssertNotNil(baby)
        XCTAssertTrue(baby!.isBaby)
        XCTAssertTrue(world.messages.contains { $0.kind == .good && $0.text.contains("had a baby") })

        // A happy adult pair eventually conceives on its own.
        XCTAssertGreaterThan(Suitability.evaluate(sys.infos[enc.id]!, species: SpeciesCatalog.def("zebra")!, count: 5).score, 0.7)
    }

    func testManyAnimalsStayCheap() {
        let world = makeWorld(size: 80)
        var encs: [Enclosure] = []
        for i in 0..<4 {
            let tiles = fencedSquare(world, x0: 2 + i * 19, y0: 5, w: 17, h: 30, terrain: .savanna)
            encs.append(makeEnclosure(world, tiles, name: "E\(i)"))
        }
        world.setEnclosures(encs)
        for e in encs { addAnimals(world, "zebra", 50, in: e) }
        let sys = AnimalSystem(seed: 9)
        let t0 = Date()
        run(sys, world, days: 0.5) { _ in for e in encs { e.food = 1 } }
        let elapsed = Date().timeIntervalSince(t0)
        // 180 ticks with 200 animals; generous bound for debug builds.
        XCTAssertLessThan(elapsed / 180, 0.02, "per-tick cost too high: \(elapsed / 180)s")
    }
}
