import XCTest
import WildAnimals
import WildCore
import WildPeople
import WildSim

/// Headless end-to-end check for the newer species: each gets a fenced enclosure painted to its terrain
/// preferences, its own feeder and a water trough, a group of animals and a keeper, then ~20 game days with
/// every system running. The animals must stay healthy and fed.
final class NewSpeciesPlaytestTests: XCTestCase {
    func testHippo() { playtest("hippo") }
    func testKangaroo() { playtest("kangaroo") }
    func testFlamingo() { playtest("flamingo") }
    func testPolarBear() { playtest("polarBear") }

    func testScenariosIncludeNewSpecies() {
        XCTAssertEqual(ScenarioCatalog.all.count, 8)
        XCTAssertEqual(ScenarioCatalog.campaign.map(\.id),
                       ["firstSteps", "savannaDreams", "riverbank", "iceAndOutback", "feastAndFun", "happyHerds", "grandZoo"])
        XCTAssertEqual(ScenarioCatalog.all.last?.id, "sandbox")
        for s in ScenarioCatalog.all {
            for sp in s.allowedSpecies { XCTAssertNotNil(SpeciesCatalog.def(sp), "\(s.id) lists unknown species \(sp)") }
            let w = ScenarioFactory.make(s, seed: 3)
            XCTAssertEqual(w.width, s.mapWidth)
            XCTAssertEqual(w.finance.cash, s.startingCash, accuracy: 0.01)
        }
        XCTAssertEqual(SpeciesCatalog.def("hippo")?.feederId, "hayRack")
        XCTAssertEqual(SpeciesCatalog.def("kangaroo")?.feederId, "hayRack")
        XCTAssertEqual(SpeciesCatalog.def("flamingo")?.feederId, "fishBucket")
        XCTAssertEqual(SpeciesCatalog.def("polarBear")?.feederId, "fishBucket")
    }

    private func playtest(_ speciesId: String, file: StaticString = #filePath, line: UInt = #line) {
        let sp = SpeciesCatalog.def(speciesId)!
        let world = ScenarioFactory.make(ScenarioCatalog.def("sandbox")!, seed: 7)
        let engine = GameEngine(world: world)
        let session = SessionState()
        engine.session = session
        for s in SimModule.systems() + AnimalsModule.systems() + PeopleModule.systems() { engine.add(s) }
        let zoo = ZooController(world: world)

        // A 10×10 enclosure just east of the entrance path (sandbox has only the trunk path at x = width/2).
        let cx = world.width / 2
        let x0 = cx + 2, x1 = cx + 11, y1 = world.height - 4, y0 = y1 - 9
        var tiles: [TilePos] = []
        for y in y0...y1 { for x in x0...x1 { tiles.append(TilePos(x, y)) } }

        // Terrain rows by preference: water first (front rows, low y), the rest behind it.
        let prefs = sp.terrainPrefs.sorted { a, b in
            (a.key == .water ? 0 : 1, -a.value) < (b.key == .water ? 0 : 1, -b.value)
        }
        var i = 0
        for (k, (t, share)) in prefs.enumerated() {
            let n = k == prefs.count - 1 ? tiles.count - i : Int((share * Double(tiles.count)).rounded())
            let chunk = Array(tiles[i..<min(tiles.count, i + n)])
            i += chunk.count
            // (the sandbox is grass already, so painting grass is a no-op)
            if !chunk.isEmpty, t != .grass { XCTAssertTrue(zoo.apply(.paintTerrain(t, chunk)).success, file: file, line: line) }
        }
        // A stone wall holds every species.
        var edges: [EdgeKey] = []
        for x in x0...x1 { edges.append(EdgeKey(x, y0, .north)); edges.append(EdgeKey(x, y1 + 1, .north)) }
        for y in y0...y1 { edges.append(EdgeKey(x0, y, .west)); edges.append(EdgeKey(x1 + 1, y, .west)) }
        XCTAssertTrue(zoo.apply(.buildFence(.stone, edges)).success, file: file, line: line)
        engine.tick(realDt: 0.1)
        let enc = try! XCTUnwrap(world.enclosure(at: TilePos(x0 + 3, y1 - 2)), "enclosure should form", file: file, line: line)
        XCTAssertNotNil(enc.gate, "enclosure should get a keeper gate", file: file, line: line)

        // Feeder, water trough and a liked object on land near the back.
        let land = enc.tiles.filter { world.terrain(at: $0) != .water }.sorted { ($0.y, $0.x) > ($1.y, $1.x) }
        for (k, id) in [sp.feederId, "waterTrough"].enumerated() {
            let r = zoo.apply(.placeObject(defId: id, at: land[3 + k * 3]))
            XCTAssertTrue(r.success, "\(id): \(r.message ?? "")", file: file, line: line)
        }
        if let liked = sp.likedObjects.first(where: { ObjectCatalog.def($0)?.category == .scenery }) {
            XCTAssertTrue(zoo.apply(.placeObject(defId: liked, at: land[12])).success, file: file, line: line)
        }

        let count = sp.groupMin
        for k in 0..<count {
            let r = zoo.apply(.adoptAnimal(speciesId: speciesId, at: land[20 + k * 2]))
            XCTAssertTrue(r.success, r.message ?? "", file: file, line: line)
        }
        XCTAssertTrue(zoo.apply(.hireStaff(.keeper, at: nil)).success, file: file, line: line)

        session.speed = .fastest
        let dt = 0.04
        let ticks = Int(20 * ZooClock.secondsPerDay / (dt * GameSpeed.fastest.multiplier))
        var minHealth = 1.0, minHunger = 1.0, minFood = 1.0, feeds = 0, emptyTicks = 0
        var hungerSum = 0.0, thirstSum = 0.0, samples = 0, starvingTicks = 0
        var lastFood = world.enclosures[enc.id]!.food(sp.feederId)
        var ate = false
        for _ in 0..<ticks {
            engine.tick(realDt: dt)
            let group = world.animals.values.filter { $0.speciesId == speciesId && !$0.isBaby }
            for a in group {
                minHealth = min(minHealth, a.health)
                minHunger = min(minHunger, a.hunger)
                if a.state == .eating { ate = true }
                hungerSum += a.hunger; thirstSum += a.thirst; samples += 1
            }
            if group.contains(where: { $0.hunger < 0.03 || $0.thirst < 0.03 }) { starvingTicks += 1 }
            let food = world.enclosures[enc.id]!.food(sp.feederId)
            if food > lastFood + 0.2 { feeds += 1 }
            lastFood = food
            minFood = min(minFood, food)
            if food <= 0.001 { emptyTicks += 1 }
        }
        let animals = world.animals.values.filter { $0.speciesId == speciesId }
        print("NEWSPECIES \(speciesId) gate \(String(describing: enc.gate)) staff \(world.staff.values.map { "\($0.pos.tile) \(String(describing: $0.task))" }) objs \(world.objects.values.map { "\($0.defId)@\($0.origin)" })")
        for m in world.messages.suffix(12) { print("NEWSPECIES msg \(m.text)") }
        print("NEWSPECIES \(speciesId) n \(animals.count) health \(animals.map { Int($0.health * 100) }) hunger \(animals.map { Int($0.hunger * 100) }) thirst \(animals.map { Int($0.thirst * 100) }) happy \(animals.map { Int($0.happiness * 100) }) minHealth \(Int(minHealth * 100)) minHunger \(Int(minHunger * 100)) minFood \(String(format: "%.2f", minFood)) feeds \(feeds)")

        XCTAssertGreaterThanOrEqual(animals.count, count, file: file, line: line)
        XCTAssertTrue(animals.allSatisfy { $0.state != .escaped && $0.enclosureId == enc.id }, "no escapes", file: file, line: line)
        XCTAssertTrue(ate, "\(speciesId) should eat from its \(sp.feederId)", file: file, line: line)
        XCTAssertGreaterThan(minHealth, 0.5, "\(speciesId) should stay healthy", file: file, line: line)
        XCTAssertTrue(animals.allSatisfy { $0.health > 0.5 }, file: file, line: line)
        // Hunger rises and falls as they eat (one animal may briefly bottom out overnight), so judge the whole
        // run: well fed and watered on average, and almost never anyone close to empty.
        let avgHunger = hungerSum / Double(max(1, samples)), avgThirst = thirstSum / Double(max(1, samples))
        let starving = Double(starvingTicks) / Double(ticks)
        print("NEWSPECIES \(speciesId) avgHunger \(String(format: "%.2f", avgHunger)) avgThirst \(String(format: "%.2f", avgThirst)) starving \(String(format: "%.3f", starving))")
        XCTAssertGreaterThan(avgHunger, 0.45, "\(speciesId) should be fed", file: file, line: line)
        XCTAssertGreaterThan(avgThirst, 0.45, "\(speciesId) should be watered", file: file, line: line)
        XCTAssertLessThan(starving, 0.08, "\(speciesId) should almost never be near empty", file: file, line: line)
        XCTAssertGreaterThanOrEqual(feeds, 2, "keeper should refill the \(sp.feederId)", file: file, line: line)
        XCTAssertLessThan(Double(emptyTicks), 0.02 * Double(ticks), "the \(sp.feederId) should (almost) never be empty", file: file, line: line)
    }
}
