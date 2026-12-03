import XCTest
@testable import WildSim
import WildCore

final class WildSimSmokeTests: XCTestCase {
    func testCatalogsLoad() {
        XCTAssertFalse(SpeciesCatalog.all.isEmpty)
        XCTAssertNotNil(ObjectCatalog.def("acacia"))
    }
}
