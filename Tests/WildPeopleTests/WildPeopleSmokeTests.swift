import XCTest
@testable import WildPeople
import WildCore

final class WildPeopleSmokeTests: XCTestCase {
    func testCatalogsLoad() {
        XCTAssertFalse(SpeciesCatalog.all.isEmpty)
        XCTAssertNotNil(ObjectCatalog.def("acacia"))
    }
}
