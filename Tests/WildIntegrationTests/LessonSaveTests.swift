import XCTest
import WildCore
import WildSim

/// A new First steps zoo starts the guided lesson; its step is saved; other scenarios and old saves have none.
final class LessonSaveTests: XCTestCase {
    func testLessonStartsOnlyInFirstSteps() throws {
        let w = ScenarioFactory.make(ScenarioCatalog.def("firstSteps")!, seed: 3)
        XCTAssertEqual(w.progress.lessonStep, 0)
        XCTAssertNil(ScenarioFactory.make(ScenarioCatalog.def("savannaDreams")!, seed: 3).progress.lessonStep)

        w.progress.lessonStep = 7
        let back = try JSONDecoder().decode(GameWorld.self, from: JSONEncoder().encode(w))
        XCTAssertEqual(back.progress.lessonStep, 7)

        // A save from before the lesson existed: no lesson.
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(w)) as! [String: Any]
        var progress = json["progress"] as! [String: Any]
        progress.removeValue(forKey: "lessonStep")
        json["progress"] = progress
        let old = try JSONDecoder().decode(GameWorld.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.progress.lessonStep)
    }
}
