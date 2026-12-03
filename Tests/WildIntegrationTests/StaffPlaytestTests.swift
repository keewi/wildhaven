import XCTest
import WildAnimals
import WildCore
import WildPeople
import WildSim

/// Headless staff playtest: keepers must enter enclosures only through the keeper gate, keep animals fed
/// and keep the dung down; maintenance workers keep the paths clean.
final class StaffPlaytestTests: XCTestCase {
    func testKeepersUseTheGateAndKeepUp() {
        let world = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 11)
        let engine = GameEngine(world: world)
        let session = SessionState()
        engine.session = session
        for s in SimModule.systems() + AnimalsModule.systems() + PeopleModule.systems() { engine.add(s) }
        let zoo = ZooController(world: world)

        engine.tick(realDt: 0.1)
        let enc = world.enclosures.values.first!
        let gate = try! XCTUnwrap(enc.gate, "enclosure should get a keeper gate")
        print("STAFF gate \(gate) tiles \(gate.tiles)")
        XCTAssertNotNil(world.fence(at: gate), "gate must be one of the enclosure's fences")
        XCTAssertTrue(world.gateEdges.contains(gate))

        let encTiles = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        furnish(zoo, world, enc)
        for i in 0..<4 { XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: "zebra", at: encTiles[i * 7 + 2])).success) }
        XCTAssertTrue(zoo.apply(.hireStaff(.keeper, at: nil)).success)
        XCTAssertTrue(zoo.apply(.hireStaff(.maintenance, at: nil)).success)

        session.speed = .fastest
        let dt = 0.04
        let ticks = Int(20 * ZooClock.secondsPerDay / (dt * GameSpeed.fastest.multiplier))
        var last: [Int: TilePos] = [:]
        var crossings = 0, badCrossings: [String] = []
        var feeds = 0, lastFood = world.enclosures[enc.id]!.food("hayRack")
        var minFood = 1.0, maxDung = 0, dungSamples: [Int] = []
        for tick in 0..<ticks {
            engine.tick(realDt: dt)
            for s in world.staff.values {
                let t = s.pos.tile
                if let p = last[s.id], p != t {
                    let inA = world.enclosure(at: p)?.id, inB = world.enclosure(at: t)?.id
                    if inA != inB {
                        crossings += 1
                        if EdgeKey.between(p, t) != gate { badCrossings.append("\(s.role) \(p)->\(t)") }
                    }
                }
                last[s.id] = t
            }
            let food = world.enclosures[enc.id]!.food("hayRack")
            if food > lastFood + 0.2 { feeds += 1 }
            lastFood = food
            minFood = min(minFood, food)
            let dung = world.litter.values.filter { $0.kind == .dung }.count
            maxDung = max(maxDung, dung)
            if tick % Int(ZooClock.secondsPerDay / (dt * GameSpeed.fastest.multiplier)) == 0 { dungSamples.append(dung) }
        }
        let a = world.animals.values
        print("STAFF crossings \(crossings) bad \(badCrossings.prefix(5)) feeds \(feeds) minFood \(String(format: "%.2f", minFood)) maxDung \(maxDung) dungByDay \(dungSamples)")
        print("STAFF animals happy \(a.map { Int($0.happiness * 100) }) hunger \(a.map { Int($0.hunger * 100) }) health \(a.map { Int($0.health * 100) })")
        print("STAFF trash litter now \(world.litter.values.filter { $0.kind != .dung }.count)")
        for s in world.staff.values { print("STAFF \(s.role) at \(s.pos.tile) task \(String(describing: s.task))") }

        XCTAssertGreaterThan(crossings, 0, "keeper should go into the enclosure")
        XCTAssertEqual(badCrossings, [], "staff crossed a fence away from the gate")
        XCTAssertGreaterThanOrEqual(feeds, 3, "keeper should refill the hay rack regularly")
        XCTAssertGreaterThan(minFood, 0.1, "the hay rack should never run dry")
        XCTAssertLessThan(maxDung, 15, "dung should not pile up")
        XCTAssertTrue(a.allSatisfy { $0.health > 0.5 })
    }
}

/// Puts a hay rack and a water trough near the back of an enclosure, as a player would.
func furnish(_ zoo: ZooController, _ world: GameWorld, _ enc: Enclosure, file: StaticString = #filePath, line: UInt = #line) {
    let back = enc.tiles.sorted { ($0.y, $0.x) > ($1.y, $1.x) }
    for (i, id) in ["hayRack", "waterTrough"].enumerated() {
        let r = zoo.apply(.placeObject(defId: id, at: back[4 + i * 3]))
        XCTAssertTrue(r.success, r.message ?? "", file: file, line: line)
    }
}
