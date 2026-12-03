import AppKit
import CoreGraphics
import WildArt
import WildCore

// Renders Wildhaven app icon designs from the game's own painted sprites.
// Usage: swift run IconTool <out-dir> [design]   (design: diorama, portrait, badge; default all)

SpriteFactory.bakeScale = 14   // paint sprites large enough for a 1024 px icon

let size: CGFloat = 1024
/// The macOS icon grid: an 824 pt rounded square centred on the 1024 canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let corner: CGFloat = 185

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func makeContext() -> CGContext {
    let c = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    return c
}

func linear(_ c: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: nil)!
    c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func radial(_ c: CGContext, _ colors: [CGColor], at p: CGPoint, radius: CGFloat) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: nil)!
    c.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: radius, options: [])
}

let squircle = CGPath(roundedRect: body, cornerWidth: corner, cornerHeight: corner, transform: nil)

/// The icon body: a soft shadow under it, then `paint` clipped to the rounded square, then a faint rim.
func icon(_ paint: (CGContext) -> Void) -> CGImage {
    let c = makeContext()
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x1A1410, 0.35))
    c.addPath(squircle); c.setFillColor(rgb(0xF4EBDD)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(squircle); c.clip()
    paint(c)
    c.restoreGState()
    // Inner highlight and a thin dark rim, like the HUD's painted panels.
    c.saveGState()
    c.addPath(squircle); c.clip()
    c.addPath(CGPath(roundedRect: body.insetBy(dx: 5, dy: 5), cornerWidth: corner - 5, cornerHeight: corner - 5, transform: nil))
    c.setStrokeColor(rgb(0xFFFFFF, 0.28)); c.setLineWidth(6); c.strokePath()
    c.restoreGState()
    c.addPath(squircle); c.setStrokeColor(rgb(0x1A1410, 0.35)); c.setLineWidth(2.5); c.strokePath()
    return c.makeImage()!
}

/// Draw a sprite so its anchor sits on `ground`, at `k` icon pixels per sprite point.
func draw(_ c: CGContext, _ key: SpriteKey, ground: CGPoint, k: CGFloat, flip: Bool = false) {
    let s = SpriteFactory.shared.sprite(key)
    let w = s.size.width * k, h = s.size.height * k
    let rect = CGRect(x: ground.x - s.anchor.x * w, y: ground.y - s.anchor.y * h, width: w, height: h)
    c.saveGState()
    if flip {
        c.translateBy(x: rect.midX, y: 0); c.scaleBy(x: -1, y: 1); c.translateBy(x: -rect.midX, y: 0)
    }
    c.draw(s.cgImage, in: rect)
    c.restoreGState()
}

/// Draw a tile-space scene: terrain first, then things back to front.
func scene(_ c: CGContext, origin: CGPoint, k: CGFloat, n: Int, terrain: (Int, Int) -> Terrain,
           fences: [(EdgeKey, FenceType)] = [], things: [(SpriteKey, Vec2)]) {
    func at(_ v: Vec2) -> CGPoint { let p = Iso.toScreen(v); return CGPoint(x: origin.x + p.x * k, y: origin.y + p.y * k) }
    for d in 0..<(2 * n - 1) {
        for x in 0..<n { let y = d - x; if y >= 0 && y < n {
            draw(c, .terrain(terrain(x, y), variant: (x * 3 + y) % 4), ground: at(Vec2(Double(x) + 0.5, Double(y) + 0.5)), k: k)
        } }
    }
    var items: [(SpriteKey, Vec2)] = fences.map { (.fence($0.1, side: $0.0.side, damaged: false), $0.0.midpoint) }
    items += things
    for (key, v) in items.sorted(by: { Iso.depth($0.1) < Iso.depth($1.1) }) { draw(c, key, ground: at(v), k: k) }
}

// MARK: - Designs

let elephant = SpriteKey.animal(species: "elephant", pose: .stand, frame: 0, baby: false)

/// A — the title screen's little diorama: savanna, waterhole, acacia, elephant, on warm cream.
func diorama() -> CGImage {
    icon { c in
        linear(c, [rgb(0xFBF5EA), rgb(0xF6DDA8), rgb(0xE9B877)], from: CGPoint(x: 512, y: 924), to: CGPoint(x: 512, y: 100))
        radial(c, [rgb(0xFFF6DC, 0.9), rgb(0xFFF6DC, 0)], at: CGPoint(x: 700, y: 760), radius: 360)
        // Soft ground shadow.
        c.saveGState()
        c.setShadow(offset: .zero, blur: 40, color: rgb(0x1A1410, 0.35))
        c.addEllipse(in: CGRect(x: 170, y: 255, width: 680, height: 150)); c.setFillColor(rgb(0x1A1410, 0.18)); c.fillPath()
        c.restoreGState()
        let n = 3
        scene(c, origin: CGPoint(x: 512, y: 700), k: 3.9, n: n,
              terrain: { x, y in (x == 0 && y == 2) ? .water : ((x + y) % 3 == 1 ? .dirt : .savanna) },
              fences: (0..<n).map { (EdgeKey(n, $0, .west), FenceType.wood) },
              things: [(.object("acacia"), Vec2(0.55, 0.45)),
                       (.object("tallGrass"), Vec2(2.4, 0.5)),
                       (elephant, Vec2(1.75, 1.75))])
    }
}

/// B — an elephant at golden hour under an acacia, sun low behind.
func portrait() -> CGImage {
    icon { c in
        linear(c, [rgb(0xF9E3B4), rgb(0xF2B978), rgb(0xD98A55)], from: CGPoint(x: 512, y: 924), to: CGPoint(x: 512, y: 330))
        radial(c, [rgb(0xFFF4D6), rgb(0xFFE2A0, 0.85), rgb(0xFFE2A0, 0)], at: CGPoint(x: 640, y: 560), radius: 230)
        // Rolling savanna in two soft bands.
        func hill(_ y: CGFloat, _ amp: CGFloat, _ top: UInt32, _ bottom: UInt32) {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 0, y: y))
            p.addCurve(to: CGPoint(x: 1024, y: y + amp * 0.4), control1: CGPoint(x: 340, y: y + amp), control2: CGPoint(x: 700, y: y - amp))
            p.addLine(to: CGPoint(x: 1024, y: 0)); p.closeSubpath()
            c.saveGState(); c.addPath(p); c.clip()
            linear(c, [rgb(top), rgb(bottom)], from: CGPoint(x: 512, y: y + amp), to: CGPoint(x: 512, y: 100))
            c.restoreGState()
        }
        hill(420, 40, 0xC9A35E, 0xB08646)
        hill(330, 30, 0xD8B66C, 0xA9873F)
        draw(c, .object("acacia"), ground: CGPoint(x: 760, y: 400), k: 5.2)
        draw(c, .object("tallGrass"), ground: CGPoint(x: 250, y: 300), k: 5)
        draw(c, elephant, ground: CGPoint(x: 470, y: 250), k: 7.2)
    }
}

/// C — a green medallion: elephant and acacia on a savanna tile, framed in cream.
func badge() -> CGImage {
    icon { c in
        linear(c, [rgb(0x8DB067), rgb(0x6E9150), rgb(0x4E6D3A)], from: CGPoint(x: 512, y: 924), to: CGPoint(x: 512, y: 100))
        radial(c, [rgb(0xFFFFFF, 0.22), rgb(0xFFFFFF, 0)], at: CGPoint(x: 380, y: 760), radius: 420)
        let disc = CGRect(x: 192, y: 192, width: 640, height: 640)
        c.saveGState()
        c.setShadow(offset: CGSize(width: -8, height: -12), blur: 24, color: rgb(0x1A1410, 0.35))
        c.addEllipse(in: disc); c.setFillColor(rgb(0xF4EBDD)); c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addEllipse(in: disc.insetBy(dx: 22, dy: 22)); c.clip()
        linear(c, [rgb(0xFBF5EA), rgb(0xF6DDA8)], from: CGPoint(x: 512, y: 810), to: CGPoint(x: 512, y: 400))
        radial(c, [rgb(0xFFF6DC), rgb(0xFFF6DC, 0)], at: CGPoint(x: 620, y: 640), radius: 200)
        scene(c, origin: CGPoint(x: 512, y: 610), k: 4.1, n: 2,
              terrain: { x, y in (x + y) == 1 && x == 0 ? .dirt : .savanna },
              things: [(.object("acacia"), Vec2(0.4, 0.4)), (elephant, Vec2(1.25, 1.2))])
        c.restoreGState()
        c.addEllipse(in: disc.insetBy(dx: 22, dy: 22)); c.setStrokeColor(rgb(0xD99A3F, 0.9)); c.setLineWidth(8); c.strokePath()
        c.addEllipse(in: disc); c.setStrokeColor(rgb(0x1A1410, 0.3)); c.setLineWidth(2.5); c.strokePath()
    }
}

// MARK: - Output

func write(_ img: CGImage, _ url: URL) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let args = CommandLine.arguments
let out = URL(fileURLWithPath: args.count > 1 ? args[1] : "build/icon")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let designs: [(String, () -> CGImage)] = [("diorama", diorama), ("portrait", portrait), ("badge", badge)]
for (name, make) in designs where args.count < 3 || args[2] == name {
    write(make(), out.appendingPathComponent("\(name).png"))
    print("wrote \(name).png")
}
