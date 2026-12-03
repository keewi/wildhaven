import XCTest
@testable import WildPeople
import WildCore

/// Food plazas: stand prices the player sets, new stands, and seats where guests sit down to eat.
final class PlazaTests: XCTestCase {
    let dt = 1.0 / 30.0

    func run(_ world: GameWorld, _ systems: [GameSystem], seconds: Double, each: (() -> Bool)? = nil) {
        let ctx = TickContext(dt: dt, dtDays: dt / ZooClock.secondsPerDay)
        for _ in 0..<Int(seconds / dt) {
            for s in systems { s.update(world: world, ctx: ctx) }
            world.clock.day += ctx.dtDays
            if each?() == true { return }
        }
    }

    func quietGuests(_ seed: UInt64) -> GuestSystem {
        let g = GuestSystem(seed: seed)
        g.spawningEnabled = false
        return g
    }

    private func hungryGuest(_ zoo: PeopleTestZoo) -> Guest {
        let g = zoo.addGuest(at: TilePos(10, 18))
        g.hunger = 0.25; g.thirst = 0.9; g.bladder = 1; g.energy = 0.9
        g.seenSpecies = ["zebra"]
        return g
    }

    func testFairPrices() {
        XCTAssertEqual(ObjectCatalog.def("snackStand")!.fairPrice, 5)
        XCTAssertEqual(ObjectCatalog.def("drinkStand")!.fairPrice, 4)
        XCTAssertEqual(ObjectCatalog.def("giftShop")!.fairPrice, 12)
        for id in ["pizzaStand", "iceCreamCart", "lemonadeCart", "coffeeKiosk", "balloonCart"] {
            XCTAssertGreaterThan(ObjectCatalog.def(id)!.salePrice, 0, id)
        }
        for id in ["logSeat", "shadeBench", "picnicTable", "cafeTable"] {
            XCTAssertEqual(ObjectCatalog.def(id)!.category, .bench, id)
            XCTAssertTrue(ObjectCatalog.def(id)!.isRotatable, id)
        }
    }

    func testOverpricedStandIsRefused() {
        let zoo = PeopleTestZoo(animals: false)
        zoo.snack.customPrice = 20
        let g = hungryGuest(zoo)
        run(zoo.world, [quietGuests(3)], seconds: 25)
        XCTAssertEqual(zoo.world.finance.thisMonth[.concessions] ?? 0, 0, "nobody pays $20 for a snack")
        XCTAssertTrue(g.thoughts.contains { $0.contains("No thanks") }, "\(g.thoughts)")
    }

    func testBargainSellsAndPleases() {
        let zoo = PeopleTestZoo(animals: false)
        zoo.snack.customPrice = 2
        let g = hungryGuest(zoo)
        run(zoo.world, [quietGuests(3)], seconds: 25)
        XCTAssertEqual(zoo.world.finance.thisMonth[.concessions] ?? 0, 2, accuracy: 0.01)
        XCTAssertTrue(g.thoughts.contains { $0.contains("bargain") }, "\(g.thoughts)")
    }

    func testGuestsSitAtATableToEat() {
        let zoo = PeopleTestZoo(animals: false)
        let table = PlacedObject(id: zoo.world.makeId(), defId: "picnicTable", origin: TilePos(10, 12))
        zoo.world.addObject(table)
        let g = hungryGuest(zoo)
        var sat = false
        run(zoo.world, [quietGuests(5)], seconds: 40) {
            if g.state == .resting && g.pos.tile == table.origin { sat = true }
            return sat && g.thoughts.contains { $0.contains("lovely spot") }
        }
        XCTAssertTrue(sat, "the guest carried the snack to the picnic table")
        XCTAssertTrue(g.thoughts.contains { $0.contains("lovely spot for a meal") }, "\(g.thoughts)")
    }

    func testCoffeePerksGuestsUp() {
        let zoo = PeopleTestZoo(animals: false)
        zoo.drink.defId = "coffeeKiosk"
        zoo.world.objects.values.filter { $0.defId == "bench" }.forEach { zoo.world.removeObject($0.id) }
        let g = zoo.addGuest(at: TilePos(10, 18))
        g.hunger = 0.9; g.thirst = 0.25; g.bladder = 1; g.energy = 0.4; g.seenSpecies = ["zebra"]
        var boosted = false
        run(zoo.world, [quietGuests(7)], seconds: 30) {
            if g.thoughts.contains(where: { $0.contains("coffee") }) { boosted = true }
            return boosted
        }
        XCTAssertTrue(boosted, "\(g.thoughts)")
        XCTAssertGreaterThan(g.energy, 0.6)
    }
}
