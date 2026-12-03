import XCTest
import WildCore
import WildSim

/// The animal panel's breeding checklist names what's in the way, matching the simulation's rules.
final class BreedingReportTests: XCTestCase {
    func testChecklist() {
        let w = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 4)
        let zoo = ZooController(world: w)
        let enc = w.enclosures.values.first!
        let tiles = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: "zebra", at: tiles[2])).success)
        let female = w.animals.values.first!
        female.sex = .female
        female.ageDays = 5 * 360
        female.happiness = 0.9

        var r = Breeding.report(female, in: w)!
        XCTAssertFalse(r.ready)
        XCTAssertEqual(r.headline, "Not yet: needs a grown male")

        XCTAssertTrue(zoo.apply(.adoptAnimal(speciesId: "zebra", at: tiles[9])).success)
        let male = w.animals.values.first { $0.id != female.id }!
        male.sex = .male
        male.ageDays = 100
        r = Breeding.report(female, in: w)!
        XCTAssertEqual(r.conditions.first { !$0.met }?.detail, "not grown up yet")

        male.ageDays = 5 * 360
        female.happiness = 0.6
        r = Breeding.report(female, in: w)!
        XCTAssertEqual(r.headline, "Not yet: needs over 75% happiness")

        female.happiness = 0.9
        r = Breeding.report(female, in: w)!
        let room = enc.tiles.count >= SpeciesCatalog.def("zebra")!.tilesPerAnimal * 3
        XCTAssertEqual(r.ready, room, "\(r.conditions)")

        female.pregnancyDays = 12.2
        r = Breeding.report(female, in: w)!
        XCTAssertTrue(r.expecting)
        XCTAssertEqual(r.headline, "Expecting a baby in 13 days")

        female.pregnancyDays = nil
        female.breedRestDays = 30
        XCTAssertTrue(Breeding.report(female, in: w)!.conditions.contains { $0.text == "Resting after a birth" && !$0.met })
    }
}
