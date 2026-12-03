import CoreGraphics
import Foundation

/// Guest buildings and the entrance gate: charming little painted structures with colour-coded signage.
enum Buildings {
    static let size = CGSize(width: 66, height: 66)
    static let origin = P(33, 18)

    static func footprintShadow(_ c: Canvas, a: CGFloat = 23, b: CGFloat = 11.5) {
        Bake.castShadow(c, Shape.diamond(P(-6, -3.4), a, b), opacity: 0.3, blur: 2)
        Bake.castShadow(c, Shape.diamond(P(-1, -0.6), a * 0.95, b * 0.95), opacity: 0.2, blur: 0.9)
    }

    /// Striped awning projecting from the right wall above `u0...u1`.
    static func awning(_ c: Canvas, _ box: IsoBox, u0: CGFloat, u1: CGFloat, v: CGFloat, colors: (RGBA, RGBA), stripes: Int = 7, depth: CGFloat = 4.2) {
        let out = P(0.894, -0.447) * depth + P(0, -3.2)
        let n = stripes
        for i in 0..<n {
            let a = u0 + (u1 - u0) * CGFloat(i) / CGFloat(n)
            let b = u0 + (u1 - u0) * CGFloat(i + 1) / CGFloat(n)
            let p = Shape.poly([box.right(a, v), box.right(b, v), box.right(b, v) + out, box.right(a, v) + out])
            let col = i % 2 == 0 ? colors.0 : colors.1
            c.shade(p, Pal.from(col, spread: 0.6), highlight: 0.3, shadow: 0.2, lightDir: P(0.3, 1))
        }
        // scalloped valance
        let s0 = box.right(u0, v) + out, s1 = box.right(u1, v) + out
        for i in 0..<n {
            let a = s0.lerp(s1, CGFloat(i) / CGFloat(n)), b = s0.lerp(s1, CGFloat(i + 1) / CGFloat(n))
            let m = a.lerp(b, 0.5) + P(0, -1.3)
            let sc = CGMutablePath()
            sc.move(to: a); sc.addQuadCurve(to: b, control: m + P(0, -0.6)); sc.closeSubpath()
            c.fill(sc, (i % 2 == 0 ? colors.0 : colors.1).darker(0.08))
        }
        // shadow cast by the awning on the wall
        c.clipped(box.rightFace) {
            c.blurFill(Shape.poly([box.right(u0, v), box.right(u1, v), box.right(u1, v - 0.18), box.right(u0, v - 0.18)]), hex(0x2A2016, 0.3), blur: 0.8)
        }
    }

    /// A round sign on a little post above the roof.
    static func roundSign(_ c: Canvas, at p: CGPoint, r: CGFloat, ring: RGBA, face: RGBA, icon: (CGPoint, CGFloat) -> Void) {
        c.shade(Shape.limb(p + P(0, -r - 4), p + P(0, -r + 0.5), 1, 1), Pal(0x9AA0A6, 0x6D747A, 0x474D52), highlight: 0.3, shadow: 0.3)
        let disc = Shape.circle(p, r)
        c.shade(disc, Pal.from(ring, spread: 0.7), highlight: 0.5, shadow: 0.4)
        c.shade(Shape.circle(p + P(0.1, 0.1), r * 0.76), Pal.from(face, spread: 0.35), highlight: 0.5, shadow: 0.25)
        icon(p + P(0.1, 0.1), r * 0.76)
    }

    static func window(_ c: Canvas, _ path: CGPath, frame: RGBA, glass: RGBA = hex(0x40525C)) {
        c.shade(path, Pal(glass.lighter(0.25), glass, glass.darker(0.3)), highlight: 0.3, shadow: 0.4, lightDir: P(-1, -1))
        c.stroke(path, frame, 0.6)
    }

    // MARK: Snack stand

    static func snackStand() -> SpriteImage {
        Bake.scenery(size: size, origin: origin, soften: 0.4, shadow: { c in footprintShadow(c) }) { c in
            let box = IsoBox(c: .zero, a: 21, b: 10.5, h: 16)
            box.walls(c, pal: Pal(0xFBF1DC, 0xEBD9B6, 0xC2A986))
            // base trim
            c.shade(box.leftQuad(0, 1, 0, 0.12), Pal(0xC75B4A, 0xA8443A, 0x7A2E28), highlight: 0.1, shadow: 0.2)
            c.shade(box.rightQuad(0, 1, 0, 0.12), Pal(0xE07A62, 0xC75B4A, 0x9A3E33), highlight: 0.3, shadow: 0.2)
            // serving window + counter
            let win = box.rightQuad(0.16, 0.86, 0.38, 0.78)
            c.shade(win, Pal(0x6A4A38, 0x4A3328, 0x2C1E17), highlight: 0, shadow: 0.4, lightDir: P(-1, -1))
            c.blob(box.right(0.5, 0.5), 5, 2.5, hex(0xF2B43C, 0.45))   // warm interior glow
            let counter = Shape.poly([box.right(0.12, 0.38), box.right(0.9, 0.38), box.right(0.9, 0.38) + P(1.6, -1.6), box.right(0.12, 0.38) + P(1.6, -1.6)])
            c.shade(counter, Pal(0xE0B98A, 0xB98D5E, 0x8A6440), highlight: 0.4, shadow: 0.2)
            // little food items on the counter
            for (u, col) in [(0.3, hex(0xE8A23C)), (0.5, hex(0xD9653F)), (0.7, hex(0xF2D06B))] as [(CGFloat, RGBA)] {
                c.shade(Shape.ellipse(box.right(u, 0.42) + P(0.8, -0.2), 1.1, 0.8), Pal.from(col, spread: 0.6), highlight: 0.5, shadow: 0.2)
            }
            // menu board on the left wall
            let board = box.leftQuad(0.25, 0.75, 0.35, 0.8)
            c.shade(board, Pal(0x5B6B58, 0x3E4C3D, 0x2A3329), highlight: 0.2, shadow: 0.3)
            for v: CGFloat in [0.48, 0.58, 0.68] {
                c.stroke(Shape.curve([box.left(0.32, v), box.left(0.66, v)]), hex(0xF4EBDD, 0.7), 0.45)
            }
            // roof slab
            let roof = IsoBox(c: P(0, box.h), a: 23, b: 11.5, h: 2)
            roof.walls(c, pal: Pal(0xE07A62, 0xC75B4A, 0x8E3A31))
            roof.top(c, pal: Pal(0xF0D9B5, 0xD9BD92, 0xAF946C))
            awning(c, box, u0: 0.06, u1: 0.96, v: 0.98, colors: (hex(0xD9493E), hex(0xFBF1DC)))
            // sign: a big pretzel-ish snack on a red disc
            roundSign(c, at: P(2, box.h + 13), r: 7, ring: hex(0xD9493E), face: hex(0xFBE7B5)) { p, r in
                let bun = Shape.ellipse(p + P(0, 1.2), r * 0.72, r * 0.38)
                c.shade(bun, Pal(0xF6C878, 0xE0A04A, 0xB0742C), highlight: 0.6, shadow: 0.3)
                c.shade(Shape.ellipse(p + P(0, -0.5), r * 0.78, r * 0.18), Pal(0xA8D07A, 0x6FA34A, 0x4A7A30), highlight: 0.3, shadow: 0.2)
                c.shade(Shape.ellipse(p + P(0, -1.7), r * 0.7, r * 0.3), Pal(0xF6C878, 0xE0A04A, 0xB0742C), highlight: 0.4, shadow: 0.3)
            }
        }
    }

    // MARK: Drink stand

    static func drinkStand() -> SpriteImage {
        Bake.scenery(size: size, origin: origin, soften: 0.4, shadow: { c in footprintShadow(c, a: 21, b: 10.5) }) { c in
            let box = IsoBox(c: .zero, a: 19, b: 9.5, h: 15)
            box.walls(c, pal: Pal(0xF2F7FA, 0xD5E4EC, 0xA3B9C6))
            c.shade(box.leftQuad(0, 1, 0, 0.12), Pal(0x4F8FC6, 0x3A77AE, 0x285A88), highlight: 0.1, shadow: 0.2)
            c.shade(box.rightQuad(0, 1, 0, 0.12), Pal(0x6FAADB, 0x4F8FC6, 0x336D9E), highlight: 0.3, shadow: 0.2)
            let win = box.rightQuad(0.18, 0.84, 0.38, 0.78)
            c.shade(win, Pal(0x4D5E6A, 0x34424C, 0x222B32), highlight: 0, shadow: 0.4, lightDir: P(-1, -1))
            c.blob(box.right(0.5, 0.55), 5, 2.5, hex(0x8FD3E8, 0.4))
            let counter = Shape.poly([box.right(0.12, 0.38), box.right(0.9, 0.38), box.right(0.9, 0.38) + P(1.6, -1.6), box.right(0.12, 0.38) + P(1.6, -1.6)])
            c.shade(counter, Pal(0xD9E6EE, 0xB2C6D3, 0x8299A8), highlight: 0.4, shadow: 0.2)
            for (u, col) in [(0.32, hex(0xF28A3C)), (0.52, hex(0x5BB0D9)), (0.72, hex(0xE85F6B))] as [(CGFloat, RGBA)] {
                let p = box.right(u, 0.42) + P(0.8, 0)
                c.shade(Shape.roundRect(CGRect(x: p.x - 0.7, y: p.y - 0.3, width: 1.4, height: 2.2), 0.4), Pal.from(col, spread: 0.6), highlight: 0.5, shadow: 0.2)
            }
            // cooler box at the left wall
            let cooler = IsoBox(c: box.left(0.5, 0) + P(-2.2, -1.1), a: 4, b: 2, h: 4.5)
            cooler.walls(c, pal: Pal(0x6FAADB, 0x4F8FC6, 0x2E6593))
            cooler.top(c, pal: Pal(0xF2F7FA, 0xD5E4EC, 0xA3B9C6))
            let roof = IsoBox(c: P(0, box.h), a: 21, b: 10.5, h: 2)
            roof.walls(c, pal: Pal(0x6FAADB, 0x4F8FC6, 0x2E6593))
            roof.top(c, pal: Pal(0xE6F0F5, 0xC9DAE3, 0x9FB4C0))
            awning(c, box, u0: 0.06, u1: 0.96, v: 0.98, colors: (hex(0x3F8FD2), hex(0xF5FAFC)))
            // sign: a cup with a straw
            roundSign(c, at: P(1, box.h + 13), r: 6.8, ring: hex(0x3F8FD2), face: hex(0xE8F6FB)) { p, r in
                let cup = Shape.poly([p + P(-r * 0.42, r * 0.45), p + P(r * 0.42, r * 0.45), p + P(r * 0.3, -r * 0.62), p + P(-r * 0.3, -r * 0.62)])
                c.stroke(Shape.curve([p + P(0.3, r * 0.4), p + P(1.2, r * 0.85), p + P(2.4, r * 0.95)]), hex(0xE85F6B), 0.8)
                c.shade(cup, Pal(0xF7B36A, 0xF28A3C, 0xC8641E), highlight: 0.5, shadow: 0.3)
                c.shade(Shape.ellipse(p + P(0, r * 0.45), r * 0.44, r * 0.14), Pal(0xFFFFFF, 0xF2F2F2, 0xD8D8D8), highlight: 0.2, shadow: 0.1)
            }
        }
    }

    // MARK: Gift shop

    static func giftShop() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 66, height: 70), origin: origin, soften: 0.4, shadow: { c in footprintShadow(c, a: 25, b: 12.5) }) { c in
            let box = IsoBox(c: .zero, a: 23, b: 11.5, h: 17)
            box.walls(c, pal: Pal(0xEFE1F4, 0xD6C0E3, 0xA88CBC))
            // timber corner posts
            for p in [box.L, box.B, box.R] {
                c.shade(Shape.limb(p, p + P(0, box.h), 1.6, 1.6), Pal(0xB58AC9, 0x8E62A6, 0x6A4580), highlight: 0.3, shadow: 0.3)
            }
            // display window on the left
            let lw = box.leftQuad(0.18, 0.78, 0.3, 0.78)
            window(c, lw, frame: hex(0xFFFFFF, 0.85), glass: hex(0x6A8796))
            c.clipped(lw) {
                c.blob(box.left(0.35, 0.4), 1.8, 1.8, hex(0xF2C14E, 0.9))
                c.blob(box.left(0.6, 0.42), 2, 2, hex(0xE85F6B, 0.85))
                c.blurStroke(Shape.curve([box.left(0.2, 0.5), box.left(0.45, 0.8)]), hex(0xFFFFFF, 0.5), width: 0.8, blur: 0.3)
            }
            // door on the right wall
            let door = box.rightQuad(0.36, 0.64, 0, 0.7)
            c.shade(door, Pal(0x4E9C94, 0x2F7A73, 0x1D5550), highlight: 0.3, shadow: 0.4)
            c.fill(Shape.circle(box.right(0.6, 0.35), 0.4), hex(0xF2C14E))
            c.shade(box.rightQuad(0.39, 0.61, 0.42, 0.64), Pal(0xA8D6E0, 0x7FB6C4, 0x5A8E9C), highlight: 0.5, shadow: 0.2)
            // flower box under the right window
            let rw = box.rightQuad(0.72, 0.92, 0.38, 0.72)
            window(c, rw, frame: hex(0xFFFFFF, 0.85), glass: hex(0x6A8796))
            awning(c, box, u0: 0.3, u1: 0.7, v: 0.82, colors: (hex(0x2F9C90), hex(0xF5EEF8)), stripes: 5, depth: 3)
            box.hipRoof(c, rise: 14, overhang: 3.5, pal: Pal(0x6CC2B5, 0x3E9A8D, 0x23685F))
            // roof tile rows
            // sign: gift box on a purple disc
            roundSign(c, at: P(0, box.h + 19), r: 7, ring: hex(0x8E5BB5), face: hex(0xFBEFF8)) { p, r in
                let boxP = Shape.roundRect(CGRect(x: p.x - r * 0.55, y: p.y - r * 0.6, width: r * 1.1, height: r * 0.95), 0.6)
                c.shade(boxP, Pal(0xF6A0B8, 0xE8648A, 0xB83F66), highlight: 0.5, shadow: 0.3)
                c.fill(Shape.poly([P(p.x - 0.5, p.y - r * 0.6), P(p.x + 0.5, p.y - r * 0.6), P(p.x + 0.5, p.y + r * 0.35), P(p.x - 0.5, p.y + r * 0.35)]), hex(0xF6CF5C))
                c.fill(Shape.ellipse(p + P(-1.2, r * 0.48), 1.3, 0.8, rotation: 0.4), hex(0xF6CF5C))
                c.fill(Shape.ellipse(p + P(1.2, r * 0.48), 1.3, 0.8, rotation: -0.4), hex(0xF6CF5C))
            }
        }
    }

    // MARK: Restroom

    static func restroom() -> SpriteImage {
        Bake.scenery(size: size, origin: origin, soften: 0.4, shadow: { c in footprintShadow(c, a: 22, b: 11) }) { c in
            let box = IsoBox(c: .zero, a: 20, b: 10, h: 15)
            box.walls(c, pal: Pal(0xE6F4EC, 0xC6E0D2, 0x93B6A4))
            c.shade(box.leftQuad(0, 1, 0, 0.14), Pal(0xB3B8B0, 0x8E948B, 0x676C64), highlight: 0.1, shadow: 0.2)
            c.shade(box.rightQuad(0, 1, 0, 0.14), Pal(0xC9CEC5, 0xA3A99F, 0x7B8077), highlight: 0.3, shadow: 0.2)
            // two doors with coloured plaques
            for (u0, col) in [(0.14, hex(0x4F8FC6)), (0.56, hex(0xE57FA0))] as [(CGFloat, RGBA)] {
                let door = box.rightQuad(u0, u0 + 0.3, 0.12, 0.72)
                c.shade(door, Pal(0x8FB6A8, 0x5F8C7D, 0x3F6658), highlight: 0.3, shadow: 0.35)
                let plaque = box.right(u0 + 0.15, 0.86)
                c.shade(Shape.ellipse(plaque, 2.3, 2.2), Pal.from(col, spread: 0.6), highlight: 0.5, shadow: 0.3)
                c.fill(Shape.circle(plaque + P(0, 0.9), 0.55), hex(0xFFFFFF, 0.95))
                c.fill(Shape.poly([plaque + P(-0.8, -1.3), plaque + P(0.8, -1.3), plaque + P(0.5, 0.25), plaque + P(-0.5, 0.25)]), hex(0xFFFFFF, 0.95))
            }
            // small high windows on the left wall
            for u: CGFloat in [0.3, 0.65] {
                window(c, box.leftQuad(u - 0.09, u + 0.09, 0.62, 0.82), frame: hex(0xFFFFFF, 0.8), glass: hex(0x7A9AA8))
            }
            box.hipRoof(c, rise: 9, overhang: 3, pal: Pal(0x9DB0BC, 0x6F8593, 0x4A5C68))
            // vent
            let vent = IsoBox(c: P(4, box.h + 6), a: 1.8, b: 0.9, h: 4)
            vent.walls(c, pal: Pal(0xD8DCD6, 0xB0B6AE, 0x80867E))
        }
    }

    // MARK: Entrance gate

    static func entrance() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 74, height: 72), origin: P(37, 18), soften: 0.4, shadow: { c in
            for x: CGFloat in [-25, 25] {
                Bake.castShadow(c, Shape.diamond(P(x - 7, -4), 7, 3.5), opacity: 0.3, blur: 1.8)
            }
            Bake.castShadow(c, Shape.poly([P(-30, -6), P(20, -6), P(18, -10), P(-32, -10)]), opacity: 0.16, blur: 2.4)
        }) { c in
            let stone = Pal(0xE9DFCC, 0xC8B89A, 0x8E7E63)
            func pillar(_ x: CGFloat) {
                let base = IsoBox(c: P(x, 0), a: 5.2, b: 2.6, h: 3)
                base.walls(c, pal: stone.darker(0.08))
                base.top(c, pal: stone)
                let col = IsoBox(c: P(x, 3), a: 4.2, b: 2.1, h: 30)
                col.walls(c, pal: stone)
                // stone courses
                for i in 1..<7 {
                    let v = CGFloat(i) / 7
                    c.stroke(Shape.curve([col.left(0, v), col.left(1, v), col.right(1, v)]), stone.dark.alpha(0.3), 0.3)
                }
                let cap = IsoBox(c: P(x, 33), a: 5.4, b: 2.7, h: 2.2)
                cap.walls(c, pal: stone.lighter(0.05))
                cap.top(c, pal: stone.lighter(0.1))
                // lantern ball
                c.shade(Shape.circle(P(x, 38.4), 2.4), Pal(0xFFF2C4, 0xF2C14E, 0xC08A2A), highlight: 0.6, shadow: 0.3)
            }
            pillar(-25)
            // gate leaves: open, swung inward (simple bars)
            let iron = hex(0x3E4A44)
            for x: CGFloat in [-20, -16, 16, 20] {
                c.stroke(Shape.curve([P(x, 0.5), P(x, 14)]), iron.alpha(0.85), 0.7)
            }
            c.stroke(Shape.curve([P(-21, 13.5), P(-15, 14.5)]), iron.alpha(0.85), 0.8)
            c.stroke(Shape.curve([P(15, 14.5), P(21, 13.5)]), iron.alpha(0.85), 0.8)
            // arch
            let archTop = Shape.curve([P(-28, 33), P(-14, 41), P(0, 44), P(14, 41), P(28, 33)])
            let archBand = archTop.copy(strokingWithWidth: 6.5, lineCap: .butt, lineJoin: .round, miterLimit: 4)
            c.shade(archBand, Pal(0x8CC48A, 0x4E9A5A, 0x2E6A3C), highlight: 0.5, shadow: 0.35, lightDir: P(0.3, 1))
            c.stroke(Shape.curve([P(-28, 36.2), P(-14, 44.2), P(0, 47.2), P(14, 44.2), P(28, 36.2)]), hex(0xF2C14E), 0.8)
            c.stroke(Shape.curve([P(-28, 29.8), P(-14, 37.8), P(0, 40.8), P(14, 37.8), P(28, 29.8)]), hex(0xF2C14E), 0.8)
            // little dots on the banner (no text)
            for i in 0..<9 {
                let t = CGFloat(i) / 8
                let x = -22 + t * 44
                let y = 33 + 11 * (1 - pow((x / 28), 2)) * 0.95 + 0.2
                if abs(x) > 7 { c.fill(Shape.circle(P(x, y), 0.8), hex(0xF8EBC4, 0.9)) }
            }
            pillar(25)
            // emblem: leaf on a gold disc
            let ep = P(0, 45)
            c.shade(Shape.circle(ep, 7.2), Pal(0xFBE08A, 0xF2C14E, 0xB88A22), highlight: 0.6, shadow: 0.4)
            c.shade(Shape.circle(ep, 5.6), Pal(0xFFF8E4, 0xF6ECD0, 0xD8C8A4), highlight: 0.5, shadow: 0.25)
            let leaf = Shape.blob([ep + P(-3.2, -2.6), ep + P(-1.6, 1.6), ep + P(2.8, 3.4), ep + P(1.8, -1.2)], tension: 0.9)
            c.shade(leaf, Pal(0x9CCB82, 0x5A9A50, 0x356B34), highlight: 0.5, shadow: 0.3)
            c.stroke(Shape.curve([ep + P(-3, -2.4), ep + P(0, 0.2), ep + P(2.6, 3.1)]), hex(0xE8F2D8, 0.8), 0.4)
            // pennant flags on the pillars
            for (x, col) in [(-25.0, hex(0xE0584E)), (25.0, hex(0x4F9DD1))] as [(CGFloat, RGBA)] {
                c.stroke(Shape.curve([P(x, 40.5), P(x, 48)]), hex(0x6D5A44), 0.5)
                c.shade(Shape.poly([P(x, 48), P(x + 5, 46.6), P(x, 45.2)]), Pal.from(col, spread: 0.5), highlight: 0.4, shadow: 0.2)
            }
        }
    }
}
