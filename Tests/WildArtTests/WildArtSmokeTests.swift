import XCTest
@testable import WildArt
import WildCore

final class WildArtSmokeTests: XCTestCase {
    func testCatalogsLoad() {
        XCTAssertFalse(SpeciesCatalog.all.isEmpty)
        XCTAssertNotNil(ObjectCatalog.def("acacia"))
    }
}
