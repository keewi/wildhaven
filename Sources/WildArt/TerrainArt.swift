import CoreGraphics
import Foundation
import WildCore

/// Painterly ground diamonds. The sprite is a little larger than the 64×32 tile: the diamond itself is
/// fully opaque and the extra margin feathers out so neighbouring terrains blend instead of meeting in
/// hard lines.
enum TerrainArt {
    static let tileW: CGFloat = 64, tileH: CGFloat = 32
    /// How far the feather extends beyond the diamond (relative to the diamond size).
    static let feather: CGFloat = 0.125
    static let size = CGSize(width: tileW * (1 + feather), height: tileH * (1 + feather))

    static func palette(_ t: Terrain) -> Pal {
        switch t {
        case .grass: return Pal(0xD3E3B3, 0xA9C48A, 0x7FA066)
        case .savanna: return Pal(0xE3D59A, 0xC9B46E, 0xA8934F)
        case .dirt: return Pal(0xC9A27A, 0xA9825C, 0x7E6044)
        case .sand: return Pal(0xF0E0BE, 0xE2CDA3, 0xC9B183)
        case .rock: return Pal(0xBDB6AA, 0xA39C90, 0x857E73)
        case .snow: return Pal(0xF7F8FA, 0xE3EAF0, 0xC6D2DC)
        case .water: return Pal(0xD8ECF2, 0xA2C9D7, 0x7397A6)
        case .path: return Pal(0xF0E0BE, 0xDCC49A, 0xC8B288)
        }
    }

    /// Alpha mask (alpha-only image): opaque inside the diamond, smooth fade across the feather margin.
    static let mask: CGImage = {
        let s = SpriteFactory.bakeScale
        let w = Int(size.width * s), h = Int(size.height * s)
        var px = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let px0 = (CGFloat(x) + 0.5) / s - size.width / 2
                let py0 = (CGFloat(y) + 0.5) / s - size.height / 2
                let d = abs(px0) / (tileW / 2) + abs(py0) / (tileH / 2)
                var a: CGFloat
                if d <= 1 { a = 1 } else {
                    let t = min(1, (d - 1) / feather)
                    a = 1 - t * t * (3 - 2 * t)
                    a *= a
                }
                px[y * w + x] = UInt8(max(0, min(255, a * 255)))
            }
        }
        // An image whose alpha channel is the mask (drawn with .destinationIn to cut the tile out).
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) { rgba[i * 4 + 3] = px[i] }
        let ctx = CGContext(data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: RGBA.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }()

    /// Water only: coverage of the constant "seam colour" band hugging the diamond edge. Zero in the middle of
    /// the tile, rising to 1 just inside the diamond and staying 1 across the feather margin.
    static let waterEdgeMask: CGImage = {
        let s = SpriteFactory.bakeScale
        let w = Int(size.width * s), h = Int(size.height * s)
        var px = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let px0 = (CGFloat(x) + 0.5) / s - size.width / 2
                let py0 = (CGFloat(y) + 0.5) / s - size.height / 2
                let d = abs(px0) / (tileW / 2) + abs(py0) / (tileH / 2)
                let t = max(0, min(1, (d - 0.62) / (0.94 - 0.62)))
                px[y * w + x] = UInt8(max(0, min(255, t * t * (3 - 2 * t) * 255)))
            }
        }
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        return ctx.makeImage()!
    }()

    /// The single colour every water tile has along its edge, so neighbouring water tiles (and their
    /// overlapping feathers) meet without a visible seam.
    static let waterEdge = Pal(0xD8ECF2, 0xA2C9D7, 0x7397A6).mid.mix(hex(0x7397A6), 0.22)

    static func make(_ t: Terrain, variant: Int) -> SpriteImage {
        let v = ((variant % 4) + 4) % 4
        let c = Canvas(size: size, origin: P(size.width / 2, size.height / 2))
        var rng = RNG("terrain-\(t.rawValue)-\(v)")
        let pal = palette(t)
        let r = c.bounds
        // Paint the whole canvas opaque, then apply the feathered diamond as alpha ONCE at the end.
        // (Clipping every layer to the soft mask made layers stack up in the feather margin: alpha grew past
        // the intended falloff and the lighter under-layers bled through, leaving a thin light line wherever
        // one tile's feather lay over its neighbour. That was the faint diamond seam, most visible on water.)
        c.ctx.saveGState()
        // Base: very gentle top-right light so tiles don't form a visible grid.
        c.linear([pal.mid.mix(pal.dark, 0.10), pal.mid, pal.mid.mix(pal.light, 0.14)],
                 from: P(-20, -12), to: P(20, 12))
        switch t {
        case .water: paintWater(c, pal, &rng, v)
        case .path: paintPath(c, pal, &rng)
        default: paintGround(c, t, pal, &rng)
        }
        if t == .water {
            // Seam fix: the tile's lighting gradient, deep-water centre and streaks all differ per tile, so
            // two water tiles used to meet with a faint light/dark diamond line along their shared edge.
            // Fade every water tile to one constant colour toward its edge (and across the feather margin),
            // so adjacent water tiles and their overlapping feathers are identical where they meet.
            c.grain(0.06)
            c.group {
                c.ctx.clip(to: r, mask: waterEdgeMask)
                c.ctx.setFillColor(waterEdge.cg)
                c.ctx.fill(r.insetBy(dx: -2, dy: -2))
            }
        }
        c.ctx.restoreGState()
        if t != .water { c.grain(0.11) }
        c.group {
            c.ctx.setBlendMode(.destinationIn)
            c.ctx.draw(mask, in: r)
        }
        return Bake.finish(c.image(), size: size, anchor: P(0.5, 0.5))
    }

    /// Random point inside the (slightly enlarged) diamond.
    static func pointInDiamond(_ rng: inout RNG, _ k: CGFloat = 1.05) -> CGPoint {
        while true {
            let x = rng.range(-1, 1), y = rng.range(-1, 1)
            if abs(x) + abs(y) <= 1 { return P(x * tileW / 2 * k, y * tileH / 2 * k) }
        }
    }

    static func mottle(_ c: Canvas, _ pal: Pal, _ rng: inout RNG, count: Int, strength: CGFloat) {
        for i in 0..<count {
            let p = pointInDiamond(&rng, 1.1)
            let rx = rng.range(9, 20), ry = rx * rng.range(0.42, 0.6)
            let col: RGBA
            switch i % 3 {
            case 0: col = pal.light.alpha(strength * rng.range(0.6, 1))
            case 1: col = pal.dark.alpha(strength * rng.range(0.5, 0.9))
            default: col = pal.mid.mix(pal.light, 0.5).alpha(strength * 0.8)
            }
            c.blob(p, rx, ry, col, rotation: rng.range(-0.3, 0.3))
        }
    }

    static func paintGround(_ c: Canvas, _ t: Terrain, _ pal: Pal, _ rng: inout RNG) {
        mottle(c, pal, &rng, count: 9, strength: t == .snow ? 0.55 : 0.42)
        switch t {
        case .grass:
            for _ in 0..<26 {
                let p = pointInDiamond(&rng, 0.98)
                let dark = rng.unit() < 0.55
                let col = dark ? pal.dark.alpha(0.42) : pal.light.lighter(0.2).alpha(0.55)
                for k in 0..<3 {
                    let ang = CGFloat.pi / 2 + rng.range(-0.55, 0.55)
                    let len = rng.range(1.2, 2.4)
                    let base = p + P(CGFloat(k - 1) * 0.6, 0)
                    c.stroke(Shape.curve([base, base + P(cos(ang) * len * 0.5 + 0.2, sin(ang) * len * 0.5), base + P(cos(ang) * len, sin(ang) * len)]),
                             col, 0.45)
                }
            }
            for _ in 0..<5 { c.blob(pointInDiamond(&rng, 0.9), 2.2, 1.1, hex(0xE9F2C9, 0.45)) }
        case .savanna:
            for _ in 0..<22 {
                let p = pointInDiamond(&rng, 0.98)
                let col = rng.unit() < 0.5 ? hex(0x9C8443, 0.42) : hex(0xF2E6B4, 0.6)
                for k in 0..<4 {
                    let ang = CGFloat.pi / 2 + rng.range(-0.7, 0.7)
                    let len = rng.range(1.8, 3.4)
                    let base = p + P(CGFloat(k) * 0.55 - 0.8, 0)
                    c.stroke(Shape.curve([base, base + P(cos(ang) * len * 0.5 + 0.25, sin(ang) * len * 0.5), base + P(cos(ang) * len + 0.3, sin(ang) * len)]),
                             col, 0.4)
                }
            }
        case .dirt:
            for _ in 0..<10 {
                let p = pointInDiamond(&rng, 0.95)
                c.blob(p, rng.range(2, 4.5), rng.range(1, 2), pal.dark.alpha(0.35))
            }
            for _ in 0..<14 {
                let p = pointInDiamond(&rng, 0.95)
                let r = rng.range(0.35, 0.7)
                c.fill(Shape.ellipse(p, r * 1.3, r), pal.dark.darker(0.1).alpha(0.55))
                c.fill(Shape.ellipse(p + P(0.15, 0.15), r * 0.8, r * 0.5), pal.light.alpha(0.6))
            }
        case .sand:
            for _ in 0..<6 {
                let p = pointInDiamond(&rng, 0.8)
                let w = rng.range(8, 14)
                let pts = [p + P(-w / 2, -w * 0.2), p + P(0, rng.range(-0.6, 0.6)), p + P(w / 2, w * 0.18)]
                c.blurStroke(Shape.curve(pts), pal.dark.alpha(0.35), width: 0.7, blur: 0.4)
                c.blurStroke(Shape.curve(pts.map { $0 + P(0.3, 0.6) }), pal.light.lighter(0.4).alpha(0.6), width: 0.6, blur: 0.35)
            }
            for _ in 0..<12 {
                c.fill(Shape.circle(pointInDiamond(&rng, 0.95), rng.range(0.2, 0.35)), pal.dark.alpha(0.4))
            }
        case .rock:
            for _ in 0..<7 {
                let p = pointInDiamond(&rng, 0.9)
                let rx = rng.range(3.5, 7), ry = rx * 0.5
                var pts: [CGPoint] = []
                let n = 6
                for i in 0..<n {
                    let a = CGFloat(i) / CGFloat(n) * .pi * 2 + rng.range(-0.2, 0.2)
                    let k = rng.range(0.75, 1.1)
                    pts.append(p + P(cos(a) * rx * k, sin(a) * ry * k))
                }
                let slab = Shape.blob(pts, tension: 0.7)
                c.blurFill(Shape.transformed(slab, CGAffineTransform(translationX: -0.9, y: -0.6)), pal.dark.darker(0.2).alpha(0.4), blur: 0.7)
                c.shade(slab, Pal(pal.light.lighter(0.15), pal.mid.mix(pal.light, 0.3), pal.mid.darker(0.05)), highlight: 0.45, shadow: 0.3)
            }
            for _ in 0..<5 {
                let p = pointInDiamond(&rng, 0.9)
                c.stroke(Shape.curve([p, p + P(rng.range(1, 3), rng.range(-1, 1)), p + P(rng.range(3, 5), rng.range(-1.5, 1.5))]),
                         pal.dark.darker(0.25).alpha(0.4), 0.3)
            }
        case .snow:
            for _ in 0..<5 {
                let p = pointInDiamond(&rng, 0.85)
                c.blob(p + P(-1.5, -1), rng.range(6, 10), rng.range(2, 3.5), hex(0xAFC3D6, 0.45))
                c.blob(p + P(0.8, 0.6), rng.range(5, 8), rng.range(1.6, 2.6), hex(0xFFFFFF, 0.85))
            }
            for _ in 0..<10 {
                c.fill(Shape.circle(pointInDiamond(&rng, 0.95), 0.25), hex(0xFFFFFF, 0.95))
            }
        default: break
        }
    }

    static func paintWater(_ c: Canvas, _ pal: Pal, _ rng: inout RNG, _ v: Int) {
        // Deeper water darker in the middle, soft lighter shallows feathering out.
        c.blob(P(-2, -1), 26, 13, pal.dark.alpha(0.55))
        c.blob(P(rng.range(-8, 8), rng.range(-4, 4)), 14, 6, hex(0x5E8796, 0.35))
        // Soft highlight streaks running along the iso axis.
        let slope: CGFloat = -0.4636   // atan(0.5) downward right
        for i in 0..<5 {
            let p = pointInDiamond(&rng, 0.8)
            let len = rng.range(6, 12)
            let rot = (i % 2 == 0) ? slope * -1 : slope
            c.blob(p, len, 0.9, pal.light.lighter(0.4).alpha(0.75), rotation: rot * 0.5)
            c.blob(p + P(0, -1.0), len * 0.8, 0.7, pal.dark.alpha(0.25), rotation: rot * 0.5)
        }
        for _ in 0..<4 {
            let p = pointInDiamond(&rng, 0.8)
            c.blob(p, rng.range(1.5, 2.5), 0.45, hex(0xFFFFFF, 0.9), rotation: 0.2)
        }
    }

    static func paintPath(_ c: Canvas, _ pal: Pal, _ rng: inout RNG) {
        // Lighter centre, slightly darker feathered edges.
        c.clipped(Shape.diamond(.zero, 40, 20)) {
            c.linear([hex(0xDCC49A), hex(0xDCC49A)], from: P(0, 0), to: P(1, 1))
        }
        c.blob(P(0, 0), 31, 15.5, hex(0xF0E0BE), core: 0.55)
        c.blob(P(4, 2), 16, 8, hex(0xF7ECD2, 0.6))
        for _ in 0..<6 {
            c.blob(pointInDiamond(&rng, 0.8), rng.range(4, 8), rng.range(2, 3.5), hex(0xD9C29A, 0.35))
        }
        // Pebbles
        for _ in 0..<16 {
            let p = pointInDiamond(&rng, 0.92)
            let r = rng.range(0.4, 0.85)
            c.fill(Shape.ellipse(p + P(-0.2, -0.2), r * 1.25, r * 0.85), hex(0xA89270, 0.45))
            c.fill(Shape.ellipse(p, r * 1.2, r * 0.8), hex(0xC8B288))
            c.fill(Shape.ellipse(p + P(r * 0.3, r * 0.25), r * 0.5, r * 0.3), hex(0xEADBB8, 0.9))
        }
    }
}
