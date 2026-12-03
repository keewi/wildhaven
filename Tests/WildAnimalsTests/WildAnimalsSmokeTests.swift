import XCTest
@testable import WildAnimals
import WildCore

final class WildAnimalsSmokeTests: XCTestCase {
    func testCatalogsLoad() {
        XCTAssertFalse(SpeciesCatalog.all.isEmpty)
        XCTAssertNotNil(ObjectCatalog.def("acacia"))
    }
}
