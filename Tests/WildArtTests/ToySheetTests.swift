import CoreGraphics
import XCTest
@testable import WildArt
import WildCore

/// Close-up contact sheet of the enrichment toys (with the log pile and ball for comparison):
/// build/sheet-toys.png. Row 1 at review zoom, row 2 at true game scale over grass tiles.
final class ToySheetTests: XCTestCase {
    static let toyIDs = ["logToy", "ballToy", "scratchPost", "leafFeeder", "mudWallow", "iceBlock", "sprinkler", "sandPit"]

    func testToysBake() {
        for id in Self.toyIDs {
            let s = ObjectArt.make(id)
            XCTAssertGreaterThan(s.size.width, 0, id)
            XCTAssert((0...1).contains(s.anchor.x) && (0...1).contains(s.anchor.y), id)
        }
    }

    func testRenderToySheet() throws {
        let sheet = ContactSheetTests()
        let f = SpriteFactory.shared
        let keys = Self.toyIDs.map { SpriteKey.object($0) }
        try sheet.renderSheet(keys, f, name: "sheet-toys.png", cols: 4, cellW: 70, cellH: 72, zoom: 5)
        try renderOnGrass(keys, f, sheet: sheet)
    }

    /// Each toy on its own grass tile at 2x, to judge readability at game scale.
    func renderOnGrass(_ keys: [SpriteKey], _ f: SpriteFactory, sheet: ContactSheetTests) throws {
        let cellW: CGFloat = 76, cellH: CGFloat = 96, px: CGFloat = 3
        let W = cellW * CGFloat(keys.count), H = cellH
        let ctx = CGContext(data: nil, width: Int(W * px), height: Int(H * px), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        sheet.drawBackground(ctx, CGRect(x: 0, y: 0, width: W, height: H))
        ctx.interpolationQuality = .high
        func draw(_ key: SpriteKey, at p: CGPoint) {
            let s = f.sprite(key)
            ctx.draw(s.cgImage, in: CGRect(x: p.x - s.anchor.x * s.size.width, y: p.y - s.anchor.y * s.size.height,
                                           width: s.size.width, height: s.size.height))
        }
        for (i, key) in keys.enumerated() {
            let p = CGPoint(x: cellW * (CGFloat(i) + 0.5), y: 22)
            draw(.terrain(.grass, variant: i % 4), at: p)
            draw(key, at: p)
        }
        try sheet.save(ctx.makeImage()!, "sheet-toys-ingame.png")
    }
}
