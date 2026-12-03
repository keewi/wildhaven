import CoreGraphics
import Foundation
import WildCore

// Original species designs. Each draws an adult-sized animal facing right with the ground at y = 0;
// AnimalArt scales babies down and enlarges their heads.

// MARK: - Elephant

enum Elephant {
    static let skin = Pal(0xE6E3E1, 0xA8A3A4, 0x666167)
    static let earInner = hex(0xCDA9AE)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep
        let swim = g.pose == .swim
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        let bodyY: CGFloat = lying ? 10.5 : (swim ? 13 + g.bob : 18 + g.bob)
        let body = Shape.blob([
            P(-17, bodyY - 1), P(-14, bodyY + 8), P(-4, bodyY + 11.5), P(8, bodyY + 10), P(14, bodyY + 4),
            P(13, bodyY - 6), P(4, bodyY - 9.5), P(-9, bodyY - 9), P(-15.5, bodyY - 6),
        ], tension: 1)
        let farPal = skin.darker(0.22)
        let hipY = bodyY - 4
        // tail
        let tailBase = P(-16, bodyY + 2)
        let tailSwing = g.pose == .walk ? 0.8 * sin(g.phase) : 0
        c.shade(Shape.tube([tailBase, tailBase + P(-2.4, -3.5), tailBase + P(-2.2 + tailSwing, -8)], 1.1, 0.7), skin.darker(0.1), highlight: 0.2, shadow: 0.2)
        c.blurFill(Shape.ellipse(tailBase + P(-2.2 + tailSwing, -8.6), 0.9, 1.4), hex(0x3E383E), blur: 0.15)

        if !lying && !swim {
            // far legs
            _ = AnimalArt.leg(c, hip: P(-8, hipY), length: hipY, angle: g.swing[0], lift: g.lift[0], w0: 7, w1: 5.8, pal: farPal, hoof: hex(0xD9D2C6, 0.9), hairline: false)
            _ = AnimalArt.leg(c, hip: P(9, hipY), length: hipY, angle: g.swing[2], lift: g.lift[2], w0: 7, w1: 5.8, pal: farPal, hoof: hex(0xD9D2C6, 0.9), hairline: false)
            // near legs
            _ = AnimalArt.leg(c, hip: P(-11, hipY), length: hipY, angle: g.swing[1], lift: g.lift[1], w0: 7.6, w1: 6.4, pal: skin, hoof: hex(0xEDE6DA))
            _ = AnimalArt.leg(c, hip: P(6, hipY), length: hipY, angle: g.swing[3], lift: g.lift[3], w0: 7.6, w1: 6.4, pal: skin, hoof: hex(0xEDE6DA))
        }
        if lying {
            // folded legs peeking out in front of the body
            c.shade(Shape.ellipse(P(10, 2.4), 6.5, 2.6), skin, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.ellipse(P(-10, 2.4), 6, 2.6), skin.darker(0.05), highlight: 0.4, shadow: 0.3)
        }
        c.shade(body, skin, highlight: 0.5, shadow: 0.5)
        // skin wrinkles
        c.clipped(body) {
            for i in 0..<3 {
                let x = -9 + CGFloat(i) * 2.2
                c.stroke(Shape.curve([P(x, bodyY - 8), P(x + 0.6, bodyY - 4), P(x + 0.3, bodyY)]), skin.dark.alpha(0.25), 0.3)
            }
            c.blob(P(-2, bodyY - 7), 11, 3, skin.dark.alpha(0.25))
        }
        c.hairline(Shape.curve([P(-14, bodyY - 6.5), P(-6, bodyY - 9.6), P(4, bodyY - 9.6), P(11, bodyY - 7)]), alpha: 0.35)

        // head group
        let neck = P(11, bodyY + 3)
        let headRot: CGFloat = g.pose == .eat ? -0.42 : (lying ? -0.2 : (swim ? 0.12 : g.nod))
        AnimalArt.pivot(c, neck, rotate: headRot, scale: headK) {
            let hc = P(16, bodyY + 4)
            // trunk
            let trunkPts: [CGPoint]
            if swim {
                trunkPts = [hc + P(5, -1), hc + P(8.5, 1), hc + P(10, 6), hc + P(11.5, 9)]   // snorkel up
            } else if lying {
                trunkPts = [hc + P(5, -2), hc + P(7, -6), hc + P(8, -10), hc + P(11, -10.5), hc + P(12, -9)]
            } else if g.pose == .eat {
                trunkPts = [hc + P(5, -2), hc + P(7, -8), hc + P(8, -14), hc + P(10.5, -16), hc + P(12, -15)]
            } else {
                let sway: CGFloat = g.pose == .walk ? 0.8 * sin(g.phase + 1) : 0
                trunkPts = [hc + P(5, -2), hc + P(7, -7), hc + P(7.5 + sway, -12), hc + P(9.5 + sway, -14.5), hc + P(11 + sway, -13)]
            }
            let trunk = Shape.tube(trunkPts, 5.2, 2.2)
            c.shade(trunk, skin, highlight: 0.4, shadow: 0.4, lightDir: P(1, 0.4))
            c.clipped(trunk) {
                let s = Shape.sampleCurve(trunkPts, 14)
                for i in stride(from: 3, to: s.count - 1, by: 2) {
                    let a = s[i], b = s[i + 1]
                    let d = b - a, l = max(hypot(d.x, d.y), 0.01)
                    let n = P(-d.y / l, d.x / l)
                    c.stroke(Shape.curve([a + n * 2.6, a - n * 2.6]), skin.dark.alpha(0.3), 0.25)
                }
            }
            c.hairline(trunk, alpha: 0.4)
            let head = Shape.blob([hc + P(-6, -2), hc + P(-4.5, 6.5), hc + P(2.5, 8), hc + P(7, 3), hc + P(6, -3.5), hc + P(0, -6)], tension: 1)
            c.shade(head, skin, highlight: 0.6, shadow: 0.45)
            // forehead bump highlight
            c.clipped(head) { c.blob(hc + P(2, 5), 4, 2.5, skin.light.alpha(0.5)) }
            // tusk
            if !baby {
                let tusk = Shape.tube([hc + P(4.5, -3.5), hc + P(6.5, -5.5), hc + P(9, -5.6)], 1.7, 0.6)
                c.shade(tusk, Pal(0xFFFDF4, 0xF2EAD6, 0xC9BC9E), highlight: 0.5, shadow: 0.3)
                c.hairline(tusk, alpha: 0.6)
            }
            AnimalArt.eye(c, hc + P(2.8, 1.8), baby ? 1.05 : 0.9, closed: lying)
            AnimalArt.blush(c, hc + P(3.4, -1.0), 1.6)
            // big ear (over the back of the head)
            let earC = hc + P(-5, 1)
            let earFlap: CGFloat = g.pose == .walk ? 0.6 * sin(g.phase) : 0
            let ear = Shape.blob([earC + P(1.5, 7.5), earC + P(-4.5, 6.5 + earFlap), earC + P(-7.5, 0), earC + P(-5.5, -7),
                                  earC + P(-1, -8.5), earC + P(2.5, -4)], tension: 1)
            c.shade(ear, skin.lighter(0.04), highlight: 0.45, shadow: 0.5, lightDir: P(0.8, 0.6))
            c.clipped(ear) {
                c.blob(earC + P(-3, -1), 4.5, 5.5, earInner.alpha(0.35))
            }
            c.hairline(ear, alpha: 0.75)
        }
    }
}

// MARK: - Lion

enum Lion {
    static let fur = Pal(0xF8D592, 0xE2A85A, 0xA9692F)
    static let mane = Pal(0xC07A3A, 0x96552A, 0x5E3418)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep
        let swim = g.pose == .swim
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        let bodyY: CGFloat = lying ? 4.6 : (swim ? 6.5 + g.bob : 11 + g.bob)
        let body = Shape.blob([
            P(-12, bodyY + 0.5), P(-9.5, bodyY + 4.5), P(0, bodyY + 5.2), P(8, bodyY + 5), P(11, bodyY + 1.5),
            P(9, bodyY - 4), P(0, bodyY - 4.6), P(-8, bodyY - 4.6), P(-11.5, bodyY - 3),
        ], tension: 1)
        let hipY = bodyY - 1.5
        let far = fur.darker(0.2)
        // tail with tuft
        let tb = P(-11.5, bodyY + 1.5)
        let tw: CGFloat = g.pose == .walk ? 1.2 * sin(g.phase) : 0
        let tailPts = lying ? [tb, tb + P(-3, -3), tb + P(-1, -4.6), tb + P(4, -4.8)]
                            : [tb, tb + P(-3.5, -1.5), tb + P(-5.5, -5 + tw), tb + P(-7.5, -3.5 + tw)]
        c.shade(Shape.tube(tailPts, 1.4, 0.9), fur.darker(0.05), highlight: 0.3, shadow: 0.2)
        c.shade(Shape.ellipse(tailPts.last! + P(-0.3, 0.2), 1.3, 1.6, rotation: 0.4), mane, highlight: 0.3, shadow: 0.2)
        if g.standing {
            _ = AnimalArt.leg(c, hip: P(-6, hipY), length: hipY, angle: g.swing[0], lift: g.lift[0], w0: 3.6, w1: 2.4, pal: far, hoof: nil, knee: -0.8, hairline: false)
            _ = AnimalArt.leg(c, hip: P(7.5, hipY), length: hipY, angle: g.swing[2], lift: g.lift[2], w0: 3.4, w1: 2.4, pal: far, hoof: nil, knee: 0.4, hairline: false)
            let f1 = AnimalArt.leg(c, hip: P(-8, hipY), length: hipY, angle: g.swing[1], lift: g.lift[1], w0: 4.2, w1: 2.6, pal: fur, hoof: nil, knee: -0.8)
            let f2 = AnimalArt.leg(c, hip: P(5.5, hipY), length: hipY, angle: g.swing[3], lift: g.lift[3], w0: 3.8, w1: 2.6, pal: fur, hoof: nil, knee: 0.4)
            for f in [f1, f2] { c.shade(Shape.ellipse(f + P(0.6, 0.1), 1.8, 1.0), fur.lighter(0.15), highlight: 0.4, shadow: 0.3) }
        }
        if lying {
            // front paws stretched forward
            c.shade(Shape.tube([P(6, 1.6), P(11, 1.3), P(14.5, 1.3)], 2.6, 2.2), fur, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.ellipse(P(-7, 1.8), 4.4, 2.2), fur.darker(0.05), highlight: 0.4, shadow: 0.3)
        }
        c.shade(body, fur, highlight: 0.5, shadow: 0.5)
        c.clipped(body) {
            c.blob(P(0, bodyY - 4), 10, 2.4, hex(0xFCEBC8, 0.6))   // pale belly
        }
        // head group
        let neck = P(8, bodyY + 3)
        let rot: CGFloat = g.pose == .eat ? -0.6 : (lying ? -0.12 : g.nod)
        AnimalArt.pivot(c, neck, rotate: rot, scale: headK) {
            let hc = P(12, bodyY + 4.8)
            if !baby {
                // soft mane ring with tufted edge
                var pts: [CGPoint] = []
                for i in 0..<14 {
                    let a = CGFloat(i) / 14 * .pi * 2
                    let r: CGFloat = i % 2 == 0 ? 6.6 : 5.6
                    pts.append(hc + P(-1.6, -0.4) + P(cos(a) * r, sin(a) * r * 1.05))
                }
                let m = Shape.blob(pts, tension: 0.9)
                c.shade(m, mane, highlight: 0.5, shadow: 0.45)
                c.clipped(m) {
                    for i in 0..<10 {
                        let a = CGFloat(i) / 10 * .pi * 2
                        c.stroke(Shape.curve([hc + P(cos(a) * 3, sin(a) * 3), hc + P(cos(a) * 6.5, sin(a) * 6.5)]), mane.light.alpha(0.4), 0.45)
                    }
                }
            }
            // ears
            for (p, fl) in [(hc + P(-2.6, 3.6), true), (hc + P(0.8, 4.0), false)] {
                let e = Shape.ellipse(p, 1.5, 1.4)
                c.shade(e, fl ? fur.darker(0.15) : fur, highlight: 0.4, shadow: 0.4)
                c.fill(Shape.ellipse(p + P(0.15, -0.1), 0.7, 0.7), hex(0x8A5430, 0.7))
                c.hairline(e, alpha: 0.6)
            }
            let head = Shape.blob([hc + P(-3.8, 0.5), hc + P(-2.5, 3.6), hc + P(1.5, 4), hc + P(4, 1.5), hc + P(5.2, -1.2),
                                   hc + P(3.5, -3.4), hc + P(-1, -3.6), hc + P(-3.6, -2)], tension: 1)
            c.shade(head, fur, highlight: 0.6, shadow: 0.4)
            // muzzle
            c.shade(Shape.ellipse(hc + P(3, -1.6), 2.4, 1.7), Pal(0xFFF6E2, 0xF8E2BA, 0xD9B488), highlight: 0.4, shadow: 0.25)
            c.fill(Shape.blob([hc + P(4.4, -0.4), hc + P(5.6, -0.2), hc + P(5.2, -1.2)], tension: 0.8), hex(0x5A3324))
            c.stroke(Shape.curve([hc + P(5.0, -1.2), hc + P(4.8, -2.1), hc + P(4.0, -2.4)]), hex(0x5A3324, 0.7), 0.3)
            AnimalArt.eye(c, hc + P(1.6, 1.0), baby ? 0.78 : 0.68, closed: lying)
            if baby { AnimalArt.blush(c, hc + P(1.6, -1.2), 1.1) }
        }
    }
}

// MARK: - Zebra

enum Zebra {
    static let coat = Pal(0xFFFFFF, 0xEDEFF4, 0xAEB5C3)
    static let stripe = hex(0x26252D)

    static func stripes(_ c: Canvas, _ path: CGPath, _ lines: [[CGPoint]], width: CGFloat) {
        c.clipped(path) {
            for l in lines { c.blurStroke(Shape.curve(l), stripe.alpha(0.92), width: width, blur: 0.18) }
        }
    }

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep
        let swim = g.pose == .swim
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        let bodyY: CGFloat = lying ? 5.2 : (swim ? 8.5 + g.bob : 14 + g.bob)
        let body = Shape.blob([
            P(-11, bodyY + 0.5), P(-9, bodyY + 4.5), P(0, bodyY + 5), P(7, bodyY + 5.2), P(10.5, bodyY + 2),
            P(9, bodyY - 4), P(0, bodyY - 5), P(-8, bodyY - 4.8), P(-11, bodyY - 2.5),
        ], tension: 1)
        let hipY = bodyY - 2
        let far = coat.darker(0.22)
        // tail
        let tb = P(-10.8, bodyY + 2)
        let tw: CGFloat = g.pose == .walk ? 1 * sin(g.phase) : 0
        c.shade(Shape.tube([tb, tb + P(-2.2, -2.5), tb + P(-2.6 + tw, -6.5)], 1.1, 0.7), coat.darker(0.1), highlight: 0.2, shadow: 0.2)
        c.shade(Shape.ellipse(tb + P(-2.6 + tw, -7.2), 0.9, 1.6), Pal(0x4A4852, 0x2E2C34, 0x18171C), highlight: 0.3, shadow: 0.2)
        if g.standing {
            for (i, hip, near) in [(0, P(-6, hipY), false), (2, P(7, hipY), false), (1, P(-8, hipY), true), (3, P(5, hipY), true)] {
                let pal = near ? coat : far
                let w0: CGFloat = near ? 3.4 : 3.0
                let L = hipY - 0.75
                let foot = hip + P(sin(g.swing[i]) * (L - g.lift[i]), -cos(g.swing[i]) * (L - g.lift[i]))
                let kn = hip.lerp(foot, 0.5) + P(i < 2 ? -0.7 : 0.5, 0)
                let path = Shape.tube([hip, kn, foot], w0, 1.7)
                c.shade(path, pal, highlight: 0.35, shadow: 0.35, lightDir: P(1, 0.3))
                c.clipped(path) {
                    for k in 0..<4 {
                        let y = hip.y - 2.2 - CGFloat(k) * 2.1
                        let t = (hip.y - y) / max(hip.y - foot.y, 1)
                        let x = hip.x + (foot.x - hip.x) * t
                        c.blurStroke(Shape.curve([P(x - 2, y + 0.3), P(x + 2, y - 0.3)]), stripe.alpha(near ? 0.9 : 0.7), width: 0.7, blur: 0.15)
                    }
                    c.fill(Shape.circle(foot + P(0, -0.2), 1.1), hex(0x2A2830))
                }
                if near { c.hairline(path, alpha: 0.55) }
            }
        }
        if lying {
            c.shade(Shape.tube([P(5, 1.5), P(9, 1.2), P(12.5, 1.2)], 2.3, 1.8), coat, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.ellipse(P(-6, 1.8), 4.4, 2.0), coat.darker(0.05), highlight: 0.4, shadow: 0.3)
        }
        c.shade(body, coat, highlight: 0.4, shadow: 0.55)
        stripes(c, body, [
            [P(-9, bodyY + 4), P(-7.5, bodyY), P(-8.5, bodyY - 4)],
            [P(-6, bodyY + 5), P(-4.6, bodyY + 0.5), P(-5.6, bodyY - 5)],
            [P(-2.8, bodyY + 5.5), P(-1.6, bodyY), P(-2.4, bodyY - 5)],
            [P(0.4, bodyY + 5.5), P(1.2, bodyY + 0.5), P(0.6, bodyY - 4.4)],
            [P(3.4, bodyY + 5.5), P(4.2, bodyY + 1), P(3.6, bodyY - 3.4)],
            [P(6.4, bodyY + 5.5), P(7, bodyY + 1.5), P(6.8, bodyY - 2)],
            [P(-12, bodyY - 0.5), P(-8, bodyY + 1.5), P(-6, bodyY + 4.8)],
        ], width: 1.05)
        // neck + head
        let neckBase = P(7, bodyY + 2)
        let rot: CGFloat = g.pose == .eat ? -1.0 : (lying ? -0.15 : g.nod)
        AnimalArt.pivot(c, neckBase, rotate: rot, scale: headK) {
            let nTop = neckBase + P(4.5, 9)
            let neck = Shape.tube([neckBase + P(-0.5, -1), neckBase + P(2.5, 4.5), nTop], 7, 4.4)
            c.shade(neck, coat, highlight: 0.45, shadow: 0.45, lightDir: P(1, 0.4))
            stripes(c, neck, (0..<4).map { k in
                let y = CGFloat(k) * 2.4
                return [neckBase + P(-2, y + 1), neckBase + P(1.8, y + 2.2), neckBase + P(5.4, y + 1.5)]
            }, width: 0.95)
            // mane strip
            let maneP = Shape.tube([neckBase + P(-1.8, 2.6), neckBase + P(0.6, 7.5), nTop + P(-1.4, 1.8)], 1.8, 1.4)
            c.shade(maneP, Pal(0x5A5864, 0x34323C, 0x1C1B20), highlight: 0.3, shadow: 0.2)
            // head
            let muzzle = nTop + P(5.2, -4.2)
            let head = Shape.tube([nTop + P(-0.8, 0.4), nTop + P(2.4, -1.4), muzzle], 4.8, 3.4)
            c.shade(head, coat, highlight: 0.5, shadow: 0.4, lightDir: P(0.7, 1))
            stripes(c, head, [
                [nTop + P(0.4, 2.4), nTop + P(1.4, 0.4), nTop + P(0.8, -2)],
                [nTop + P(2.2, 1.6), nTop + P(2.8, -0.6), nTop + P(2.0, -3)],
            ], width: 0.7)
            c.clipped(head) {
                c.blob(muzzle, 2.4, 2.2, hex(0x3A3842))
                c.blob(muzzle, 1.6, 1.4, hex(0x26252D))
            }
            c.fill(Shape.circle(muzzle + P(0.5, 0.6), 0.35), hex(0x111111, 0.8))
            // ears
            let ear = Shape.tube([nTop + P(-0.6, 1.4), nTop + P(-1.2, 3.4), nTop + P(-1.4, 4.6)], 1.6, 0.6)
            c.shade(ear, coat, highlight: 0.4, shadow: 0.4)
            c.hairline(ear, alpha: 0.7)
            AnimalArt.eye(c, nTop + P(1.6, 0.4), baby ? 0.72 : 0.6, closed: lying)
        }
    }
}

// MARK: - Giraffe

enum Giraffe {
    static let coat = Pal(0xFFF4D8, 0xF5DBA6, 0xC9A26C)
    static let patch = Pal(0xE0995A, 0xC4733A, 0x8E4E22)

    static func patches(_ c: Canvas, _ path: CGPath, seed: String, density: Int, size: CGFloat) {
        var rng = RNG(seed)
        let bb = path.boundingBoxOfPath
        c.clipped(path) {
            for i in 0..<density {
                let x = bb.minX + (CGFloat(i % 5) + rng.range(0.1, 0.9)) / 5 * bb.width
                let y = bb.minY + (CGFloat(i / 5) + rng.range(0.1, 0.9)) / max(CGFloat(density / 5), 1) * bb.height
                let r = size * rng.range(0.75, 1.15)
                var pts: [CGPoint] = []
                for k in 0..<6 {
                    let a = CGFloat(k) / 6 * .pi * 2 + rng.range(-0.2, 0.2)
                    pts.append(P(x + cos(a) * r * rng.range(0.8, 1.1), y + sin(a) * r * rng.range(0.7, 1.0)))
                }
                let p = Shape.blob(pts, tension: 0.9)
                c.blurFill(p, patch.mid, blur: 0.2)
                c.clipped(p) { c.blob(P(x + r * 0.3, y + r * 0.3), r * 0.8, r * 0.6, patch.light.alpha(0.5)) }
            }
        }
    }

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep
        let swim = g.pose == .swim
        let headK: CGFloat = baby ? 1.18 : 1
        let bodyY: CGFloat = lying ? 6 : (swim ? 17 + g.bob : 24 + g.bob)
        // sloping back: shoulders higher than hips
        let body = Shape.blob([
            P(-10, bodyY + 1.5), P(-7, bodyY + 4.5), P(1, bodyY + 6.2), P(7, bodyY + 7), P(10, bodyY + 3),
            P(8, bodyY - 4), P(0, bodyY - 4.6), P(-7, bodyY - 4), P(-10, bodyY - 1.5),
        ], tension: 1)
        let hipY = bodyY - 2
        let far = coat.darker(0.2)
        // tail
        let tb = P(-9.6, bodyY + 2.5)
        let tw: CGFloat = g.pose == .walk ? 0.8 * sin(g.phase) : 0
        c.shade(Shape.tube([tb, tb + P(-1.6, -3), tb + P(-1.8 + tw, -8)], 1.0, 0.6), coat.darker(0.08), highlight: 0.2, shadow: 0.2)
        c.shade(Shape.ellipse(tb + P(-1.8 + tw, -8.6), 0.8, 1.6), Pal(0x6A4A34, 0x4A3222, 0x2A1C12), highlight: 0.3, shadow: 0.2)
        if g.standing {
            for (i, hip, near) in [(0, P(-5, hipY), false), (2, P(7.5, hipY), false), (1, P(-7, hipY), true), (3, P(5.5, hipY), true)] {
                let pal = near ? coat : far
                let L = hipY - 0.75
                let foot = hip + P(sin(g.swing[i]) * (L - g.lift[i]), -cos(g.swing[i]) * (L - g.lift[i]))
                let kn = hip.lerp(foot, 0.55) + P(i < 2 ? -0.8 : 0.6, 0)
                let path = Shape.tube([hip, kn, foot], near ? 3.4 : 3.0, 1.6)
                c.shade(path, pal, highlight: 0.35, shadow: 0.35, lightDir: P(1, 0.3))
                c.clipped(path) {
                    c.fill(Shape.circle(foot + P(0, -0.2), 1.1), hex(0x4A3222))
                    c.blob(kn, 1.4, 1.2, coat.dark.alpha(0.4))
                }
                if near { c.hairline(path, alpha: 0.55) }
            }
        }
        if lying {
            c.shade(Shape.tube([P(4, 1.5), P(9, 1.3), P(12.5, 1.6)], 2.4, 1.8), coat, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.ellipse(P(-5, 1.8), 4.6, 2.0), coat.darker(0.05), highlight: 0.4, shadow: 0.3)
        }
        c.shade(body, coat, highlight: 0.45, shadow: 0.5)
        patches(c, body, seed: "giraffe-body", density: 15, size: 2.1)
        // neck and head
        let neckBase = P(6.5, bodyY + 3.5)
        let rot: CGFloat = g.pose == .eat ? -0.85 : (lying ? 0.12 : g.nod * 0.6)
        AnimalArt.pivot(c, neckBase, rotate: rot, scale: headK) {
            let nTop = neckBase + P(6, 19)
            let neckPts = [neckBase + P(-1, -1.5), neckBase + P(2.5, 8), nTop]
            let neck = Shape.tube(neckPts, 7, 3.6)
            c.shade(neck, coat, highlight: 0.5, shadow: 0.45, lightDir: P(1, 0.3))
            patches(c, neck, seed: "giraffe-neck", density: 10, size: 1.5)
            // short mane down the back of the neck
            c.stroke(Shape.curve([neckBase + P(-2.2, 3), neckBase + P(1, 11), nTop + P(-1.6, 0.6)]), hex(0x8E4E22), 0.9)
            // head
            let muzzle = nTop + P(5.2, -1.6)
            let head = Shape.tube([nTop + P(-0.6, 0.4), nTop + P(2.4, 0.2), muzzle], 4.0, 2.8)
            c.shade(head, coat, highlight: 0.55, shadow: 0.4, lightDir: P(0.7, 1))
            c.clipped(head) { c.blob(muzzle + P(0.2, -0.2), 1.9, 1.6, hex(0xD9B78A)) }
            c.fill(Shape.circle(muzzle + P(0.5, 0.3), 0.3), hex(0x4A3222, 0.8))
            // ossicones
            for dx: CGFloat in [-0.8, 0.6] {
                let o = Shape.limb(nTop + P(dx, 1.6), nTop + P(dx - 0.3, 4.2), 0.9, 0.8)
                c.shade(o, coat.darker(0.05), highlight: 0.3, shadow: 0.3)
                c.fill(Shape.circle(nTop + P(dx - 0.3, 4.3), 0.75), hex(0x4A3222))
            }
            // ear sticking out sideways
            let ear = Shape.tube([nTop + P(-1.2, 1.2), nTop + P(-3, 2.0), nTop + P(-4.2, 2.0)], 1.4, 0.6)
            c.shade(ear, coat, highlight: 0.4, shadow: 0.4)
            c.hairline(ear, alpha: 0.7)
            AnimalArt.eye(c, nTop + P(1.8, 0.8), baby ? 0.75 : 0.62, closed: lying)
            if baby { AnimalArt.blush(c, nTop + P(2.6, -0.4), 0.9) }
        }
    }
}

// MARK: - Penguin

enum Penguin {
    static let back = Pal(0x6C7C92, 0x3E4A5E, 0x222A38)
    static let belly = Pal(0xFFFFFF, 0xF1F3F7, 0xC2C8D4)
    static let babyDown = Pal(0xC9C4C0, 0x99928D, 0x6A645F)
    static let orange = Pal(0xFFC27A, 0xF29A3A, 0xC46A1C)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let swim = g.pose == .swim
        let lying = g.pose == .sleep
        let backPal = baby ? babyDown : back
        // whole-body tilt
        var tilt: CGFloat = 0
        var pivotP = P(0, 0)
        if g.pose == .walk { tilt = 0.13 * sin(g.phase) }
        if g.pose == .eat { tilt = -0.55 }
        if lying { tilt = -1.45; pivotP = P(1, 2.6) }
        if swim { tilt = -1.05; pivotP = P(0, 2) }
        let feetVisible = !swim
        if feetVisible && !lying {
            let l0 = g.pose == .walk ? max(0, sin(g.phase)) * 0.9 : 0
            let l1 = g.pose == .walk ? max(0, -sin(g.phase)) * 0.9 : 0
            c.shade(Shape.ellipse(P(-1.0, 0.5 + l0), 1.6, 0.7), orange.darker(0.12), highlight: 0.4, shadow: 0.2)
            c.shade(Shape.ellipse(P(1.6, 0.5 + l1), 1.7, 0.75), orange, highlight: 0.4, shadow: 0.2)
        }
        AnimalArt.pivot(c, pivotP, rotate: tilt) {
            let yb: CGFloat = swim ? 1.2 + g.bob : 0
            let bodyP = Shape.blob([P(-0.5, 12.5 + yb), P(-3.6, 9 + yb), P(-4.4, 4 + yb), P(-3, 0.8 + yb), P(1, 0.3 + yb),
                                    P(4, 2.5 + yb), P(4.4, 7 + yb), P(3, 11.5 + yb)], tension: 1)
            c.shade(bodyP, backPal, highlight: 0.5, shadow: 0.45)
            // white belly on the front (right) side
            c.clipped(bodyP) {
                let bellyP = Shape.blob([P(1.2, 9.4 + yb), P(-0.6, 5 + yb), P(0.2, 1 + yb), P(3.4, 1.4 + yb), P(5, 6 + yb), P(3.6, 9.6 + yb)], tension: 1)
                c.shade(bellyP, baby ? Pal(0xF4F2EE, 0xE2DED8, 0xB8B2AA) : belly, highlight: 0.5, shadow: 0.35, lightDir: P(0.9, 0.4))
            }
            // head
            let hc = P(0.8, 12.6 + yb)
            let headK: CGFloat = baby ? 1.2 : 1
            AnimalArt.pivot(c, hc, rotate: g.pose == .walk ? g.nod * 2 : 0, scale: headK) {
                let head = Shape.circle(hc, 3.2)
                c.shade(head, backPal, highlight: 0.55, shadow: 0.4)
                if baby {
                    c.clipped(head) { c.blob(hc + P(1.6, -0.6), 2.2, 1.8, hex(0xFFFFFF, 0.9)) }
                } else {
                    // golden cheek accent
                    c.clipped(head) { c.blob(hc + P(0.6, -1.8), 1.5, 1.2, hex(0xF6C14E, 0.85)) }
                }
                let beak = Shape.blob([hc + P(2.4, 0.6), hc + P(5.2, -0.4), hc + P(2.6, -0.9)], tension: 0.6)
                c.shade(beak, orange, highlight: 0.5, shadow: 0.2)
                c.hairline(beak, alpha: 0.5, width: 0.25)
                AnimalArt.eye(c, hc + P(1.5, 0.9), baby ? 0.72 : 0.6, closed: lying)
                if baby { AnimalArt.blush(c, hc + P(1.6, -0.6), 0.8) }
            }
            // flipper
            let flap: CGFloat = g.pose == .walk ? 0.3 + 0.25 * sin(g.phase) : (swim ? 0.9 + g.bob : 0.15)
            AnimalArt.pivot(c, P(-1.6, 9 + yb), rotate: flap) {
                let fl = Shape.blob([P(-1.6, 9.4 + yb), P(-3.2, 6 + yb), P(-3.0, 2.6 + yb), P(-1.6, 3.6 + yb), P(-0.6, 7.6 + yb)], tension: 1)
                c.shade(fl, backPal.darker(0.1), highlight: 0.4, shadow: 0.3)
                c.hairline(fl, alpha: 0.6)
            }
        }
    }
}
