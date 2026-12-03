import AppKit
import SpriteKit
import WildArt
import WildCore

// MARK: - Depth sorting

/// zPosition bands. With `ignoresSiblingOrder` every node's accumulated zPosition is global, so each band
/// is far enough apart that nothing from one band can overlap another.
enum ZBand {
    static let sky: CGFloat = -30_000        // camera-attached backdrop
    static let landSkirt: CGFloat = -20_000  // soft land edge under the terrain
    static let terrain: CGFloat = -10_000
    static let grid: CGFloat = -7_000
    static let litter: CGFloat = -6_000
    static let groundOverlay: CGFloat = -5_000  // hover diamond, rect previews, enclosure outline
    static let tint: CGFloat = 40_000          // day/night wash (camera child)
    static let preview: CGFloat = 50_000        // ghost sprites always on top
}

/// Isometric depth helpers. Larger = nearer the viewer. Everything standing on the ground gets
/// `zPosition = depth * 10 + bias`, where depth is `Iso.depth` of its ground point.
enum Depth {
    /// Fences use their edge midpoint: north/west edges of tile (x,y) sort at x+y+0.5, i.e. behind
    /// everything in tile (x,y) and in front of everything in the tiles behind it.
    static func fence(_ e: EdgeKey) -> Double { Iso.depth(e.midpoint) }

    /// Objects sort at their footprint centre.
    static func object(_ o: PlacedObject) -> Double { Iso.depth(objectCenter(o)) }

    /// Characters use the tile they stand in, refined by their position inside it (±0.45). This keeps
    /// them strictly between the fences on their tile's back and front edges (which a raw `x+y` cannot
    /// guarantee near the ends of an edge) while still sorting smoothly against objects on the same tile.
    static func character(_ p: Vec2) -> Double {
        let t = p.tile
        let base = Double(t.x + t.y) + 1
        let frac = max(-1, min(1, (p.x + p.y) - base))
        return base + frac * 0.45
    }

    static func z(_ depth: Double, bias: Double = 0) -> CGFloat { CGFloat(depth * 10 + bias) }

    static func objectCenter(_ o: PlacedObject) -> Vec2 {
        let w = Double(o.def?.width ?? 1), h = Double(o.def?.height ?? 1)
        return Vec2(Double(o.origin.x) + w / 2, Double(o.origin.y) + h / 2)
    }
}

// MARK: - Palette

enum Palette {
    static func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }

    static let skyTop = rgb(0xF2D6B8)
    static let skyBottom = rgb(0xF4EBDD)
    static let earthLight = rgb(0xC9A27A)
    static let earthDark = rgb(0x8E6C4E)
    static let valid = rgb(0x6FBF5E)
    static let invalid = rgb(0xE0574F)
    static let hover = rgb(0xFFF6E2)
    static let select = rgb(0xFFF2D8)
    static let selectEdge = rgb(0xF5B84A)
    static let grid = rgb(0x5A412D, 0.18)
}

// MARK: - Generated helper textures

enum HelperTextures {
    static let scale: CGFloat = 3

    private static func make(_ size: CGSize, _ draw: (CGContext, CGSize) -> Void) -> SKTexture {
        let w = max(1, Int(size.width * scale)), h = max(1, Int(size.height * scale))
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        draw(ctx, size)
        let tex = SKTexture(cgImage: ctx.makeImage()!)
        tex.filteringMode = .linear
        return tex
    }

    static func diamondPath(_ r: CGRect) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        return p
    }

    /// White diamond (tinted via colorBlendFactor): soft translucent fill + crisp rim. 64×32.
    static let diamond: SKTexture = make(CGSize(width: 64, height: 32)) { ctx, s in
        let r = CGRect(origin: .zero, size: s).insetBy(dx: 1.5, dy: 0.75)
        ctx.addPath(diamondPath(r))
        ctx.setFillColor(NSColor(white: 1, alpha: 0.38).cgColor)
        ctx.fillPath()
        ctx.addPath(diamondPath(r))
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.95).cgColor)
        ctx.setLineWidth(1.4)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    /// Soft selection ring (ellipse) drawn on the ground. 64×32.
    static let ring: SKTexture = make(CGSize(width: 64, height: 32)) { ctx, s in
        let r = CGRect(origin: .zero, size: s).insetBy(dx: 4, dy: 3)
        ctx.setShadow(offset: .zero, blur: 3, color: NSColor(white: 1, alpha: 0.9).cgColor)
        ctx.setFillColor(NSColor(white: 1, alpha: 0.22).cgColor)
        ctx.fillEllipse(in: r)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 1).cgColor)
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: r)
    }

    /// Vertical sky gradient for the backdrop behind the land.
    static let sky: SKTexture = make(CGSize(width: 4, height: 64)) { ctx, s in
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                           colors: [Palette.skyBottom.cgColor, Palette.skyTop.cgColor] as CFArray,
                           locations: [0, 1])!
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: s.height), options: [])
    }
}

// MARK: - Misc

extension Vec2 {
    var screen: CGPoint { Iso.toScreen(self) }
}

extension CGPoint {
    var tileSpace: Vec2 { Iso.toTileSpace(self) }
}

/// Stable per-tile hash (does not change between launches, unlike `Hasher`).
func stableHash(_ x: Int, _ y: Int, salt: UInt32 = 0) -> UInt32 {
    var h = UInt32(truncatingIfNeeded: x) &* 0x9E37_79B1 ^ UInt32(truncatingIfNeeded: y) &* 0x85EB_CA77 ^ salt
    h ^= h >> 15
    h = h &* 0x2C1B_3C6D
    h ^= h >> 12
    h = h &* 0x297A_2D39
    h ^= h >> 15
    return h
}

extension SKSpriteNode {
    /// Point this node at a baked sprite (texture, size and anchor).
    func apply(_ s: SpriteImage) {
        texture = s.texture
        size = s.size
        anchorPoint = s.anchor
    }
}

/// Where the renderer gets its sprites. Always `SpriteFactory.shared` in the game; the debug snapshot can
/// swap in diagnostic shapes to check geometry while the real art is still placeholder.
enum Sprites {
    static var override: ((SpriteKey) -> SpriteImage?)?

    static func get(_ key: SpriteKey) -> SpriteImage {
        if let o = override, let s = o(key) { return s }
        return SpriteFactory.shared.sprite(key)
    }

    static func get(_ key: SpriteKey, facingLeft: Bool) -> SpriteImage {
        guard facingLeft else { return get(key) }
        if let o = override, let s = o(key) { return s }
        return SpriteFactory.shared.sprite(key, facingLeft: true)
    }
}
