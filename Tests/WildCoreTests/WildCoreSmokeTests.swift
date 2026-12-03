import XCTest
@testable import WildCore
import WildCore

final class WildCoreSmokeTests: XCTestCase {
    func testCatalogsLoad() {
        XCTAssertFalse(SpeciesCatalog.all.isEmpty)
        XCTAssertNotNil(ObjectCatalog.def("acacia"))
    }
}
