import XCTest
import WildAnimals
import WildCore
import WildPeople
import WildSim

/// Boredom has a clear fix: a toy keeps a group entertained, and without one the player is told what to add.
final class BoredomPlaytestTests: XCTestCase {
    private struct Run { var avgFun: Double; var world: GameWorld; var encId: Int }

    private func run(_ speciesId: String, toys: [String], days: Double = 15) -> Run {
        let sp = SpeciesCatalog.def(speciesId)!
        let world = ScenarioFactory.make(ScenarioCatalog.def("sandbox")!, seed: 11)
        let engine = GameEngine(world: world)
        let session = SessionState()
        engine.session = session
        for s in SimModule.systems() + AnimalsModule.systems() + PeopleModule.systems() { engine.add(s) }
        let zoo = ZooController(world: world)
        let cx = world.width / 2
        let x0 = cx + 2, x1 = cx + 13, y1 = world.height - 4, y0 = y1 - 11
        var tiles: [TilePos] = []
        for y in y0...y1 { for x in x0...x1 { tiles.append(TilePos(x, y)) } }
        if let best = sp.terrainPrefs.max(by: { $0.value < $1.value })?.key, best != .grass, best != .water {
            _ = zoo.apply(.paintTerrain(best, tiles))
        }
        var edges: [EdgeKey] = []
        for x in x0...x1 { edges.append(EdgeKey(x, y0, .north)); edges.append(EdgeKey(x, y1 + 1, .north)) }
        for y in y0...y1 { edges.append(EdgeKey(x0, y, .west)); edges.append(EdgeKey(x1 + 1, y, .west)) }
        XCTAssertTrue(zoo.apply(.buildFence(.stone, edges)).success)
        engine.tick(realDt: 0.1)
        let enc = world.enclosure(at: TilePos(x0 + 3, y1 - 2))!
        let spots = enc.tiles.sorted { ($0.y, $0.x) > ($1.y, $1.x) }
        XCTAssertTrue(zoo.apply(.placeObject(defId: sp.feederId, at: spots[3])).success)
        XCTAssertTrue(zoo.apply(.placeObject(defId: "waterTrough", at: spots[6])).success)
        for (k, t) in toys.enumerated() { XCTAssertTrue(zoo.apply(.placeObject(defId: t, at: spots[40 + k * 5])).success, t) }
        for k in 0..<sp.groupMin { XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: speciesId, at: spots[70 + k * 3])).success) }
        XCTAssertTrue(zoo.apply(.hireStaff(.keeper, at: nil)).success)

        session.speed = .fastest
        let dt = 0.04
        let ticks = Int(days * ZooClock.secondsPerDay / (dt * GameSpeed.fastest.multiplier))
        var sum = 0.0, n = 0
        for k in 0..<ticks {
            engine.tick(realDt: dt)
            guard k > ticks / 5 else { continue }   // let the starting value wash out
            for a in world.animals.values where a.speciesId == speciesId { sum += a.fun; n += 1 }
        }
        return Run(avgFun: sum / Double(max(1, n)), world: world, encId: enc.id)
    }

    func testToyKeepsElephantsEntertained() {
        let bare = run("elephant", toys: [])
        let toy = run("elephant", toys: ["logToy"])
        print("BOREDOM elephant bare \(bare.avgFun) toy \(toy.avgFun)")
        XCTAssertGreaterThan(toy.avgFun, 0.4, "a log pile should keep elephants out of boredom")
        XCTAssertGreaterThan(toy.avgFun, bare.avgFun + 0.3)
    }

    func testEveryAnimalHasAFavoriteToyThatWorks() {
        for sp in SpeciesCatalog.all {
            let fav = ToyFit.favorites(sp.id)
            XCTAssertFalse(fav.isEmpty, "\(sp.id) needs a toy it loves")
            let r = run(sp.id, toys: [fav[0].id], days: 15)
            print("BOREDOM \(sp.id) \(fav[0].id) \(r.avgFun)")
            XCTAssertGreaterThan(r.avgFun, 0.4, "\(sp.id) with its favourite toy")
        }
    }

    func testLovedToyBeatsOneTheyDontCareFor() {
        let loved = run("elephant", toys: ["mudWallow"], days: 15)
        let meh = run("elephant", toys: ["scratchPost"], days: 15)   // "likes"; elephants aren't fussy
        let penguinMeh = run("penguin", toys: ["mudWallow"], days: 15)
        let penguinLoved = run("penguin", toys: ["iceBlock"], days: 15)
        XCTAssertGreaterThan(loved.avgFun, meh.avgFun + 0.12, "a loved toy clearly beats one they merely like")
        print("BOREDOM elephant wallow \(loved.avgFun) post \(meh.avgFun); penguin wallow \(penguinMeh.avgFun) ice \(penguinLoved.avgFun)")
        XCTAssertGreaterThan(penguinLoved.avgFun, penguinMeh.avgFun + 0.25)
        XCTAssertTrue(penguinMeh.world.enclosures[penguinMeh.encId]!.issues.contains { $0.contains("don't care for") })
    }

    func testBoredAnimalsPointToToys() {
        let r = run("elephant", toys: [], days: 8)
        let texts = r.world.messages.map(\.text)
        XCTAssertTrue(texts.contains { $0.contains("are bored") && $0.contains("Care") }, "\(texts.suffix(6))")
        XCTAssertTrue(r.world.enclosures[r.encId]!.issues.contains { $0.contains("nothing to play with") },
                      "\(r.world.enclosures[r.encId]!.issues)")
        // Only an animal with nothing more pressing on its mind (hunger and thirst thoughts come first).
        let bored = r.world.animals.values.first { $0.fun < 0.25 && $0.hunger > 0.5 && $0.thirst > 0.5 && $0.health > 0.8 }
        if let bored { XCTAssertTrue(bored.thoughts.contains { $0.contains("toy") }, "\(bored.thoughts)") }
    }
}
