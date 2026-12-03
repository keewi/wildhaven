import CoreGraphics
import Foundation
import WildCore

/// HUD icons (24pt, painted, with the thin character outline) and litter.
enum IconArt {
    static let size = CGSize(width: 24, height: 24)

    static func make(_ icon: UIIcon) -> SpriteImage {
        Bake.character(size: size, origin: P(12, 12), grain: 0.06, rim: 0.4, shadowScale: 0.38, shadowOpacity: 0.3) { c in
            draw(icon, c)
        }
    }

    static func tri(_ c: Canvas, _ x: CGFloat, _ w: CGFloat, _ h: CGFloat, _ pal: Pal) {
        let p = Shape.blob([P(x, h / 2), P(x + w, 0.15), P(x + w, -0.15), P(x, -h / 2)], tension: 0.25)
        c.shade(p, pal, highlight: 0.5, shadow: 0.35)
    }

    static func draw(_ icon: UIIcon, _ c: Canvas) {
        let green = Pal(0xA8DC8E, 0x5FAE5A, 0x2F7038)
        let gold = Pal(0xFFE79A, 0xF2BF3E, 0xB5821C)
        let blue = Pal(0x9CCBF0, 0x4F95D1, 0x2A5E92)
        let red = Pal(0xF6A096, 0xE0584E, 0xA83230)
        let wood = Pal(0xD8AE80, 0xA8784E, 0x6E4A2E)
        let cream = Pal(0xFFFDF6, 0xF4EBDD, 0xC9B99C)
        switch icon {
        case .cash:
            for (i, o) in [P(-2, -3), P(-1, -1)].enumerated() {
                let note = Shape.roundRect(CGRect(x: -8 + o.x, y: -4 + o.y, width: 14, height: 8), 1.4)
                c.shade(note, i == 0 ? green.darker(0.15) : green, highlight: 0.5, shadow: 0.3)
                c.stroke(Shape.roundRect(CGRect(x: -6.6 + o.x, y: -2.6 + o.y, width: 11.2, height: 5.2), 1), green.light.alpha(0.7), 0.4)
                c.fill(Shape.ellipse(P(-1 + o.x, o.y), 1.8, 1.8), green.dark.alpha(0.5))
            }
            let coin = Shape.circle(P(5, 4), 4.6)
            c.shade(coin, gold, highlight: 0.6, shadow: 0.4)
            c.stroke(Shape.circle(P(5, 4), 3.2), gold.dark.alpha(0.5), 0.45)
        case .rating:
            var pts: [CGPoint] = []
            for i in 0..<10 {
                let a = CGFloat.pi / 2 + CGFloat(i) * .pi / 5
                let r: CGFloat = i % 2 == 0 ? 9.2 : 4.2
                pts.append(P(cos(a) * r, sin(a) * r - 0.6))
            }
            c.shade(Shape.blob(pts, tension: 0.25), gold, highlight: 0.6, shadow: 0.4)
        case .guests:
            for (x, pal, s) in [(-3.2, blue, CGFloat(0.9)), (3.0, red, CGFloat(1))] as [(CGFloat, Pal, CGFloat)] {
                let body = Shape.blob([P(x - 4.6 * s, -8), P(x - 3.8 * s, -2), P(x, 0), P(x + 3.8 * s, -2), P(x + 4.6 * s, -8)], tension: 0.8)
                c.shade(body, pal, highlight: 0.5, shadow: 0.35)
                c.shade(Shape.circle(P(x, 3.6 * s), 3.4 * s), Pal(0xFBE2C8, 0xF0C8A4, 0xC4926C), highlight: 0.5, shadow: 0.3)
            }
        case .calendar:
            let page = Shape.roundRect(CGRect(x: -8, y: -8, width: 16, height: 15), 2)
            c.shade(page, cream, highlight: 0.4, shadow: 0.3)
            c.clipped(page) { c.shade(Shape.poly([P(-9, 3), P(9, 3), P(9, 9), P(-9, 9)]), red, highlight: 0.4, shadow: 0.2) }
            for r in 0..<3 { for col in 0..<4 {
                c.fill(Shape.roundRect(CGRect(x: -6 + CGFloat(col) * 3.2, y: -6 + CGFloat(r) * 2.9, width: 2, height: 1.8), 0.4),
                       (r == 1 && col == 2) ? red.mid : cream.dark.alpha(0.8))
            } }
            for x: CGFloat in [-4, 4] { c.shade(Shape.roundRect(CGRect(x: x - 0.8, y: 5, width: 1.6, height: 4), 0.8), Pal(0x8A8F96, 0x5E646C, 0x3A3F45)) }
        case .animalHappiness:
            let heart = CGMutablePath()
            heart.move(to: P(0, -8.5))
            heart.addCurve(to: P(-9, 2), control1: P(-4, -4.5), control2: P(-9, -2.5))
            heart.addCurve(to: P(0, 4.6), control1: P(-9, 8), control2: P(-2, 8.5))
            heart.addCurve(to: P(9, 2), control1: P(2, 8.5), control2: P(9, 8))
            heart.addCurve(to: P(0, -8.5), control1: P(9, -2.5), control2: P(4, -4.5))
            c.shade(heart, Pal(0xFFB3C1, 0xEE6A86, 0xB23A58), highlight: 0.6, shadow: 0.4)
            paw(c, at: P(0, -0.8), s: 0.55, col: hex(0xFFF4F4, 0.95))
        case .terrain:
            block(c, top: green, side: Pal(0xC9A27A, 0xA9825C, 0x7E6044))
            for p in [P(-2, 3.4), P(2.4, 2.2), P(0, 5)] {
                c.stroke(Shape.curve([p, p + P(0.3, 1.6)]), green.dark, 0.6)
                c.stroke(Shape.curve([p + P(0.7, 0), p + P(1.4, 1.3)]), green.dark, 0.6)
            }
        case .path:
            block(c, top: Pal(0xFAF0D8, 0xF0E0BE, 0xDCC49A), side: Pal(0xC9A27A, 0xA9825C, 0x7E6044))
            for p in [P(-3, 2.6), P(1.5, 4.2), P(3.6, 1.8), P(-0.6, 0.8)] {
                c.shade(Shape.ellipse(p, 1.0, 0.6), Pal(0xE0CFA8, 0xC8B288, 0x9E8A64), highlight: 0.4, shadow: 0.2)
            }
        case .fence:
            for y: CGFloat in [-3, 2] {
                c.shade(Shape.roundRect(CGRect(x: -9, y: y, width: 18, height: 2.2), 0.6), wood.lighter(0.1), highlight: 0.4, shadow: 0.3)
            }
            for x: CGFloat in [-6.5, 0, 6.5] {
                let post = Shape.blob([P(x - 1.6, -8.5), P(x - 1.6, 6), P(x, 8.6), P(x + 1.6, 6), P(x + 1.6, -8.5)], tension: 0.4)
                c.shade(post, wood, highlight: 0.5, shadow: 0.35, lightDir: P(1, 0.3))
            }
        case .scenery:
            c.shade(Shape.tube([P(0, -9), P(0, -2)], 3, 2.4), wood, highlight: 0.4, shadow: 0.3)
            let puffs = [P(-3.6, 0.5), P(3.6, 0.5), P(0, 1), P(-2, 5), P(2.2, 5), P(0, 7)]
            let pal = Pal(0xC3DDA2, 0x82A96C, 0x466F3C)
            let all = Shape.union(puffs.map { Shape.circle($0, 3.8) })
            c.shade(all, pal, highlight: 0.6, shadow: 0.45)
            c.clipped(all) { for p in puffs { c.blob(p + P(1, 1.2), 1.8, 1.4, pal.light.lighter(0.3).alpha(0.5)) } }
        case .buildings:
            let wall = Shape.roundRect(CGRect(x: -7.5, y: -8.5, width: 15, height: 10), 1)
            c.shade(wall, cream, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.roundRect(CGRect(x: -4.5, y: -4.5, width: 9, height: 4.4), 0.6), Pal(0x6A4A38, 0x4A3328, 0x2C1E17), highlight: 0, shadow: 0.3)
            for i in 0..<5 {
                let x0 = -9.5 + CGFloat(i) * 3.8
                let s = Shape.blob([P(x0, 1.5), P(x0 + 3.8, 1.5), P(x0 + 3.6, 7.5), P(x0 + 0.2, 7.5)], tension: 0.2)
                c.shade(s, i % 2 == 0 ? red : cream, highlight: 0.4, shadow: 0.2)
            }
        case .animals:
            paw(c, at: P(0, -1), s: 1, col: nil)
        case .staff:
            let brim = Shape.ellipse(P(0, -2.5), 10, 3.2)
            let hp = Pal(0xE6CB96, 0xC9A66B, 0x8E6E3E)
            c.shade(brim, hp, highlight: 0.4, shadow: 0.35)
            let crown = Shape.blob([P(-5.5, -2), P(-4.6, 5.2), P(0, 6.6), P(4.6, 5.2), P(5.5, -2)], tension: 0.8)
            c.shade(crown, hp, highlight: 0.6, shadow: 0.35)
            c.clipped(crown) { c.fill(Shape.poly([P(-7, -1.2), P(7, -1.2), P(7, 1.0), P(-7, 1.0)]), hex(0x5A6B3A)) }
        case .bulldoze:
            c.shade(Shape.tube([P(-7, 7.5), P(1, -1)], 2.2, 2.0), wood, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.roundRect(CGRect(x: -9.5, y: 6.5, width: 4.6, height: 2.4), 1.1), wood.darker(0.15), highlight: 0.4, shadow: 0.3)
            let blade = Shape.blob([P(-0.6, 1.2), P(3.8, 2.6), P(8.6, -3.2), P(8.2, -8.6), P(2.4, -7.6), P(-1.6, -2.6)], tension: 0.6)
            c.shade(blade, Pal(0xE2E6EA, 0xA8B0B8, 0x68727C), highlight: 0.6, shadow: 0.4)
        case .select:
            let arrow = Shape.poly([P(-5, 9), P(-5, -6), P(-1.4, -2.6), P(1.4, -8.6), P(4.2, -7.3), P(1.4, -1.4), P(6.2, -1.4)])
            c.shade(arrow, Pal(0xFFFFFF, 0xF1F1F4, 0xB8BCC6), highlight: 0.4, shadow: 0.35)
        case .finances:
            c.shade(Shape.roundRect(CGRect(x: -9, y: -9, width: 18, height: 1.6), 0.6), Pal(0x9A9FA6, 0x6D737A, 0x474D52))
            for (i, (h, pal)) in [(6.0, red), (10.5, gold), (15.0, green)].enumerated() {
                let x = -7.5 + CGFloat(i) * 5.4
                c.shade(Shape.roundRect(CGRect(x: x, y: -7.6, width: 4.2, height: CGFloat(h)), 0.9), pal, highlight: 0.5, shadow: 0.3, lightDir: P(1, 0.3))
            }
        case .goals:
            c.shade(Shape.limb(P(-5.5, -9.5), P(-5.5, 9), 1.6, 1.4), Pal(0xC8CDD2, 0x8A9096, 0x5A6066), highlight: 0.4, shadow: 0.3)
            let flag = Shape.blob([P(-4.8, 8.6), P(1, 9.6), P(8.6, 6.8), P(2, 4.2), P(8, 1.2), P(1, 1.6), P(-4.8, 0.8)], tension: 0.35)
            c.shade(flag, red, highlight: 0.5, shadow: 0.3)
            c.fill(Shape.circle(P(-5.5, 9.3), 1.3), gold.mid)
        case .save:
            let disk = Shape.roundRect(CGRect(x: -8.5, y: -8.5, width: 17, height: 17), 2)
            c.shade(disk, blue, highlight: 0.5, shadow: 0.35)
            c.shade(Shape.roundRect(CGRect(x: -5, y: 2.5, width: 10, height: 6), 0.8), Pal(0xE6ECF2, 0xC9D2DC, 0x96A2AE), highlight: 0.4, shadow: 0.2)
            c.fill(Shape.roundRect(CGRect(x: 1.5, y: 3.6, width: 2.2, height: 3.8), 0.4), blue.dark)
            c.shade(Shape.roundRect(CGRect(x: -6, y: -7, width: 12, height: 6.5), 0.8), cream, highlight: 0.4, shadow: 0.2)
        case .pause:
            for x: CGFloat in [-5.2, 1.6] {
                c.shade(Shape.roundRect(CGRect(x: x, y: -8, width: 3.6, height: 16), 1.4), cream, highlight: 0.5, shadow: 0.35)
            }
        case .play:
            tri(c, -5.5, 13, 16, green)
        case .fast:
            tri(c, -9, 9, 13, blue)
            tri(c, 0, 9, 13, blue)
        case .fastest:
            tri(c, -10.5, 7, 11, red)
            tri(c, -3.5, 7, 11, red)
            tri(c, 3.5, 7, 11, red)
        case .food:
            let apple = Shape.blob([P(0, 5.5), P(-5.5, 6.8), P(-8.4, 1), P(-6.6, -6.5), P(-2.5, -8.4), P(0, -7.4), P(2.5, -8.4),
                                    P(6.6, -6.5), P(8.4, 1), P(5.5, 6.8)], tension: 1)
            c.shade(apple, red, highlight: 0.6, shadow: 0.4)
            c.stroke(Shape.curve([P(0, 5.2), P(0.4, 7.6), P(1.4, 9)]), wood.dark, 0.9)
            c.shade(Shape.blob([P(1.2, 7.4), P(4.2, 9.4), P(7.2, 8.4), P(4.4, 6.6)], tension: 0.8), green, highlight: 0.4, shadow: 0.2)
        case .warning:
            let t = Shape.blob([P(0, 9.4), P(9.6, -7.2), P(-9.6, -7.2)], tension: 0.12)
            c.shade(t, gold, highlight: 0.5, shadow: 0.35)
            c.fill(Shape.limb(P(0, 3.8), P(0, -1.8), 2.2, 1.6), hex(0x2A2016))
            c.fill(Shape.circle(P(0, -4.6), 1.2), hex(0x2A2016))
        }
    }

    static func block(_ c: Canvas, top: Pal, side: Pal) {
        let box = IsoBox(c: P(0, -6), a: 9.5, b: 4.75, h: 5.5)
        c.shade(box.leftFace, side.darker(0.15), highlight: 0.2, shadow: 0.3)
        c.shade(box.rightFace, side, highlight: 0.4, shadow: 0.3)
        c.shade(box.topFace, top, highlight: 0.6, shadow: 0.3)
    }

    static func paw(_ c: Canvas, at p: CGPoint, s: CGFloat, col: RGBA?) {
        let pal = Pal(0xE0A46A, 0xB8783E, 0x7A4A22)
        let pad = Shape.blob([p + P(-4.6, -2) * s, p + P(-3, 2.2) * s, p + P(0, 3) * s, p + P(3, 2.2) * s, p + P(4.6, -2) * s, p + P(0, -4.6) * s], tension: 1)
        let toes = [P(-5.6, 4.2), P(-2.2, 7.4), P(2.2, 7.4), P(5.6, 4.2)]
        if let col {
            c.fill(pad, col)
            for t in toes { c.fill(Shape.ellipse(p + t * s, 1.7 * s, 2.1 * s), col) }
        } else {
            c.shade(pad, pal, highlight: 0.55, shadow: 0.35)
            for t in toes { c.shade(Shape.ellipse(p + t * s, 1.9 * s, 2.3 * s), pal, highlight: 0.55, shadow: 0.3) }
        }
    }

    // MARK: - Litter

    static func litter(_ kind: LitterKind) -> SpriteImage {
        switch kind {
        case .trash:
            return Bake.scenery(size: CGSize(width: 12, height: 9), origin: P(6, 3.5), soften: 0.15, shadow: { c in
                Bake.castShadow(c, Shape.ellipse(P(-1, -0.6), 3.6, 1.2), opacity: 0.35, blur: 0.6)
            }) { c in
                // crumpled wrapper + a paper cup on its side
                let wrap = Shape.blob([P(-3.4, 0), P(-2.6, 2.6), P(-0.4, 3.4), P(1.2, 2.2), P(0.8, -0.2), P(-1.6, -0.8)], tension: 0.7)
                c.shade(wrap, Pal(0xFFFFFF, 0xF0E6D8, 0xB8AA96), highlight: 0.5, shadow: 0.35)
                c.clipped(wrap) {
                    c.fill(Shape.poly([P(-3, 0.6), P(1, 2.4), P(1, 3.4), P(-3, 1.6)]), hex(0xE0584E))
                    c.stroke(Shape.curve([P(-2.2, 2.8), P(-1.4, 1), P(-0.2, 1.8)]), hex(0x8A7A66, 0.6), 0.25)
                }
                let cup = Shape.poly([P(0.8, 0.2), P(4.6, -0.4), P(4.4, 2.4), P(1.0, 1.8)])
                c.shade(cup, Pal(0xA8D4EE, 0x5BA8D6, 0x2F6E98), highlight: 0.5, shadow: 0.3)
                c.shade(Shape.ellipse(P(4.5, 1.0), 0.6, 1.4), Pal(0xF4F4F4, 0xDADADA, 0xA8A8A8))
                c.hairline(Shape.union([wrap, cup]), alpha: 0.35, width: 0.25)
            }
        case .dung:
            return Bake.scenery(size: CGSize(width: 12, height: 9), origin: P(6, 3.5), soften: 0.2, shadow: { c in
                Bake.castShadow(c, Shape.ellipse(P(-1, -0.6), 4, 1.3), opacity: 0.38, blur: 0.6)
            }) { c in
                let pal = Pal(0x9A7650, 0x6E5034, 0x42301E)
                for (p, r) in [(P(-2, 0.6), CGFloat(1.7)), (P(1.6, 0.4), 1.5), (P(-0.2, 2.2), 1.6), (P(0.6, 3.8), 1.0)] {
                    c.shade(Shape.ellipse(p, r * 1.15, r * 0.85), pal, highlight: 0.5, shadow: 0.4)
                }
                c.stroke(Shape.curve([P(-1.8, 1.4), P(-0.6, 1.6)]), pal.dark.alpha(0.5), 0.25)
            }
        }
    }
}
