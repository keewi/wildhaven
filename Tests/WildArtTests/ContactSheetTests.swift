import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WildArt
import WildCore

/// Renders every sprite to a labelled contact sheet and composes a small isometric scene so the art can be
/// reviewed by eye: build/contact-sheet.png and build/scene.png.
final class ContactSheetTests: XCTestCase {
    static let outDir: URL = {
        // .../Tests/WildArtTests/ThisFile.swift -> package root
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("build")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func testEverySpriteBakes() {
        let f = SpriteFactory()
        for key in SpriteFactory.allKeys {
            let s = f.sprite(key)
            XCTAssertGreaterThan(s.size.width, 0)
            XCTAssertEqual(CGFloat(s.cgImage.width), (s.size.width * SpriteFactory.bakeScale).rounded(.up), accuracy: 1, "\(key)")
            XCTAssert((0...1).contains(s.anchor.x) && (0...1).contains(s.anchor.y), "\(key)")
        }
    }

    func testPreloadIsQuickAndCached() {
        let f = SpriteFactory()
        var last = 0.0
        let t0 = Date()
        f.preload { p in
            XCTAssertGreaterThanOrEqual(p, last)
            last = p
        }
        let dt = Date().timeIntervalSince(t0)
        print("preload: \(SpriteFactory.commonKeys.count) sprites in \(String(format: "%.2f", dt))s")
        XCTAssertEqual(last, 1)
        XCTAssertLessThan(dt, 8)
        let t1 = Date()
        for _ in 0..<1000 { _ = f.sprite(.terrain(.grass, variant: 2)) }
        XCTAssertLessThan(Date().timeIntervalSince(t1), 0.05)
    }

    // MARK: Contact sheet

    func label(_ key: SpriteKey) -> String {
        switch key {
        case let .terrain(t, v): return "\(t.rawValue) \(v)"
        case let .fence(t, s, d): return "\(t.rawValue) \(s.rawValue)\(d ? " dmg" : "")"
        case let .object(id): return id
        case let .turnedObject(id, r): return "\(id) turn \(r)"
        case let .gate(t, s): return "\(t.rawValue) \(s.rawValue) gate"
        case let .animal(sp, pose, f, baby, female): return "\(sp)\(baby ? " baby" : "")\(female ? " female" : "") \(pose.rawValue)\(SpriteKey.frameCount(pose) > 1 ? " \(f)" : "")"
        case let .person(k, pose, f):
            let n: String
            switch k {
            case let .guest(l): n = "guest\(l)"
            case let .staff(r): n = r.rawValue
            }
            return "\(n) \(pose.rawValue)\(SpriteKey.frameCount(pose) > 1 ? " \(f)" : "")"
        case let .litter(l): return "litter \(l.rawValue)"
        case let .icon(i): return i.rawValue
        }
    }

    func testRenderContactSheet() throws {
        let f = SpriteFactory.shared
        let keys = SpriteFactory.allKeys
        try renderSheet(keys, f, name: "contact-sheet.png", cols: 18, cellW: 70, cellH: 72, zoom: 1.5)
        // Close-up sheets for review.
        let animals = keys.filter { if case .animal = $0 { return true } else { return false } }
        try renderSheet(animals, f, name: "sheet-animals.png", cols: 9, cellW: 76, cellH: 70, zoom: 2.5)
        let people = keys.filter { if case .person = $0 { return true } else { return false } }
        try renderSheet(people, f, name: "sheet-people.png", cols: 14, cellW: 30, cellH: 34, zoom: 4)
        var objs = keys.filter {
            switch $0 { case .object, .turnedObject, .fence, .gate: return true; default: return false }
        }
        for id in ["hayRack", "meatTray", "fishBucket", "waterTrough"] where !objs.contains(.object(id)) {
            objs.append(.object(id))
        }
        try renderSheet(objs, f, name: "sheet-objects.png", cols: 9, cellW: 76, cellH: 80, zoom: 2.5)
        let misc = keys.filter {
            switch $0 { case .terrain, .icon, .litter: return true; default: return false }
        }
        try renderSheet(misc, f, name: "sheet-misc.png", cols: 12, cellW: 74, cellH: 44, zoom: 2.5)
    }

    func renderSheet(_ keys: [SpriteKey], _ f: SpriteFactory, name: String, cols: Int, cellW: CGFloat, cellH: CGFloat, zoom: CGFloat) throws {
        let rows = (keys.count + cols - 1) / cols
        let labelH: CGFloat = 9
        let W = CGFloat(cols) * cellW, H = CGFloat(rows) * (cellH + labelH) + 10
        let px: CGFloat = zoom
        let ctx = CGContext(data: nil, width: Int(W * px), height: Int(H * px), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        drawBackground(ctx, CGRect(x: 0, y: 0, width: W, height: H))
        ctx.interpolationQuality = .high
        for (i, key) in keys.enumerated() {
            let col = i % cols, row = i / cols
            let x0 = CGFloat(col) * cellW
            let y0 = H - 5 - CGFloat(row + 1) * (cellH + labelH)
            let s = f.sprite(key)
            // fit inside the cell
            let k = min(1, (cellW - 4) / s.size.width, (cellH - 4) / s.size.height)
            let w = s.size.width * k, h = s.size.height * k
            let rect = CGRect(x: x0 + (cellW - w) / 2, y: y0 + labelH + (cellH - h) / 2, width: w, height: h)
            ctx.setStrokeColor(CGColor(red: 0.6, green: 0.45, blue: 0.3, alpha: 0.12))
            ctx.setLineWidth(0.3)
            ctx.stroke(rect)
            ctx.draw(s.cgImage, in: rect)
            // anchor marker
            let ap = CGPoint(x: rect.minX + s.anchor.x * w, y: rect.minY + s.anchor.y * h)
            ctx.setFillColor(CGColor(red: 0.9, green: 0.1, blue: 0.4, alpha: 0.65))
            ctx.fillEllipse(in: CGRect(x: ap.x - 0.6, y: ap.y - 0.6, width: 1.2, height: 1.2))
            drawText(ctx, label(key), at: CGPoint(x: x0 + 2, y: y0 + 1.5), size: 5.4, maxW: cellW - 3)
        }
        try save(ctx.makeImage()!, name)
    }

    func drawBackground(_ ctx: CGContext, _ r: CGRect) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [
            CGColor(red: 0xF2 / 255.0, green: 0xD6 / 255.0, blue: 0xB8 / 255.0, alpha: 1),
            CGColor(red: 0xF4 / 255.0, green: 0xEB / 255.0, blue: 0xDD / 255.0, alpha: 1),
        ] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX * 0.3, y: r.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func drawText(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, maxW: CGFloat) {
        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .medium),
            .foregroundColor: NSColor(calibratedRed: 0.3, green: 0.22, blue: 0.15, alpha: 1),
        ]
        NSAttributedString(string: s, attributes: attrs).draw(with: CGRect(x: p.x, y: p.y, width: maxW, height: size + 3),
                                                              options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin])
        NSGraphicsContext.restoreGraphicsState()
    }

    func save(_ img: CGImage, _ name: String) throws {
        let url = Self.outDir.appendingPathComponent(name)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, img, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        print("wrote \(url.path)")
    }

    // MARK: Scene

    struct Placed {
        var key: SpriteKey
        var pos: Vec2
        var flip = false
        var depthBias: Double = 0
    }

    func testRenderScene() throws {
        let f = SpriteFactory.shared
        let n = 10
        var terrain: [TilePos: Terrain] = [:]
        for y in 0..<n { for x in 0..<n { terrain[TilePos(x, y)] = .grass } }
        // savanna enclosure (0..4, 0..4)
        for y in 0..<5 { for x in 0..<5 { terrain[TilePos(x, y)] = .savanna } }
        terrain[TilePos(1, 3)] = .dirt; terrain[TilePos(2, 3)] = .dirt; terrain[TilePos(3, 1)] = .water; terrain[TilePos(4, 1)] = .water
        terrain[TilePos(3, 0)] = .water
        // penguin enclosure (6..9, 0..4)
        for y in 0..<5 { for x in 6..<n { terrain[TilePos(x, y)] = .snow } }
        terrain[TilePos(8, 2)] = .water; terrain[TilePos(9, 2)] = .water; terrain[TilePos(8, 3)] = .water; terrain[TilePos(9, 3)] = .water
        terrain[TilePos(7, 0)] = .rock; terrain[TilePos(6, 0)] = .rock
        // paths
        for x in 0..<n { terrain[TilePos(x, 5)] = .path }
        for y in 0..<n { terrain[TilePos(5, y)] = .path }
        terrain[TilePos(8, 8)] = .sand; terrain[TilePos(9, 8)] = .sand; terrain[TilePos(8, 9)] = .sand

        var items: [Placed] = []
        // fences
        func fence(_ e: EdgeKey, _ t: FenceType, damaged: Bool = false) {
            items.append(Placed(key: .fence(t, side: e.side, damaged: damaged), pos: e.midpoint, depthBias: -0.01))
        }
        for x in 0..<5 {
            fence(EdgeKey(x, 0, .north), .wood)
            fence(EdgeKey(x, 5, .north), x == 2 ? .stone : .wood, damaged: x == 3)
        }
        for y in 0..<5 {
            fence(EdgeKey(0, y, .west), .wood)
            fence(EdgeKey(5, y, .west), .stone, damaged: y == 1)
        }
        for x in 6..<n {
            fence(EdgeKey(x, 0, .north), .chainLink)
            fence(EdgeKey(x, 5, .north), .glass, damaged: x == 9)
        }
        for y in 0..<5 { fence(EdgeKey(6, y, .west), .glass) }

        func obj(_ id: String, _ x: Int, _ y: Int) { items.append(Placed(key: .object(id), pos: TilePos(x, y).center)) }
        obj("acacia", 1, 1); obj("boulder", 4, 3); obj("tallGrass", 0, 4); obj("logToy", 2, 0); obj("shelter", 0, 0)
        obj("iceRock", 7, 1); obj("ballToy", 9, 4)
        obj("snackStand", 3, 6); obj("drinkStand", 6, 6); obj("oak", 1, 7); obj("pine", 0, 9); obj("palm", 9, 7)
        obj("bush", 2, 8); obj("flowerBed", 4, 8); obj("bench", 7, 5); obj("trashCan", 4, 5); obj("giftShop", 7, 8)
        obj("restroom", 6, 9); obj("rockCave", 9, 6)

        func animal(_ sp: String, _ pose: AnimalPose, _ frame: Int, baby: Bool, _ x: Double, _ y: Double, flip: Bool = false) {
            items.append(Placed(key: .animal(species: sp, pose: pose, frame: frame, baby: baby), pos: Vec2(x, y), flip: flip))
        }
        animal("elephant", .stand, 0, baby: false, 2.3, 2.5)
        animal("elephant", .walk, 1, baby: true, 3.2, 3.2)
        animal("elephant", .eat, 0, baby: false, 1.5, 3.8, flip: true)
        animal("zebra", .walk, 0, baby: false, 3.6, 4.3)
        animal("zebra", .stand, 0, baby: false, 4.4, 2.2, flip: true)
        animal("zebra", .eat, 0, baby: true, 4.3, 4.6)
        animal("penguin", .stand, 0, baby: false, 7.0, 2.5)
        animal("penguin", .walk, 2, baby: false, 7.5, 3.6, flip: true)
        animal("penguin", .stand, 0, baby: true, 6.6, 3.3)
        animal("penguin", .swim, 0, baby: false, 8.6, 2.6)
        animal("penguin", .sleep, 0, baby: false, 9.4, 0.9)
        animal("elephant", .swim, 0, baby: false, 3.6, 1.0)

        func person(_ k: PersonKind, _ pose: PersonPose, _ frame: Int, _ x: Double, _ y: Double, flip: Bool = false) {
            items.append(Placed(key: .person(k, pose: pose, frame: frame), pos: Vec2(x, y), flip: flip))
        }
        person(.guest(look: 0), .walk, 1, 1.2, 5.5)
        person(.guest(look: 6), .walk, 3, 1.7, 5.6)
        person(.guest(look: 3), .stand, 0, 2.6, 5.4)
        person(.guest(look: 2), .walk, 0, 5.5, 3.2, flip: true)
        person(.guest(look: 4), .work, 0, 5.4, 1.8)
        person(.guest(look: 5), .sit, 0, 7.5, 5.5)
        person(.guest(look: 7), .walk, 2, 5.6, 7.4, flip: true)
        person(.guest(look: 1), .stand, 0, 8.4, 5.6, flip: true)
        person(.staff(.keeper), .work, 0, 0.8, 2.0)
        person(.staff(.maintenance), .work, 0, 5.5, 8.6)
        items.append(Placed(key: .litter(.trash), pos: Vec2(6.4, 5.6)))
        items.append(Placed(key: .litter(.dung), pos: Vec2(2.9, 1.9)))

        // canvas
        let px: CGFloat = 2
        let minX = Iso.toScreen(Vec2(0, Double(n))).x - 40, maxX = Iso.toScreen(Vec2(Double(n), 0)).x + 40
        let minY = Iso.toScreen(Vec2(Double(n), Double(n))).y - 30, maxY: CGFloat = 70
        let W = maxX - minX, H = maxY - minY
        let ctx = CGContext(data: nil, width: Int(W * px), height: Int(H * px), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        drawBackground(ctx, CGRect(x: 0, y: 0, width: W, height: H))
        ctx.translateBy(x: -minX, y: -minY)
        ctx.interpolationQuality = .high

        func draw(_ key: SpriteKey, at p: CGPoint, flip: Bool) {
            let s = f.sprite(key, facingLeft: flip)
            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.draw(s.cgImage, in: CGRect(x: -s.anchor.x * s.size.width, y: -s.anchor.y * s.size.height, width: s.size.width, height: s.size.height))
            ctx.restoreGState()
        }
        let tiles = terrain.keys.sorted { ($0.x + $0.y, $0.x) < ($1.x + $1.y, $1.x) }
        for t in tiles {
            let v = abs((t.x * 7 + t.y * 13) % 4)
            draw(.terrain(terrain[t]!, variant: v), at: Iso.toScreen(t.center), flip: false)
        }
        for it in items.sorted(by: { Iso.depth($0.pos) + $0.depthBias < Iso.depth($1.pos) + $1.depthBias }) {
            draw(it.key, at: Iso.toScreen(it.pos), flip: it.flip)
        }
        try save(ctx.makeImage()!, "scene.png")

        // a zoomed crop of the savanna for close review
        let crop = ctx.makeImage()!.cropping(to: CGRect(x: 120 * px, y: 20 * px, width: 360 * px, height: 220 * px))!
        try save(crop, "scene-zoom.png")
    }
}

extension ContactSheetTests {
    /// Big close-ups of a few hero sprites for detailed review.
    func testRenderHeroSheet() throws {
        let f = SpriteFactory.shared
        let keys: [SpriteKey] = [
            .animal(species: "elephant", pose: .stand, frame: 0, baby: false),
            .animal(species: "elephant", pose: .stand, frame: 0, baby: true),
            .animal(species: "lion", pose: .stand, frame: 0, baby: false),
            .animal(species: "zebra", pose: .stand, frame: 0, baby: false),
            .animal(species: "zebra", pose: .walk, frame: 1, baby: true),
            .animal(species: "giraffe", pose: .stand, frame: 0, baby: false),
            .animal(species: "penguin", pose: .stand, frame: 0, baby: false),
            .person(.guest(look: 4), pose: .walk, frame: 1),
            .person(.staff(.keeper), pose: .work, frame: 0),
            .object("snackStand"), .object("oak"), .terrain(.grass, variant: 0),
        ]
        try renderSheet(keys, f, name: "sheet-hero.png", cols: 4, cellW: 66, cellH: 62, zoom: 6)
    }
}

extension ContactSheetTests {
    /// Review sheet for the latest art fixes: elephant legs, lionesses, eating poses, keeper gates.
    func testRenderFixesSheet() throws {
        let f = SpriteFactory.shared
        var keys: [SpriteKey] = [
            .animal(species: "elephant", pose: .stand, frame: 0, baby: false),
            .animal(species: "elephant", pose: .walk, frame: 1, baby: false),
            .animal(species: "lion", pose: .stand, frame: 0, baby: false),
            .animal(species: "lion", pose: .stand, frame: 0, baby: false, female: true),
            .animal(species: "lion", pose: .walk, frame: 1, baby: false, female: true),
            .animal(species: "lion", pose: .sleep, frame: 0, baby: false, female: true),
            .animal(species: "lion", pose: .stand, frame: 0, baby: true, female: true),
        ]
        for sp in ["elephant", "lion", "zebra", "giraffe", "penguin"] {
            for baby in [false, true] { keys.append(.animal(species: sp, pose: .eat, frame: 0, baby: baby)) }
        }
        keys.append(.animal(species: "lion", pose: .eat, frame: 0, baby: false, female: true))
        try renderSheet(keys, f, name: "sheet-fixes-animals.png", cols: 6, cellW: 64, cellH: 64, zoom: 5)
        var gates: [SpriteKey] = []
        for t in FenceType.allCases {
            for s in EdgeSide.allCases {
                gates.append(.fence(t, side: s, damaged: false))
                gates.append(.gate(t, side: s))
            }
        }
        try renderSheet(gates, f, name: "sheet-fixes-gates.png", cols: 4, cellW: 56, cellH: 50, zoom: 6)
        let feeders: [SpriteKey] = ["hayRack", "meatTray", "fishBucket", "waterTrough"].map { .object($0) }
        try renderSheet(feeders, f, name: "sheet-feeders.png", cols: 4, cellW: 56, cellH: 44, zoom: 6)
    }

    /// A small terrain patch with water next to land and water next to water, at high zoom, so tile seams show.
    func testRenderWaterSeams() throws {
        let f = SpriteFactory.shared
        let n = 6
        var terrain: [TilePos: Terrain] = [:]
        for y in 0..<n { for x in 0..<n { terrain[TilePos(x, y)] = (x + y) % 5 == 0 ? .sand : .grass } }
        for y in 1..<5 { for x in 1..<5 { terrain[TilePos(x, y)] = .water } }
        terrain[TilePos(2, 2)] = .grass
        let px: CGFloat = 6
        let minX = Iso.toScreen(Vec2(0, Double(n))).x - 10, maxX = Iso.toScreen(Vec2(Double(n), 0)).x + 10
        let minY = Iso.toScreen(Vec2(Double(n), Double(n))).y - 10, maxY = Iso.toScreen(Vec2(0, 0)).y + 10
        let W = maxX - minX, H = maxY - minY
        let ctx = CGContext(data: nil, width: Int(W * px), height: Int(H * px), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        drawBackground(ctx, CGRect(x: 0, y: 0, width: W, height: H))
        ctx.translateBy(x: -minX, y: -minY)
        ctx.interpolationQuality = .high
        let tiles = terrain.keys.sorted { ($0.x + $0.y, $0.x) < ($1.x + $1.y, $1.x) }
        for t in tiles {
            let s = f.sprite(.terrain(terrain[t]!, variant: abs((t.x * 7 + t.y * 13) % 4)))
            let p = Iso.toScreen(t.center)
            ctx.draw(s.cgImage, in: CGRect(x: p.x - s.anchor.x * s.size.width, y: p.y - s.anchor.y * s.size.height,
                                           width: s.size.width, height: s.size.height))
        }
        try save(ctx.makeImage()!, "sheet-fixes-water.png")
    }
}

extension ContactSheetTests {
    static let newSpecies = ["hippo", "kangaroo", "flamingo", "polarBear"]

    /// Every pose, frame and baby of the newer species, one sheet each, plus the penguin's pecking pose.
    func testRenderNewSpeciesSheets() throws {
        let f = SpriteFactory.shared
        for sp in Self.newSpecies {
            XCTAssertNotNil(SpeciesCatalog.def(sp))
            var keys: [SpriteKey] = []
            for baby in [false, true] {
                for pose in AnimalPose.allCases {
                    for fr in 0..<SpriteKey.frameCount(pose) { keys.append(.animal(species: sp, pose: pose, frame: fr, baby: baby)) }
                }
            }
            try renderSheet(keys, f, name: "sheet-\(sp).png", cols: 6, cellW: 64, cellH: 56, zoom: 5)
        }
        var line: [SpriteKey] = []
        for sp in ["elephant", "lion", "zebra", "giraffe", "penguin"] + Self.newSpecies {
            line.append(.animal(species: sp, pose: .stand, frame: 0, baby: false))
        }
        for sp in ["penguin"] + Self.newSpecies {
            for baby in [false, true] { line.append(.animal(species: sp, pose: .eat, frame: 0, baby: baby)) }
        }
        try renderSheet(line, f, name: "sheet-new-species-lineup.png", cols: 9, cellW: 64, cellH: 60, zoom: 4)
    }

    /// The eating poses really reach the ground: some opaque head/beak pixel sits in the bottom rows
    /// at the front of the sprite (in front of the anchor), not just the feet.
    func testEatPosesReachTheGround() {
        let f = SpriteFactory()
        for sp in ["penguin"] + Self.newSpecies {
            for baby in [false, true] {
                let stand = f.sprite(.animal(species: sp, pose: .stand, frame: 0, baby: baby))
                let eat = f.sprite(.animal(species: sp, pose: .eat, frame: 0, baby: baby))
                // Front-most opaque column near the ground must be further forward when eating than when standing.
                let a = frontmostGroundPixel(eat), b = frontmostGroundPixel(stand)
                XCTAssertGreaterThan(a, b + 0.5, "\(sp) baby=\(baby): eat pose should put the head down in front at ground level")
            }
        }
    }

    /// Points right of the anchor of the front-most opaque pixel within 2pt of the ground line.
    private func frontmostGroundPixel(_ s: SpriteImage) -> CGFloat {
        let img = s.cgImage
        let w = img.width, h = img.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pxPerPt = CGFloat(w) / s.size.width
        let groundRow = s.anchor.y * CGFloat(h)   // from the bottom
        let ax = s.anchor.x * CGFloat(w)
        var best: CGFloat = -.infinity
        let lo = Int(groundRow), hi = Int(groundRow + 2 * pxPerPt)
        for yb in lo...hi {
            let row = h - 1 - yb   // memory row 0 is the top
            guard row >= 0 && row < h else { continue }
            for x in stride(from: w - 1, through: 0, by: -1) where data[(row * w + x) * 4 + 3] > 200 {
                best = max(best, (CGFloat(x) - ax) / pxPerPt)
                break
            }
        }
        return best
    }
}

extension ContactSheetTests {
    /// Review sheet for swim poses (on a water-coloured cell, both facings) and the penguin's eat pose next to
    /// its standing pose: build/sheet-fixes-swim.png.
    func testRenderSwimFixesSheet() throws {
        let f = SpriteFactory.shared
        var keys: [SpriteKey] = []
        for sp in ["hippo", "polarBear", "elephant"] {
            for baby in [false, true] {
                for fr in 0..<SpriteKey.frameCount(.swim) { keys.append(.animal(species: sp, pose: .swim, frame: fr, baby: baby)) }
            }
        }
        for sp in ["lion", "zebra", "giraffe", "penguin", "kangaroo", "flamingo"] {
            keys.append(.animal(species: sp, pose: .swim, frame: 0, baby: false))
        }
        for baby in [false, true] {
            keys.append(.animal(species: "penguin", pose: .stand, frame: 0, baby: baby))
            keys.append(.animal(species: "penguin", pose: .eat, frame: 0, baby: baby))
        }
        let cols = 4, cellW: CGFloat = 128, cellH: CGFloat = 48, labelH: CGFloat = 9, px: CGFloat = 5
        let rows = (keys.count + cols - 1) / cols
        let W = CGFloat(cols) * cellW, H = CGFloat(rows) * (cellH + labelH) + 10
        let ctx = CGContext(data: nil, width: Int(W * px), height: Int(H * px), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        drawBackground(ctx, CGRect(x: 0, y: 0, width: W, height: H))
        ctx.interpolationQuality = .high
        for (i, key) in keys.enumerated() {
            let col = i % cols, row = i / cols
            let x0 = CGFloat(col) * cellW
            let y0 = H - 5 - CGFloat(row + 1) * (cellH + labelH)
            if case let .animal(_, pose, _, _, _) = key, pose == .swim {
                ctx.setFillColor(CGColor(red: 0x8F / 255.0, green: 0xC0 / 255.0, blue: 0xD0 / 255.0, alpha: 1))
                ctx.fill(CGRect(x: x0 + 1, y: y0 + labelH, width: cellW - 2, height: cellH))
            }
            for (j, left) in [false, true].enumerated() {
                let s = f.sprite(key, facingLeft: left)
                let half = cellW / 2
                let rect = CGRect(x: x0 + CGFloat(j) * half + (half - s.size.width) / 2, y: y0 + labelH + (cellH - s.size.height) / 2,
                                  width: s.size.width, height: s.size.height)
                ctx.draw(s.cgImage, in: rect)
            }
            drawText(ctx, label(key), at: CGPoint(x: x0 + 2, y: y0 + 1.5), size: 5.4, maxW: cellW - 3)
        }
        try save(ctx.makeImage()!, "sheet-fixes-swim.png")
    }
}
