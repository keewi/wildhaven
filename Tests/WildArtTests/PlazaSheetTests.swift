import CoreGraphics
import XCTest
@testable import WildArt

/// Review sheet for the guest-plaza art: every PlazaArt sprite (all four turns for seating) beside the
/// existing stands and bench. Writes build/sheet-plaza.png.
extension ContactSheetTests {
    func testRenderPlazaSheet() throws {
        let f = SpriteFactory.shared
        var cells: [(String, SpriteImage)] = []
        for id in ["snackStand", "drinkStand", "giftShop"] { cells.append((id, f.sprite(.object(id)))) }
        for id in PlazaArt.ids where !PlazaArt.rotatable.contains(id) {
            let s = try XCTUnwrap(PlazaArt.make(id, rotation: 0), id)
            cells.append((id, s))
        }
        for r in 0..<4 { cells.append(("bench turn \(r)", f.sprite(.turnedObject("bench", rotation: r)))) }
        for id in PlazaArt.ids where PlazaArt.rotatable.contains(id) {
            for r in 0..<4 {
                let s = try XCTUnwrap(PlazaArt.make(id, rotation: r), id)
                cells.append(("\(id) turn \(r)", s))
            }
        }
        XCTAssertNil(PlazaArt.make("nope", rotation: 0))

        let cols = 4
        let cellW: CGFloat = 70, cellH: CGFloat = 72, labelH: CGFloat = 9, zoom: CGFloat = 4
        let rows = (cells.count + cols - 1) / cols
        let W = CGFloat(cols) * cellW, H = CGFloat(rows) * (cellH + labelH) + 10
        let ctx = CGContext(data: nil, width: Int(W * zoom), height: Int(H * zoom), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: zoom, y: zoom)
        drawBackground(ctx, CGRect(x: 0, y: 0, width: W, height: H))
        ctx.interpolationQuality = .high
        for (i, (name, s)) in cells.enumerated() {
            let col = i % cols, row = i / cols
            let x0 = CGFloat(col) * cellW
            let y0 = H - 5 - CGFloat(row + 1) * (cellH + labelH)
            // place at true scale on a ground anchor so sizes compare honestly
            let anchor = CGPoint(x: x0 + cellW / 2, y: y0 + labelH + 20)
            // a path-tile diamond for scale
            let d = CGMutablePath()
            d.addLines(between: [anchor + CGPoint(x: -32, y: 0), anchor + CGPoint(x: 0, y: 16), anchor + CGPoint(x: 32, y: 0), anchor + CGPoint(x: 0, y: -16)])
            d.closeSubpath()
            ctx.addPath(d)
            ctx.setFillColor(CGColor(red: 0.86, green: 0.78, blue: 0.64, alpha: 0.55))
            ctx.fillPath()
            let rect = CGRect(x: anchor.x - s.anchor.x * s.size.width, y: anchor.y - s.anchor.y * s.size.height,
                              width: s.size.width, height: s.size.height)
            ctx.draw(s.cgImage, in: rect)
            drawText(ctx, name, at: CGPoint(x: x0 + 2, y: y0 + 1.5), size: 5.4, maxW: cellW - 3)
        }
        try save(ctx.makeImage()!, "sheet-plaza.png")
    }
}

