import XCTest
import WildAnimals
import WildCore
import WildPeople
@testable import WildSim

/// The player hears about trouble before it turns into dead animals, escapes or a failed scenario.
final class WarningsPlaytestTests: XCTestCase {
    private func makeZoo(_ seed: UInt64 = 9) -> (GameWorld, GameEngine, ZooController, SessionState) {
        let world = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: seed)
        let engine = GameEngine(world: world)
        let session = SessionState()
        engine.session = session
        for s in SimModule.systems() + AnimalsModule.systems() + PeopleModule.systems() { engine.add(s) }
        let zoo = ZooController(world: world)
        engine.tick(realDt: 0.1)
        return (world, engine, zoo, session)
    }

    private func run(_ engine: GameEngine, _ session: SessionState, days: Double, until: (() -> Bool)? = nil) {
        session.speed = .fastest
        let dt = 0.1
        for _ in 0..<Int(days * ZooClock.secondsPerDay / (dt * GameSpeed.fastest.multiplier)) {
            engine.tick(realDt: dt)
            if until?() == true { return }
        }
    }

    /// No feeder and no water: the zebras are warned about (hungry/thirsty, then sick) days before anyone dies.
    func testStarvingAnimalsAreWarnedAboutFirst() {
        let (world, engine, zoo, session) = makeZoo()
        let enc = world.enclosures.values.first!
        let tiles = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        for i in 0..<3 { XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: "zebra", at: tiles[i * 7 + 2])).success) }

        var firstWarning: Double?, firstSick: Double?, firstDeath: Double?
        run(engine, session, days: 30) {
            for m in world.messages {
                if firstWarning == nil, m.text.contains("are hungry") || m.text.contains("are thirsty") { firstWarning = world.clock.day }
                if firstSick == nil, m.text.contains("getting sick") { firstSick = world.clock.day }
                if firstDeath == nil, m.text.contains("has died") { firstDeath = world.clock.day }
            }
            return firstDeath != nil
        }
        print("WARN hungry day \(firstWarning ?? -1) sick \(firstSick ?? -1) death \(firstDeath ?? -1)")
        let warn = try! XCTUnwrap(firstWarning, "hungry/thirsty warning")
        let sick = try! XCTUnwrap(firstSick, "getting-sick warning")
        XCTAssertTrue(world.messages.contains { $0.text.contains("needs a water trough or a pond") })
        XCTAssertTrue(world.messages.contains { $0.text.contains("has no hay rack") })
        if let death = firstDeath {
            XCTAssertGreaterThan(death - warn, 10, "a long gap between the first warning and a death")
            XCTAssertGreaterThan(death - sick, 3, "time to react after the sickness warning")
        }
        XCTAssertGreaterThan(firstDeath ?? 99, 15, "no deaths in the first two weeks")
    }

    /// Adopting a strong animal behind a weak fence warns at once, and the enclosure lists it as an issue.
    func testWeakFenceIsFlagged() {
        let (world, engine, zoo, _) = makeZoo()
        let enc = world.enclosures.values.first!
        XCTAssertEqual(world.weakestFence(of: enc), .wood)
        furnish(zoo, world, enc)
        let tiles = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: "lion", at: tiles[20])).success)
        XCTAssertTrue(world.messages.contains { $0.text.contains("Lions can break a wooden fence") && $0.text.contains("chain-link") },
                      "\(world.messages.suffix(4).map(\.text))")
        engine.tick(realDt: 0.1)
        for _ in 0..<40 { engine.tick(realDt: 0.25) }
        XCTAssertTrue(world.enclosures[enc.id]!.issues.contains { $0.contains("can break this fence") },
                      "issues: \(world.enclosures[enc.id]!.issues)")
    }

    /// Without a maintenance worker, a wearing fence is announced well before it breaks.
    func testWornFenceWarnsBeforeBreaking() {
        let (world, _, _, _) = makeZoo()
        let enc = world.enclosures.values.first!
        let edge = world.fences.keys.first { enc.tiles.contains($0.tiles.0) != enc.tiles.contains($0.tiles.1) }!
        world.setFenceHealth(0.4, at: edge)
        let before = world.messages.count
        for _ in 0..<10 { FenceDecaySystem.decay(world, days: 1) }
        let new = world.messages.dropFirst(before).map(\.text)
        XCTAssertTrue(new.contains { $0.contains("wearing out") && $0.contains(enc.name) }, "\(new)")
        XCTAssertFalse(new.contains { $0.contains("has broken") || $0.contains("have broken") })
        XCTAssertEqual(new.filter { $0.contains("wearing out") }.count, 1, "only once per enclosure")
    }

    /// A month in debt warns; three in a row fail with a debt reason (not "out of time").
    func testDebtWarnsThenFails() {
        let (world, engine, _, session) = makeZoo()
        world.finance.cash = -5000
        world.finance.history.append(MonthSummary(monthIndex: 0, ledger: [:], endingCash: -5000, rating: 30, guests: 0))
        run(engine, session, days: 1.2)
        XCTAssertTrue(world.messages.contains { $0.text.contains("in debt") && $0.text.contains("or the scenario fails") })
        XCTAssertFalse(world.scenarioFailed)
        for k in 1...2 {
            world.finance.history.append(MonthSummary(monthIndex: k, ledger: [:], endingCash: -5000, rating: 30, guests: 0))
        }
        run(engine, session, days: 1.2)
        XCTAssertTrue(world.scenarioFailed)
        XCTAssertFalse(world.failedOnTime, "failed for debt, not the deadline")
    }
}
