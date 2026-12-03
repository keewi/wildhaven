import XCTest
import WildCore
import WildSim

final class SaveGameTests: XCTestCase {
    func testTitledSavesKeepTheirOwnSlots() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wh-saves-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let a = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 1)
        let b = ScenarioFactory.make(ScenarioCatalog.def("sandbox")!, seed: 2)
        a.zooName = "Sunny Acres"
        b.zooName = "Sunny Acres"   // titles need not be unique
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        try SaveGame.save(a, in: dir, now: t0)
        try SaveGame.save(b, in: dir, now: t0.addingTimeInterval(60))
        var list = SaveGame.listSaves(in: dir)
        XCTAssertEqual(list.map(\.title), ["Sunny Acres", "Sunny Acres"])
        XCTAssertEqual(list.first?.scenarioName, b.scenario.name, "newest save first")

        // Saving the first zoo again overwrites only its own slot and moves it to the top.
        a.zooName = "Sunny Acres II"
        try SaveGame.save(a, in: dir, now: t0.addingTimeInterval(120))
        list = SaveGame.listSaves(in: dir)
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.first?.title, "Sunny Acres II")
        XCTAssertEqual(list.first?.savedAt, t0.addingTimeInterval(120))

        // Loading keeps the name and the slot, so the next save lands in the same file.
        let loaded = try SaveGame.load(try XCTUnwrap(list.first?.url))
        XCTAssertEqual(loaded.zooName, "Sunny Acres II")
        XCTAssertEqual(loaded.zooId, a.zooId)

        SaveGame.delete(list[1], in: dir)
        XCTAssertEqual(SaveGame.listSaves(in: dir).count, 1)
    }

    func testOldSavesGetATitle() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wh-legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        // An old-style save: the world file only, named "<scenario> <date>", with no zoo name inside.
        let w = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 3)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(w)) as! [String: Any]
        json["zooName"] = nil; json["zooId"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: dir.appendingPathComponent("First steps January 9.wildhaven"))

        let list = SaveGame.listSaves(in: dir)
        XCTAssertEqual(list.first?.title, w.scenario.name)
        XCTAssertEqual(list.first?.scenarioName, w.scenario.name)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("First steps January 9.meta").path))
    }
}
