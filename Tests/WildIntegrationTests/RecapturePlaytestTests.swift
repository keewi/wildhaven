import XCTest
import WildAnimals
import WildCore
import WildPeople
import WildSim

/// With every system running: a broken fence lets a zebra out; the keeper must bring it home on their own
/// and the maintenance worker must mend the fence.
final class RecapturePlaytestTests: XCTestCase {
    func testKeeperBringsEscapeeHomeAndFenceGetsMended() {
        let world = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 21)
        let engine = GameEngine(world: world)
        let session = SessionState()
        engine.session = session
        for s in SimModule.systems() + AnimalsModule.systems() + PeopleModule.systems() { engine.add(s) }
        let zoo = ZooController(world: world)
        engine.tick(realDt: 0.1)
        let enc = world.enclosures.values.first!
        furnish(zoo, world, enc)
        let encTiles = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        for i in 0..<3 { XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: "zebra", at: encTiles[i * 7 + 2])).success) }
        XCTAssertTrue(zoo.apply(.hireStaff(.keeper, at: nil)).success)
        XCTAssertTrue(zoo.apply(.hireStaff(.maintenance, at: nil)).success)
        engine.tick(realDt: 0.1)

        // Break a fence that isn't the gate and put a zebra just outside it.
        let broken = world.fences.keys.sorted { "\($0)" < "\($1)" }
            .first { $0 != enc.gate && (enc.tiles.contains($0.tiles.0) != enc.tiles.contains($0.tiles.1)) }!
        world.setFenceHealth(0, at: broken)
        // Somewhere well outside, on open land away from the enclosure and paths.
        let far = (0..<world.height).flatMap { y in (0..<world.width).map { TilePos($0, y) } }.filter { t in
            world.enclosure(at: t) == nil && !world.isPath(t) && world.terrain(at: t) != .water && world.object(at: t) == nil
                && enc.tiles.map { $0.manhattan(to: t) }.min()! == 5
        }.first!
        let zebra = world.animals.values.first!
        zebra.pos = far.center
        zebra.state = .escaped

        session.speed = .fastest
        var backAt: Double?
        var keeperWent = false
        let dt = 0.1
        for _ in 0..<Int(3 * ZooClock.secondsPerDay / (dt * GameSpeed.fastest.multiplier)) {
            engine.tick(realDt: dt)
            if backAt == nil, zebra.state != .escaped { backAt = world.clock.day }
            if world.staff.values.contains(where: { $0.task == .recapture(animalId: zebra.id) }) { keeperWent = true }
        }
        print("RECAPTURE keeper went \(keeperWent) back on day \(String(describing: backAt)) fence health \(world.fence(at: broken)?.health ?? -1)")
        XCTAssertNotNil(backAt, "keeper should bring the zebra home")
        XCTAssertTrue(keeperWent, "a keeper should have gone to fetch it")
        XCTAssertNotEqual(zebra.state, .escaped)
        XCTAssertEqual(zebra.enclosureId, enc.id)
        XCTAssertTrue(enc.tiles.contains(zebra.pos.tile), "zebra should be inside its enclosure")
        XCTAssertGreaterThan(world.fence(at: broken)?.health ?? 0, 0.5, "maintenance should mend the fence")
    }
}
