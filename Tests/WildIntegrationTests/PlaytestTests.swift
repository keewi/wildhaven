import XCTest
import WildAnimals
import WildCore
import WildPeople
import WildSim

/// Headless playtest: runs every simulation system together the way the app does.
final class PlaytestTests: XCTestCase {
    func makeGame() -> (GameEngine, SessionState, ZooController) {
        let world = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 7)
        let engine = GameEngine(world: world)
        let session = SessionState()
        engine.session = session
        for s in SimModule.systems() + AnimalsModule.systems() + PeopleModule.systems() { engine.add(s) }
        return (engine, session, ZooController(world: world))
    }

    func run(_ engine: GameEngine, session: SessionState, days: Double) {
        session.speed = .fastest
        let ticks = Int(days * ZooClock.secondsPerDay / (0.25 * GameSpeed.fastest.multiplier))
        for _ in 0..<ticks { engine.tick(realDt: 0.25) }
    }

    func testSixtyDaysOfAStarterZoo() {
        let (engine, session, zoo) = makeGame()
        let world = engine.world
        XCTAssertEqual(world.enclosures.count, 1, "starter kit should come with one closed enclosure")
        let enc = world.enclosures.values.first!
        let encTiles = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        furnish(zoo, world, enc)

        for i in 0..<3 {
            let r = zoo.apply(.adoptAnimal(speciesId: "zebra", at: encTiles[i * 5 + 3]))
            XCTAssertTrue(r.success, r.message ?? "")
        }
        XCTAssertTrue(zoo.apply(.hireStaff(.keeper, at: nil)).success)
        XCTAssertTrue(zoo.apply(.hireStaff(.maintenance, at: nil)).success)

        // A snack stand, a drink stand and a trash can along the paths.
        let pathTiles = (0..<world.height).flatMap { y in (0..<world.width).map { TilePos($0, y) } }.filter { world.isPath($0) }
        var placedStand = 0
        for p in pathTiles where placedStand < 2 {
            for n in p.neighbors4 where world.terrain(at: n) != .path && world.enclosure(at: n) == nil && world.object(at: n) == nil {
                let id = placedStand == 0 ? "snackStand" : "drinkStand"
                if zoo.apply(.placeObject(defId: id, at: n)).success { placedStand += 1; break }
            }
        }
        XCTAssertEqual(placedStand, 2)
        XCTAssertTrue(zoo.apply(.placeObject(defId: "trashCan", at: pathTiles[pathTiles.count / 2])).success)

        let startCash = world.finance.cash
        let clock = ContinuousClock()
        let elapsed = clock.measure { run(engine, session: session, days: 60) }
        print("PLAYTEST 60 days took \(elapsed)")

        let guests = world.activeGuests
        print("PLAYTEST day \(Int(world.clock.day)) cash \(Int(world.finance.cash)) (start \(Int(startCash))) rating \(Int(world.zooRating)) guests now \(guests.count) visitors \(world.totalVisitors) animals \(world.animals.count) litter \(world.litter.count) avgAnimalHappy \(Int(world.averageAnimalHappiness * 100))")
        for a in world.animals.values {
            print("PLAYTEST animal \(a.name) \(a.speciesId) state \(a.state) enc \(String(describing: a.enclosureId)) happy \(Int(a.happiness * 100)) hunger \(Int(a.hunger * 100)) thirst \(Int(a.thirst * 100)) thoughts \(a.thoughts)")
        }
        for s in world.staff.values { print("PLAYTEST staff \(s.role) task \(String(describing: s.task))") }
        print("PLAYTEST issues \(world.enclosures.values.flatMap(\.issues))")
        print("PLAYTEST history \(world.finance.history.map { Int($0.endingCash) })")
        for m in world.messages.suffix(12) { print("PLAYTEST msg [\(m.kind)] \(m.text)") }

        XCTAssertGreaterThanOrEqual(world.clock.day, 59)
        XCTAssertGreaterThan(world.totalVisitors, 20, "guests should be arriving")
        XCTAssertGreaterThan(world.finance.history.count, 0)
        XCTAssertTrue(world.animals.values.allSatisfy { $0.enclosureId != nil || $0.state == .escaped })
        for g in guests { XCTAssertTrue(world.isPath(g.pos.tile) || g.pos.tile == world.entranceTile, "guest off path at \(g.pos.tile)") }
        // Save/load round-trip with everything populated.
        let data = try! JSONEncoder().encode(world)
        let loaded = try! JSONDecoder().decode(GameWorld.self, from: data)
        XCTAssertEqual(loaded.animals.count, world.animals.count)
    }
}
