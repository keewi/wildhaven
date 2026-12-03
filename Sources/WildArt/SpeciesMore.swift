import CoreGraphics
import Foundation
import WildCore

// More original species: hippo, kangaroo, flamingo and polar bear. Same conventions as Species.swift:
// adult size, facing right, ground at y = 0; AnimalArt scales babies down and enlarges their heads.

// MARK: - Hippo

enum Hippo {
    static let skin = Pal(0xDDBFC6, 0xA0808E, 0x5E4658)
    static let pink = Pal(0xFFDCE0, 0xF0AEB8, 0xC67C8A)
    static let nail = hex(0xEDE2DC)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep, swim = g.pose == .swim, eat = g.pose == .eat
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        let bodyY: CGFloat = lying ? 8.4 : (swim ? 13.2 + g.bob : 12.8 + g.bob)
        let body = Shape.blob([
            P(-15, bodyY + 0.5), P(-13, bodyY + 6.4), P(-3, bodyY + 8.6), P(7, bodyY + 7.6), P(12.5, bodyY + 3),
            P(11.6, bodyY - 5.4), P(2, bodyY - 8), P(-9, bodyY - 7.7), P(-14.2, bodyY - 4.4),
        ], tension: 1)
        let far = skin.darker(0.2)
        let hipY = bodyY - 4.6
        // short tail with a flat little tuft
        let tb = P(-14.6, bodyY + 2.4)
        let tw: CGFloat = g.pose == .walk ? 0.7 * sin(g.phase * 2) : 0
        if !swim {   // under the water when swimming
            c.shade(Shape.tube([tb, tb + P(-2, -1.3), tb + P(-2.6 + tw, -3.6)], 1.7, 1.0), skin.darker(0.08), highlight: 0.2, shadow: 0.2)
            c.shade(Shape.ellipse(tb + P(-2.6 + tw, -4.2), 0.95, 1.15), skin.darker(0.35), highlight: 0.2, shadow: 0.1)
        }
        if g.standing {
            for (i, hip, near) in [(0, P(-7, hipY), false), (2, P(8, hipY), false), (1, P(-10, hipY), true), (3, P(5, hipY), true)] {
                _ = AnimalArt.leg(c, hip: hip, length: hipY, angle: g.swing[i] * 0.75, lift: g.lift[i] * 0.8,
                                  w0: near ? 6.4 : 5.8, w1: near ? 5.6 : 5.0, pal: near ? skin : far,
                                  hoof: nail.alpha(0.85), hairline: near)
            }
        }
        if lying {
            c.shade(Shape.ellipse(P(9, 2.2), 5.4, 2.4), skin, highlight: 0.4, shadow: 0.3)
            c.shade(Shape.ellipse(P(-10, 2.2), 5.2, 2.4), skin.darker(0.05), highlight: 0.4, shadow: 0.3)
        }
        c.shade(body, skin, highlight: 0.55, shadow: 0.5)
        c.clipped(body) {
            // pink belly and a wet sheen along the back
            c.blob(P(-1, bodyY - 7.5), 13, 3.6, pink.mid.alpha(0.55))
            c.blob(P(1, bodyY + 6.4), 9, 1.6, hex(0xFFFFFF, 0.35))
            for (x, y) in [(-9.0, 4.0), (-5.5, 5.6), (-11.0, 1.4), (2.5, 5.0)] as [(CGFloat, CGFloat)] {
                c.blob(P(x, bodyY + y), 1.1, 0.8, skin.dark.alpha(0.18))
            }
        }
        c.hairline(Shape.curve([P(9.5, bodyY - 1), P(10.6, bodyY - 4), P(9, bodyY - 6.2)]), alpha: 0.3)

        // head
        let neck = P(11, bodyY + 2)
        let hc = P(15.2, bodyY + 2.2)
        if eat {
            let rot: CGFloat = -0.42
            let to = AnimalArt.dropTarget(pivot: neck, tip: hc + P(9.6, -4.0), rotate: rot, scale: headK, groundY: 0.5)
            let headW = AnimalArt.rot(neck + (hc - neck) * headK, around: neck, rot) + (to - neck)
            let n = Shape.tube([P(7.5, bodyY + 1.5), P(11.5, bodyY - 0.5), headW + P(-2.5, 0.2)], 11, 8.5 * min(headK, 1.1))
            c.shade(n, skin, highlight: 0.4, shadow: 0.45, lightDir: P(0.7, 1))
            AnimalArt.place(c, from: neck, to: to, rotate: rot, scale: headK) { head(c, hc, baby: baby, closed: false) }
        } else if lying {
            let rot: CGFloat = -0.1
            let to = AnimalArt.dropTarget(pivot: neck, tip: hc + P(6, -5.0), rotate: rot, scale: headK, groundY: 0.4)
            AnimalArt.place(c, from: neck, to: P(to.x - 0.6, to.y), rotate: rot, scale: headK) { head(c, hc, baby: baby, closed: true) }
        } else {
            // Swimming: the head tips up so eyes, ears and nostrils ride high above the water ("eyes and nose up").
            let rot: CGFloat = swim ? 0.2 : g.nod
            AnimalArt.pivot(c, neck, rotate: rot, scale: headK) { head(c, hc, baby: baby, closed: false) }
        }
    }

    static func head(_ c: Canvas, _ hc: CGPoint, baby: Bool, closed: Bool) {
        // far ear
        let farEar = Shape.ellipse(hc + P(-2.2, 5.5), 1.2, 1.5, rotation: -0.2)
        c.shade(farEar, skin.darker(0.18), highlight: 0.3, shadow: 0.3)
        let head = Shape.blob([hc + P(-5.6, -1.4), hc + P(-5, 3.4), hc + P(-1.5, 5.4), hc + P(2.5, 4.6), hc + P(6.5, 4.4),
                               hc + P(9.6, 3.0), hc + P(10.6, -0.6), hc + P(9.2, -4.2), hc + P(4, -5.3), hc + P(-1.5, -4.8)], tension: 1)
        c.shade(head, skin, highlight: 0.55, shadow: 0.45)
        c.clipped(head) {
            c.blob(hc + P(6.5, -3.2), 5.2, 2.8, pink.mid.alpha(0.6))   // pink lower muzzle
            c.blob(hc + P(5, 3.6), 4, 1.4, hex(0xFFFFFF, 0.3))
        }
        // nostril mound
        let mound = Shape.ellipse(hc + P(8.4, 3.0), 2.0, 1.3, rotation: -0.25)
        c.shade(mound, skin.lighter(0.05), highlight: 0.5, shadow: 0.25)
        for (dx, dy) in [(7.7, 3.5), (9.3, 3.0)] as [(CGFloat, CGFloat)] {
            c.fill(Shape.ellipse(hc + P(dx, dy), 0.42, 0.26, rotation: -0.4), hex(0x2A1C26, 0.85))
        }
        // eye bump on top of the head
        let bump = Shape.ellipse(hc + P(1.2, 4.8), 2.1, 1.5)
        c.shade(bump, skin, highlight: 0.5, shadow: 0.3)
        AnimalArt.eye(c, hc + P(1.7, 4.7), baby ? 0.9 : 0.72, closed: closed)
        // near ear with a pink inside
        let ear = Shape.ellipse(hc + P(-3.4, 5.6), 1.3, 1.65, rotation: 0.35)
        c.shade(ear, skin, highlight: 0.4, shadow: 0.3)
        c.fill(Shape.ellipse(hc + P(-3.2, 5.6), 0.6, 0.9, rotation: 0.35), pink.dark.alpha(0.7))
        c.hairline(ear, alpha: 0.6)
        // smile
        c.stroke(Shape.curve([hc + P(10.2, -1.6), hc + P(7, -2.4), hc + P(3.6, -1.6)]), hex(0x3A2430, 0.55), 0.35)
        if !baby {
            // two small tusks peeking from the smile
            c.fill(Shape.ellipse(hc + P(8.6, -1.6), 0.4, 0.6), hex(0xFFFBF0))
        }
        AnimalArt.blush(c, hc + P(4.6, -0.4), baby ? 1.6 : 1.3)
    }
}

// MARK: - Kangaroo

enum Kangaroo {
    static let fur = Pal(0xF5CC9F, 0xD49866, 0x8F5A36)
    static let cream = Pal(0xFFF6E8, 0xF6E0C4, 0xD2B28C)
    static let darkTip = hex(0x4A3022)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep, swim = g.pose == .swim, eat = g.pose == .eat
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        // Kangaroos hop: frame 0 crouched, 1 pushing off, 2 airborne and tucked, 3 landing.
        var rise: CGFloat = 0, crouch: CGFloat = 0, lean: CGFloat = 0, toe: CGFloat = 0
        if g.pose == .walk {
            switch g.frame {
            case 0: crouch = 1
            case 1: rise = 2.2; lean = -0.22; toe = -0.55
            case 2: rise = 3.6; crouch = 0.5; lean = -0.3; toe = -0.25
            default: rise = 1.0; crouch = 0.4; lean = -0.12; toe = -0.15
            }
        }
        if eat { lean = -0.78; crouch = 0.6 }
        if lying { lean = -1.25; crouch = 2.6 }
        if swim { rise = -6.5 + g.bob }
        let far = fur.darker(0.2)
        c.group {
            c.ctx.translateBy(x: 0, y: rise)
            let hip = P(-2.5, 8.6 - crouch * 1.6)
            // tail: rests on the ground when standing, streams out behind in the air
            let tb = hip + P(-3.2, -1.4)
            let tailEnd: CGPoint = rise > 0.5 ? P(-18, 3.2 + rise * 0.3) : (lying ? P(-17, 0.9) : P(-17.5, 0.9 - rise))
            let tail = Shape.tube([tb, tb + P(-4.5, -3.4), P((tb.x + tailEnd.x) / 2 - 1, (tb.y + tailEnd.y) / 2 - 2.4), tailEnd], 4.4, 1.3)
            c.shade(tail, fur.darker(0.06), highlight: 0.35, shadow: 0.35, lightDir: P(0.4, 1))
            c.clipped(tail) { c.blob(tailEnd, 2.4, 1.6, darkTip.alpha(0.5)) }
            c.hairline(tail, alpha: 0.3)

            // hind legs: big thigh, shin to the heel, long foot along the ground
            func hindLeg(_ pal: Pal, _ dx: CGFloat, near: Bool) {
                let h = hip + P(dx, 0)
                let heel: CGPoint, toeP: CGPoint
                if lying {
                    heel = P(-4 + dx, 1.1); toeP = P(4.5 + dx, 1.0)
                } else {
                    let hy = max(1.1, 1.2 - rise + (toe < 0 ? 1.8 : 0))
                    heel = P(-5.2 + dx + crouch * 0.4, hy)
                    let ang = toe
                    toeP = heel + P(9.2 * cos(ang), 9.2 * sin(ang) - (hy - 1.0) * 0.2)
                }
                let knee = h + P(3.2, -3.2 + crouch * 0.8)
                let shin = Shape.tube([knee, knee.lerp(heel, 0.5) + P(-0.6, 0), heel], 3.2, 2.0)
                c.shade(shin, pal, highlight: 0.3, shadow: 0.35)
                let foot = Shape.tube([heel, heel.lerp(toeP, 0.55) + P(0, 0.25), toeP], 2.4, 1.6)
                c.shade(foot, pal, highlight: 0.35, shadow: 0.3, lightDir: P(0.3, 1))
                c.clipped(foot) { c.blob(toeP, 1.8, 1.4, darkTip.alpha(0.55)) }
                let thigh = Shape.ellipse(h + P(1.2, -0.4), 5.4, 4.2, rotation: -0.5 + lean * 0.3)
                c.shade(thigh, pal, highlight: 0.45, shadow: 0.4)
                if near { c.hairline(foot, alpha: 0.5); c.hairline(thigh, alpha: 0.35) }
            }
            hindLeg(far, 1.6, near: false)

            // torso, arms and head lean around the hip
            let torso = Shape.blob([P(-6.6, 7), P(-6.4, 12), P(-3.6, 17.4), P(0.8, 20.4), P(4.4, 20), P(5.8, 16.6),
                                    P(4.6, 11), P(2.2, 6.2), P(-2.4, 4.6)].map { $0 + P(0, -crouch * 1.6) }, tension: 1)
            let sh = P(3.6, 16.4 - crouch * 1.6)
            func R(_ p: CGPoint) -> CGPoint { AnimalArt.rot(p, around: hip, lean) }
            func arm(_ pal: Pal, _ o: CGPoint) {
                let s = R(sh + o)
                let paw: CGPoint
                if eat || lying { paw = P(s.x + 3.2, 0.9 - rise) } else { paw = R(sh + o + P(3.0, -4.4)) }
                let elbow = s.lerp(paw, 0.5) + P(0.8, 0.4)
                let a = Shape.tube([s, elbow, paw], 1.9, 1.3)
                c.shade(a, pal, highlight: 0.35, shadow: 0.3)
                c.fill(Shape.circle(paw, 0.7), darkTip.alpha(0.6))
                c.hairline(a, alpha: 0.4)
            }
            arm(far, P(-1.0, 0.2))
            AnimalArt.pivot(c, hip, rotate: lean) {
                c.shade(torso, fur, highlight: 0.5, shadow: 0.45)
                c.clipped(torso) {
                    c.blob(P(3.2, 11.5 - crouch * 1.6), 3.4, 7, cream.mid.alpha(0.9))
                    c.blob(P(3.6, 13 - crouch * 1.6), 2, 4, cream.light.alpha(0.6))
                }
            }
            hindLeg(fur, 0, near: true)
            arm(fur, .zero)

            // head
            let neck = R(P(2.4, 19.6 - crouch * 1.6))
            let hc0 = P(4.6, 23.6)
            let neckLocal = P(2.4, 19.6)
            if eat || lying {
                let rot: CGFloat = eat ? -0.95 : -0.25
                let to = AnimalArt.dropTarget(pivot: neckLocal, tip: hc0 + P(eat ? 6.6 : 3, eat ? -1.6 : -2.6), rotate: rot, scale: headK,
                                              groundY: (eat ? 0.5 : 2.2) - rise)
                let hw = AnimalArt.rot(neckLocal + (hc0 - neckLocal) * headK, around: neckLocal, rot) + (to - neckLocal)
                let n = Shape.tube([neck + P(-1.4, -0.8), neck.lerp(hw, 0.5) + P(0, 0.8), hw + P(-1, 0)], 4.2, 3.2)
                c.shade(n, fur, highlight: 0.4, shadow: 0.35, lightDir: P(0.6, 1))
                AnimalArt.place(c, from: neckLocal, to: to, rotate: rot, scale: headK) { head(c, hc0, baby: baby, closed: lying) }
            } else {
                let to = neck
                AnimalArt.place(c, from: neckLocal, to: to, rotate: lean * 0.5 + g.nod, scale: headK) {
                    let n = Shape.tube([neckLocal + P(-1.6, -1.6), neckLocal + P(0.6, 1.4), hc0 + P(-1, -0.6)], 4.4, 3.6)
                    c.shade(n, fur, highlight: 0.4, shadow: 0.3, lightDir: P(0.6, 1))
                    head(c, hc0, baby: baby, closed: false)
                }
            }
        }
    }

    static func head(_ c: Canvas, _ hc: CGPoint, baby: Bool, closed: Bool) {
        let earLen: CGFloat = baby ? 0.85 : 1
        func ear(_ o: CGPoint, _ pal: Pal) {
            let e = Shape.tube([hc + o, hc + o + P(-1.0, 3.0 * earLen), hc + o + P(-2.0, 5.4 * earLen)], 2.3, 0.9)
            c.shade(e, pal, highlight: 0.4, shadow: 0.35)
            c.clipped(e) { c.blob(hc + o + P(-0.6, 2.6 * earLen), 0.6, 2.0, hex(0xD98C82, 0.6), rotation: 0.3) }
            c.hairline(e, alpha: 0.6)
        }
        ear(P(0.2, 2.0), fur.darker(0.15))
        let head = Shape.blob([hc + P(-2.8, 0.6), hc + P(-1.8, 2.7), hc + P(1.2, 2.9), hc + P(4.0, 1.4), hc + P(6.8, -0.4),
                               hc + P(6.6, -1.8), hc + P(3.4, -2.5), hc + P(-0.8, -2.6), hc + P(-2.8, -1.3)], tension: 1)
        c.shade(head, fur, highlight: 0.55, shadow: 0.4)
        c.clipped(head) { c.blob(hc + P(2.6, -2.2), 3.4, 1.2, cream.mid.alpha(0.8)) }
        c.fill(Shape.ellipse(hc + P(6.5, -0.7), 0.85, 0.6, rotation: -0.3), darkTip)
        c.stroke(Shape.curve([hc + P(6.2, -1.6), hc + P(5.4, -2.0), hc + P(4.6, -1.9)]), darkTip.alpha(0.6), 0.28)
        AnimalArt.eye(c, hc + P(1.8, 0.8), baby ? 0.78 : 0.62, closed: closed)
        if baby { AnimalArt.blush(c, hc + P(2.4, -0.9), 0.9) }
        ear(P(-0.9, 2.1), fur)
    }
}

// MARK: - Flamingo

enum Flamingo {
    static let pink = Pal(0xFFD6DA, 0xF7A0AE, 0xCB6480)
    static let deep = Pal(0xFA8C9E, 0xE05C78, 0xA23656)
    static let legPal = Pal(0xFAB8C2, 0xE88A9A, 0xAF566A)
    static let chick = Pal(0xF4F0EC, 0xD9D3CD, 0xA59D96)
    static let chickLeg = Pal(0xB9B0AA, 0x8D847E, 0x5E5752)
    static let beakPal = Pal(0xFFF3E8, 0xF2DCC8, 0xC4A68A)
    static let black = hex(0x231C22)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep, swim = g.pose == .swim, eat = g.pose == .eat
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        let bodyPal = baby ? chick : pink
        let lp = baby ? chickLeg : legPal
        let B = P(0, 15 + g.bob * 0.6 - (baby ? 1.2 : 0))
        let hip = B + P(0.6, -2.4)
        // legs (the backward-bending joint is the ankle)
        func leg(foot: CGPoint, ankleBack: CGFloat, w: CGFloat, pal: Pal, near: Bool) {
            let ankle = hip.lerp(foot, 0.48) + P(-ankleBack, 0)
            let l = Shape.tube([hip, ankle, foot + P(0, 0.4)], w, w * 0.8, samples: 10)
            c.shade(l, pal, highlight: 0.3, shadow: 0.25)
            c.fill(Shape.circle(ankle, w * 0.75), pal.dark.alpha(0.5))
            c.shade(Shape.ellipse(foot + P(0.7, 0.3), 1.5, 0.5), pal.darker(0.05), highlight: 0.3, shadow: 0.2)
            if near { c.hairline(l, alpha: 0.4, width: 0.25) }
        }
        let oneLeg = g.pose == .stand || lying
        if oneLeg {
            // the other leg folded up under the body: the classic flamingo "4"
            let knee = hip + P(1.6, -4.6)
            let t = Shape.tube([hip + P(-0.4, 0), knee, hip + P(-2.4, -1.8)], 1.0, 0.85, samples: 10)
            c.shade(t, lp.darker(0.15), highlight: 0.3, shadow: 0.2)
            c.fill(Shape.circle(knee, 0.7), lp.dark.alpha(0.5))
            leg(foot: P(0, 0), ankleBack: 0.5, w: 1.0, pal: lp, near: true)
        } else if eat {
            leg(foot: P(-2.2, 0), ankleBack: 0.6, w: 0.95, pal: lp.darker(0.15), near: false)
            leg(foot: P(2.0, 0), ankleBack: 0.4, w: 1.0, pal: lp, near: true)
        } else {
            for (i, near) in [(0, false), (1, true)] {
                let s = g.swing[i == 0 ? 0 : 1] * 1.7
                let lift = g.lift[i == 0 ? 0 : 1] * 0.9
                leg(foot: P(sin(s) * 11, lift), ankleBack: 0.5 + lift * 0.6, w: near ? 1.0 : 0.95, pal: near ? lp : lp.darker(0.15), near: near)
            }
        }

        let tilt: CGFloat = eat ? -0.28 : (g.pose == .walk ? g.nod : 0)
        AnimalArt.pivot(c, hip, rotate: tilt) {
            let body = Shape.blob([B + P(-8.4, 1.6), B + P(-5, 3.6), B + P(1, 4.4), B + P(5.6, 3.0), B + P(6.6, 0),
                                   B + P(4, -3.6), B + P(-2, -4.0), B + P(-6.6, -1.4)], tension: 1)
            c.shade(body, bodyPal, highlight: 0.55, shadow: 0.45)
            // folded wing with dark flight feathers at the back
            let wing = Shape.blob([B + P(-8, 1.8), B + P(-3, 3.4), B + P(3, 3.0), B + P(4.2, 0.4), B + P(-1, -1.8), B + P(-6.8, -0.6)], tension: 1)
            if baby {
                c.shade(wing, chick.darker(0.08), highlight: 0.4, shadow: 0.25)
            } else {
                c.shade(wing, deep, highlight: 0.45, shadow: 0.3)
                c.clipped(wing) {
                    for k in 0..<3 {
                        let y = CGFloat(k) * 0.9
                        c.blurStroke(Shape.curve([B + P(-1, 1.6 - y), B + P(-4, 1.2 - y), B + P(-7.5, 1.4 - y * 0.6)]), pink.light.alpha(0.35), width: 0.4, blur: 0.15)
                    }
                }
                let prim = Shape.tube([B + P(-3.6, 0.1), B + P(-6.6, 0.5), B + P(-9.0, 1.3)], 1.5, 0.6)
                c.shade(prim, Pal(0x4A3E48, 0x2A2128, 0x141014), highlight: 0.3, shadow: 0.1)
            }
            c.hairline(wing, alpha: 0.4, width: 0.3)
        }

        // neck and head
        let H0 = P(6.6, 27.4 - (baby ? 3.2 : 0))
        let neckBase = AnimalArt.rot(B + P(4.6, 1.6), around: hip, tilt)
        let neckW: CGFloat = baby ? 2.2 : 1.9
        if eat {
            // Feeding: the neck arcs forward and down, the head upside down with the beak on the ground.
            let rot: CGFloat = -2.3
            let to = AnimalArt.dropTarget(pivot: H0, tip: H0 + P(4.0, -2.0), rotate: rot, scale: headK, groundY: 0.35, x: 8.6)
            let pts = [neckBase, neckBase + P(4.2, 3.6), P(to.x + 2.8, 9.5), to + P(0.6, 1.0)]
            let n = Shape.tube(pts, neckW, neckW * 0.8)
            c.shade(n, bodyPal, highlight: 0.4, shadow: 0.3, lightDir: P(1, 0.4))
            c.hairline(n, alpha: 0.25, width: 0.25)
            AnimalArt.place(c, from: H0, to: to, rotate: rot, scale: headK) { head(c, H0, baby: baby, closed: false) }
        } else if lying {
            // Asleep on one leg: neck folded back, head tucked on the back.
            let to = B + P(-1.2, 5.0)
            let n = Shape.tube([neckBase, neckBase + P(1.8, 4.6), to + P(4.2, 1.6), to + P(1.2, 0.2)], neckW, neckW * 0.9)
            c.shade(n, bodyPal, highlight: 0.4, shadow: 0.3)
            c.hairline(n, alpha: 0.25, width: 0.25)
            c.group {
                c.ctx.translateBy(x: to.x, y: to.y)
                c.ctx.scaleBy(x: -headK, y: headK)
                c.ctx.rotate(by: 0.35)
                c.ctx.translateBy(x: -H0.x, y: -H0.y)
                head(c, H0, baby: baby, closed: true)
            }
        } else {
            let sway: CGFloat = g.pose == .walk ? 0.4 * sin(g.phase * 2) : 0
            let to = H0 + P(sway, 0)
            let pts = [neckBase, neckBase + P(3.2, 4.6), P(4.6, (neckBase.y + to.y) / 2 + 2), to + P(-0.8, -1.2)]
            let n = Shape.tube(pts, neckW, neckW * 0.8)
            c.shade(n, bodyPal, highlight: 0.4, shadow: 0.3, lightDir: P(1, 0.4))
            c.hairline(n, alpha: 0.25, width: 0.25)
            AnimalArt.place(c, from: H0, to: to, rotate: g.nod, scale: headK) { head(c, H0, baby: baby, closed: false) }
        }
    }

    static func head(_ c: Canvas, _ h: CGPoint, baby: Bool, closed: Bool) {
        let hd = Shape.ellipse(h, 2.0, 1.85)
        c.shade(hd, baby ? chick : pink, highlight: 0.55, shadow: 0.35)
        if baby {
            // chicks have a short straight grey beak
            let b = Shape.tube([h + P(1.4, 0.1), h + P(3.0, -0.3), h + P(3.8, -0.7)], 1.2, 0.6)
            c.shade(b, Pal(0x8A8288, 0x5A535A, 0x332E33), highlight: 0.3, shadow: 0.1)
        } else {
            // the bent beak: pale base, black tip
            let pts = [h + P(1.0, 0.4), h + P(3.0, 0.4), h + P(4.3, -0.8), h + P(4.0, -2.0)]
            let b = Shape.tube(pts, 1.7, 0.7)
            c.shade(b, beakPal, highlight: 0.4, shadow: 0.2)
            c.clipped(b) {
                c.blurFill(Shape.ellipse(h + P(4.4, -1.4), 1.6, 1.9), black, blur: 0.12)
            }
            c.hairline(b, alpha: 0.45, width: 0.25)
        }
        AnimalArt.eye(c, h + P(0.5, 0.45), baby ? 0.6 : 0.5, closed: closed)
        if baby { AnimalArt.blush(c, h + P(0.6, -0.8), 0.7) }
    }
}

// MARK: - Polar bear

enum PolarBear {
    static let fur = Pal(0xFFFFFC, 0xF6F1E6, 0xC4BBA8)
    static let ink = hex(0x1E1A1E)

    static func draw(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        // Swimming: the bear paddles chest-high, front tipped up, so the head and shoulders clear the water
        // and the back slopes down into it.
        if g.pose == .swim {
            AnimalArt.pivot(c, P(-2, AnimalArt.swimLine("polarBear")), rotate: 0.16) { pose(c, g, baby: baby) }
        } else {
            pose(c, g, baby: baby)
        }
    }

    static func pose(_ c: Canvas, _ g: AnimalArt.Gait, baby: Bool) {
        let lying = g.pose == .sleep, swim = g.pose == .swim, eat = g.pose == .eat
        let headK: CGFloat = baby ? AnimalArt.babyHead : 1
        let bodyY: CGFloat = lying ? 6.6 : (swim ? 11.4 + g.bob : 13 + g.bob)
        let body = Shape.blob([
            P(-15, bodyY + 1), P(-13.4, bodyY + 5.8), P(-5, bodyY + 6.6), P(3, bodyY + 5.6), P(8, bodyY + 4.2),
            P(10.4, bodyY), P(8.6, bodyY - 5.2), P(0, bodyY - 6.2), P(-9, bodyY - 6), P(-14, bodyY - 3.4),
        ], tension: 1)
        let far = fur.darker(0.18)
        let hipY = bodyY - 3
        // tail nub
        if !swim { c.shade(Shape.ellipse(P(-15.4, bodyY + 2.6), 1.4, 1.2), fur.darker(0.05), highlight: 0.3, shadow: 0.2) }
        if g.standing {
            for (i, hip, near) in [(0, P(-8, hipY), false), (2, P(7, hipY), false), (1, P(-10.5, hipY), true), (3, P(4.6, hipY), true)] {
                let f = AnimalArt.leg(c, hip: hip, length: hipY, angle: g.swing[i] * 0.85, lift: g.lift[i], w0: near ? 5.8 : 5.2,
                                      w1: near ? 4.2 : 3.8, pal: near ? fur : far, hoof: nil, knee: i < 2 ? -0.9 : 0.5, hairline: near)
                let paw = Shape.ellipse(f + P(0.7, 0.1), near ? 2.6 : 2.3, 1.15)
                c.shade(paw, near ? fur : far, highlight: 0.4, shadow: 0.3)
                for k in 0..<3 { c.fill(Shape.circle(f + P(1.4 + CGFloat(k) * 0.75, 0.2), 0.22), ink.alpha(near ? 0.55 : 0.35)) }
                if near { c.hairline(paw, alpha: 0.4) }
            }
        }
        if lying {
            c.shade(Shape.ellipse(P(-9, 2.0), 5, 2.2), fur.darker(0.05), highlight: 0.4, shadow: 0.3)
        }
        c.shade(body, fur, highlight: 0.5, shadow: 0.42)
        c.clipped(body) {
            // soft fur texture: light strokes along the back, warm shade under the belly
            var rng = RNG("polar-fur")
            for _ in 0..<9 {
                let x = rng.range(-13, 8), y = bodyY + rng.range(-1, 5.5)
                c.stroke(Shape.curve([P(x, y), P(x + 1.4, y + 0.3), P(x + 2.6, y - 0.1)]), fur.dark.alpha(0.18), 0.3)
            }
            c.blob(P(-2, bodyY - 6.2), 12, 2.6, hex(0xC9B998, 0.35))
        }
        c.hairline(Shape.curve([P(-12.5, bodyY + 4.4), P(-6, bodyY + 6.6), P(2, bodyY + 5.8)]), alpha: 0.2)

        let neck = P(7, bodyY + 2)
        let hc = P(14.6, bodyY + 3.4)
        if lying {
            // front paws stretched out, chin resting on them
            c.shade(Shape.tube([P(4, 1.8), P(10, 1.6), P(15.5, 1.6)], 3.4, 3.0), fur, highlight: 0.4, shadow: 0.3)
            c.hairline(Shape.ellipse(P(15.2, 1.6), 1.6, 1.5), alpha: 0.3)
        }
        if eat || lying {
            let rot: CGFloat = eat ? -0.6 : -0.08
            let tip = eat ? hc + P(6.2, -1.6) : hc + P(3, -3.2)
            let to = AnimalArt.dropTarget(pivot: neck, tip: tip, rotate: rot, scale: headK, groundY: eat ? 0.4 : 3.1)
            let hw = AnimalArt.rot(neck + (hc - neck) * headK, around: neck, rot) + (to - neck)
            let n = Shape.tube([P(4, bodyY + 1.5), P(9, bodyY + 0.8), hw + P(-2.4, 0)], 9.6, 6.4 * min(headK, 1.1))
            c.shade(n, fur, highlight: 0.45, shadow: 0.4, lightDir: P(0.6, 1))
            AnimalArt.place(c, from: neck, to: to, rotate: rot, scale: headK) { head(c, hc, baby: baby, closed: lying) }
        } else {
            let rot: CGFloat = swim ? 0.2 : g.nod
            AnimalArt.pivot(c, neck, rotate: rot, scale: 1) {
                let n = Shape.tube([P(5, bodyY + 0.5), P(9.5, bodyY + 2.6), hc + P(-2.2, 0)], 8.4, 6.2)
                c.shade(n, fur, highlight: 0.25, shadow: 0.3, lightDir: P(0.6, 1))
                AnimalArt.pivot(c, hc + P(-2.2, 0), scale: headK) { head(c, hc, baby: baby, closed: false) }
            }
        }
    }

    static func head(_ c: Canvas, _ hc: CGPoint, baby: Bool, closed: Bool) {
        for (p, isFar) in [(hc + P(-0.4, 3.0), true), (hc + P(-1.8, 2.9), false)] {
            let e = Shape.circle(p, 1.25)
            c.shade(e, isFar ? fur.darker(0.15) : fur, highlight: 0.4, shadow: 0.3)
            c.fill(Shape.circle(p + P(0.1, -0.1), 0.55), hex(0x9C8E80, 0.6))
            c.hairline(e, alpha: 0.55)
        }
        let head = Shape.blob([hc + P(-3.4, -1.8), hc + P(-3.0, 2.2), hc + P(-0.4, 3.3), hc + P(2.6, 2.5), hc + P(5.0, 0.9),
                               hc + P(6.6, -0.4), hc + P(6.2, -1.8), hc + P(3.0, -2.9), hc + P(-1.0, -3.1)], tension: 1)
        c.shade(head, fur, highlight: 0.6, shadow: 0.4)
        c.clipped(head) { c.blob(hc + P(-0.6, -2.6), 3.2, 1.2, hex(0xC9B998, 0.35)) }
        c.fill(Shape.blob([hc + P(5.6, 0.1), hc + P(6.9, -0.2), hc + P(6.6, -1.1), hc + P(5.7, -0.9)], tension: 1), ink)
        c.fill(Shape.circle(hc + P(6.2, -0.15), 0.22), hex(0xFFFFFF, 0.6))
        c.stroke(Shape.curve([hc + P(6.2, -1.3), hc + P(5.4, -2.0), hc + P(4.2, -2.0)]), ink.alpha(0.6), 0.3)
        AnimalArt.eye(c, hc + P(2.4, 0.9), baby ? 0.75 : 0.58, closed: closed)
        if baby { AnimalArt.blush(c, hc + P(2.6, -0.8), 1.0) }
    }
}
