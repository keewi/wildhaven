import CoreGraphics
import Foundation
import WildCore

/// Fence segments for one tile edge. The anchor is the edge midpoint at ground level.
/// North = the diamond's top-right edge (runs down-right), west = top-left edge (runs up-right).
enum FenceArt {
    static let size = CGSize(width: 46, height: 42)
    static let origin = P(23, 15)

    /// One edge run in sprite space: `a`→`b` along the ground, `toward` = unit screen vector pointing
    /// across the edge toward the viewer.
    struct Run {
        let a: CGPoint, b: CGPoint, toward: CGPoint
        /// Parameter order from far to near (for painter's ordering).
        let farToNear: Bool

        func base(_ t: CGFloat) -> CGPoint { a.lerp(b, t) }
        func at(_ t: CGFloat, _ h: CGFloat) -> CGPoint { base(t) + P(0, h) }
        /// Face polygon between t0..t1, heights h0..h1, pushed toward the viewer by `d`.
        func band(_ t0: CGFloat, _ t1: CGFloat, _ h0: CGFloat, _ h1: CGFloat, _ d: CGFloat = 0) -> CGPath {
            let o = toward * d
            return Shape.poly([at(t0, h0) + o, at(t1, h0) + o, at(t1, h1) + o, at(t0, h1) + o])
        }
        var ts: [CGFloat] { farToNear ? [0, 0.5, 1] : [1, 0.5, 0] }
    }

    static func run(_ side: EdgeSide) -> Run {
        switch side {
        case .north: return Run(a: P(-16, 8), b: P(16, -8), toward: P(-0.894, -0.447), farToNear: true)
        case .west: return Run(a: P(-16, -8), b: P(16, 8), toward: P(0.894, -0.447), farToNear: false)
        }
    }

    /// Keeper gate: placeholder until the art team paints a proper one.
    static func gate(_ type: FenceType, side: EdgeSide) -> SpriteImage {
        make(type, side: side, damaged: false)
    }

    static func make(_ type: FenceType, side: EdgeSide, damaged: Bool) -> SpriteImage {
        let r = run(side)
        // North faces look away from the sun; west faces catch more of it.
        let faceLight: CGFloat = side == .west ? 0.08 : -0.06
        let height: CGFloat
        switch type {
        case .wood: height = 12
        case .chainLink: height = 13
        case .stone: height = 9
        case .glass: height = 12
        }
        let shadowOpacity: CGFloat = (type == .glass) ? 0.14 : (type == .chainLink ? 0.18 : 0.26)
        return Bake.scenery(size: size, origin: origin, soften: 0.45, shadow: { c in
            let s = P(-5.5, -3.6) * (height / 12)
            let poly = Shape.poly([r.base(0), r.base(1), r.base(1) + s, r.base(0) + s])
            Bake.castShadow(c, poly, opacity: shadowOpacity * (damaged ? 0.8 : 1), blur: 1.4)
            // contact darkening right along the base
            c.blurStroke(Shape.curve([r.base(0), r.base(1)]), hex(0x2A2016, 0.18), width: 1.6, blur: 0.7)
        }) { c in
            switch type {
            case .wood: wood(c, r, damaged, faceLight)
            case .chainLink: chainLink(c, r, damaged, faceLight)
            case .stone: stone(c, r, damaged, faceLight, side)
            case .glass: glass(c, r, damaged, faceLight)
            }
        }
    }

    // MARK: Pieces

    static func post(_ c: Canvas, _ base: CGPoint, height: CGFloat, width: CGFloat, pal: Pal, tilt: CGFloat = 0, cap: RGBA? = nil) {
        let top = base + P(sin(tilt) * height, cos(tilt) * height)
        let path = Shape.limb(base, top, width, width * 0.92)
        c.shade(path, pal, highlight: 0.35, shadow: 0.35, lightDir: P(1, 0.25))
        if let cap {
            c.fill(Shape.ellipse(top + P(0, 0.05), width * 0.48, width * 0.24), cap)
        }
    }

    static func wood(_ c: Canvas, _ r: Run, _ damaged: Bool, _ fl: CGFloat) {
        var pal = Pal(0x94735A, 0x6B4E37, 0x5A412D).lighter(0.1 + max(fl, 0))
        if fl < 0 { pal = pal.darker(-fl) }
        if damaged { pal = pal.weathered(0.55) }
        let railPal = Pal(pal.light.lighter(0.25), pal.light, pal.mid)
        let h: CGFloat = 12
        func rail(_ t0: CGFloat, _ t1: CGFloat, _ y0a: CGFloat, _ y0b: CGFloat, thick: CGFloat = 2.0) {
            let a = r.at(t0, y0a), b = r.at(t1, y0b)
            let path = Shape.poly([a, b, b + P(0, thick), a + P(0, thick)])
            c.shade(path, railPal, highlight: 0.3, shadow: 0.3, lightDir: P(0.2, 1))
            c.stroke(Shape.curve([a + P(0, thick - 0.25), b + P(0, thick - 0.25)]), railPal.light.lighter(0.4).alpha(0.7), 0.4)
            // wood grain
            c.stroke(Shape.curve([a.lerp(b, 0.15) + P(0, thick * 0.45), a.lerp(b, 0.6) + P(0, thick * 0.5)]), pal.dark.alpha(0.35), 0.25)
        }
        let order = r.ts
        // Rails sit between posts; posts drawn in painter's order.
        func posts(_ which: [CGFloat]) {
            for t in which {
                let tilt: CGFloat = damaged && t == 0.5 ? -0.22 : 0
                post(c, r.base(t), height: h + (t == 0.5 ? -0.5 : 0), width: 2.5, pal: pal, tilt: tilt, cap: pal.light.lighter(0.3))
            }
        }
        posts([order[0]])
        if damaged {
            rail(0, 1, 3.5, 3.5)
            // top rail snapped: one half sagging, the other missing
            rail(0, 0.42, 8.5, 4.5, thick: 1.8)
            c.blurFill(Shape.ellipse(r.at(0.75, 9), 1, 0.5), pal.dark.alpha(0.35), blur: 0.5)
        } else {
            rail(0, 1, 3.5, 3.5)
            rail(0, 1, 8.5, 8.5)
        }
        posts([order[1], order[2]])
    }

    static func chainLink(_ c: Canvas, _ r: Run, _ damaged: Bool, _ fl: CGFloat) {
        var metal = Pal(0xD9DEE2, 0x9AA3AA, 0x68727A).lighter(max(fl, 0))
        if damaged { metal = metal.weathered(0.6).darker(0.08) }
        let h: CGFloat = 13
        let mesh = c.ctx
        // Mesh panel: translucent tint plus diagonal wires.
        let panel = r.band(0, 1, 0.6, h - 1)
        var hole: CGPath?
        if damaged {
            hole = Shape.ellipse(r.at(0.68, 4.5), 3.2, 3.6, rotation: 0.3)
        }
        c.group {
            mesh.addPath(panel)
            if let hole { mesh.addPath(hole); mesh.clip(using: .evenOdd) } else { mesh.clip() }
            c.fill(panel, metal.mid.alpha(0.16))
            let len = hypot(r.b.x - r.a.x, r.b.y - r.a.y)
            let n = Int(len / 1.7)
            for i in -8...n + 8 {
                let t = CGFloat(i) / CGFloat(n)
                let p0 = r.at(t, 0), p1 = r.at(t + 0.3, h), p2 = r.at(t - 0.3, h)
                c.stroke(Shape.curve([p0, p1]), metal.light.alpha(0.75), 0.32)
                c.stroke(Shape.curve([p0, p2]), metal.dark.alpha(0.55), 0.3)
            }
        }
        if let hole {
            // curled wire ends around the hole
            c.stroke(hole, metal.dark.alpha(0.5), 0.3)
        }
        // Rails
        let topSag: CGFloat = damaged ? 1.6 : 0
        let top = Shape.curve([r.at(0, h - 0.4), r.at(0.5, h - 0.4 - topSag), r.at(1, h - 0.4)])
        c.stroke(top, metal.dark, 1.2)
        c.stroke(top, metal.light, 0.5)
        c.stroke(Shape.curve([r.at(0, 0.7), r.at(1, 0.7)]), metal.dark.alpha(0.8), 0.6)
        for t in r.ts {
            post(c, r.base(t), height: h + 0.6, width: 1.7, pal: metal, tilt: damaged && t == 0.5 ? 0.12 : 0,
                 cap: metal.light)
        }
    }

    static func stone(_ c: Canvas, _ r: Run, _ damaged: Bool, _ fl: CGFloat, _ side: EdgeSide) {
        var pal = Pal(0xD6CFC3, 0xACA497, 0x7E776C)
        if damaged { pal = pal.weathered(0.4).darker(0.05) }
        let h: CGFloat = 9
        let th: CGFloat = 3.4
        let d0 = -th / 2, d1 = th / 2
        // Top surface heights; damaged = a bite out of the wall.
        func topH(_ t: CGFloat) -> CGFloat {
            if damaged && t > 0.48 && t < 0.86 {
                let k = sin((t - 0.48) / 0.38 * .pi)
                return h - 4.6 * k
            }
            return h
        }
        let steps = 16
        var front: [CGPoint] = [r.at(0, 0) + r.toward * d1, r.at(1, 0) + r.toward * d1]
        var topBack: [CGPoint] = [], topFront: [CGPoint] = []
        for i in stride(from: steps, through: 0, by: -1) {
            let t = CGFloat(i) / CGFloat(steps)
            front.append(r.at(t, topH(t)) + r.toward * d1)
        }
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            topBack.append(r.at(t, topH(t)) + r.toward * d0)
            topFront.append(r.at(t, topH(t)) + r.toward * d1)
        }
        let frontPath = Shape.poly(front)
        let topPath = Shape.poly(topBack + topFront.reversed())
        // visible end cap (the near end)
        let tn: CGFloat = r.farToNear ? 1 : 0
        let cap = Shape.poly([r.at(tn, 0) + r.toward * d0, r.at(tn, 0) + r.toward * d1,
                              r.at(tn, topH(tn)) + r.toward * d1, r.at(tn, topH(tn)) + r.toward * d0])
        let facePal = fl > 0 ? pal : pal.darker(0.1)
        c.shade(cap, pal.lighter(0.05), highlight: 0.3, shadow: 0.2)
        c.shade(frontPath, facePal, highlight: 0.3, shadow: 0.35, lightDir: P(0.4, 1))
        // Stones: soft rounded blocks in courses
        var rng = RNG("stone-\(side.rawValue)-\(damaged)")
        c.clipped(frontPath) {
            for row in 0..<3 {
                let y0 = CGFloat(row) * 3.0 + 0.2
                var t: CGFloat = row % 2 == 0 ? -0.06 : 0.02
                while t < 1.05 {
                    let w = rng.range(0.13, 0.2)
                    let p0 = r.at(t + 0.01, y0) + r.toward * d1
                    let p1 = r.at(t + w - 0.01, y0) + r.toward * d1
                    let stoneP = Shape.blob([p0 + P(0, 0.35), p1 + P(0, 0.35), p1 + P(0, 2.55), p0 + P(0, 2.55)], tension: 0.55)
                    let tone = rng.range(-0.08, 0.1)
                    let sp = tone > 0 ? facePal.lighter(tone) : facePal.darker(-tone)
                    c.shade(stoneP, Pal(sp.light, sp.mid.mix(sp.light, 0.3), sp.mid), highlight: 0.4, shadow: 0.35)
                    t += w
                }
            }
        }
        c.shade(topPath, Pal(pal.light.lighter(0.2), pal.light, pal.mid), highlight: 0.4, shadow: 0.15)
        if damaged {
            for _ in 0..<4 {
                let p = r.at(rng.range(0.5, 0.95), 0) + r.toward * (d1 + rng.range(1, 3))
                c.shade(Shape.ellipse(p, rng.range(0.8, 1.3), rng.range(0.5, 0.8)), pal, highlight: 0.4, shadow: 0.3)
            }
        }
    }

    static func glass(_ c: Canvas, _ r: Run, _ damaged: Bool, _ fl: CGFloat) {
        var frame = Pal(0x9FB4BC, 0x5E7680, 0x3C4F58)
        if damaged { frame = frame.weathered(0.5) }
        let h: CGFloat = 12
        let panel = r.band(0, 1, 0.8, h - 0.6)
        var shard: CGPath?
        if damaged {
            shard = Shape.poly([r.at(0.55, h - 0.6), r.at(0.92, h - 0.6), r.at(0.8, 5.2), r.at(0.7, 7.4), r.at(0.62, 4.8)])
        }
        c.group {
            c.ctx.addPath(panel)
            if let shard { c.ctx.addPath(shard); c.ctx.clip(using: .evenOdd) } else { c.ctx.clip() }
            let tint = damaged ? hex(0xC9D6D4, 0.42) : hex(0xBFE6EE, 0.38)
            c.linear([tint.mix(hex(0x7FB4C4), 0.3), tint, hex(0xE8F7FA, 0.5)], from: r.at(0, 0), to: r.at(1, h))
            // diagonal reflections
            for (t, w) in [(0.18, 1.6), (0.3, 0.7), (0.66, 1.2)] as [(CGFloat, CGFloat)] {
                c.blurStroke(Shape.curve([r.at(t, 1.2), r.at(t + 0.16, h - 1.2)]), hex(0xFFFFFF, 0.65), width: w, blur: 0.35)
            }
        }
        if let shard {
            c.stroke(shard, hex(0xFFFFFF, 0.6), 0.35)
            c.stroke(Shape.curve([r.at(0.62, 4.8), r.at(0.5, 3.0), r.at(0.42, 1.2)]), hex(0xFFFFFF, 0.6), 0.3)
            c.stroke(Shape.curve([r.at(0.7, 7.4), r.at(0.45, 8.5), r.at(0.3, 9.6)]), hex(0x3C4F58, 0.45), 0.3)
            c.blurFill(Shape.ellipse(r.at(0.75, 0) + r.toward * 2.2, 2.2, 0.8), hex(0xDDF2F6, 0.8), blur: 0.4)
        }
        // frame: base channel + top rail
        c.stroke(Shape.curve([r.at(0, 0.6), r.at(1, 0.6)]), frame.dark, 1.3)
        c.stroke(Shape.curve([r.at(0, 0.9), r.at(1, 0.9)]), frame.light.alpha(0.6), 0.4)
        if !damaged {
            c.stroke(Shape.curve([r.at(0, h - 0.4), r.at(1, h - 0.4)]), frame.mid, 0.9)
            c.stroke(Shape.curve([r.at(0, h - 0.2), r.at(1, h - 0.2)]), frame.light, 0.35)
        } else {
            c.stroke(Shape.curve([r.at(0, h - 0.4), r.at(0.55, h - 0.4)]), frame.mid, 0.9)
            c.stroke(Shape.curve([r.at(0.92, h - 0.4), r.at(1, h - 0.4)]), frame.mid, 0.9)
        }
        for t in r.ts {
            post(c, r.base(t), height: h + 0.4, width: 1.4, pal: frame, cap: frame.light)
        }
    }
}
