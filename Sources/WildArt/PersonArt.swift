import CoreGraphics
import Foundation
import WildCore

/// Guests (8 looks) and staff (keeper, maintenance), small chibi figures facing right.
enum PersonArt {
    enum Hair { case short, ponytail, curly, long, bun, grey }
    enum Hat { case none, sunHat, cap, brim, kidCap }

    struct Look {
        var shirt: RGBA
        var pants: RGBA
        var skin: (RGBA, RGBA)
        var hair: RGBA
        var hairStyle: Hair
        var hat: Hat = .none
        var hatColor: RGBA = hex(0xF0E2C0)
        var scale: CGFloat = 1
        var shorts = false
        var overalls = false
        var accent: RGBA? = nil   // backpack / satchel colour
    }

    static let skins: [(RGBA, RGBA)] = [
        (hex(0xF6D8BC), hex(0xCF9F80)), (hex(0xD9A77E), hex(0x9C6B47)), (hex(0x8D5A3B), hex(0x5E3A24)),
        (hex(0xF2CDA8), hex(0xC48E68)), (hex(0xB27A52), hex(0x7A4C30)),
    ]

    static func look(_ kind: PersonKind) -> Look {
        switch kind {
        case let .guest(n):
            switch ((n % 8) + 8) % 8 {
            case 0: return Look(shirt: hex(0xE25B54), pants: hex(0x4C6E9E), skin: skins[0], hair: hex(0x6B4428), hairStyle: .short)
            case 1: return Look(shirt: hex(0x2FA6A0), pants: hex(0xD9C08E), skin: skins[1], hair: hex(0x231A16), hairStyle: .ponytail, shorts: true, accent: hex(0xF2B43C))
            case 2: return Look(shirt: hex(0xF4C443), pants: hex(0x3E3A48), skin: skins[2], hair: hex(0x1C1514), hairStyle: .curly)
            case 3: return Look(shirt: hex(0x9A6BC9), pants: hex(0x8A8E99), skin: skins[3], hair: hex(0xE8C77A), hairStyle: .long)
            case 4: return Look(shirt: hex(0xF08A3E), pants: hex(0x4C6E9E), skin: skins[4], hair: hex(0x2A1E18), hairStyle: .short,
                                hat: .sunHat, hatColor: hex(0xF3E3B6))
            case 5: return Look(shirt: hex(0xEE86A8), pants: hex(0x2F416A), skin: skins[3], hair: hex(0xB6532E), hairStyle: .bun, shorts: true)
            case 6: return Look(shirt: hex(0x8ACB4E), pants: hex(0x3F78C2), skin: skins[1], hair: hex(0x5A3A22), hairStyle: .short,
                                hat: .kidCap, hatColor: hex(0xE2463E), scale: 0.72, shorts: true)
            default: return Look(shirt: hex(0x7FB9E6), pants: hex(0x7A5A40), skin: skins[2], hair: hex(0xD8D6D2), hairStyle: .grey, accent: hex(0x9C6B47))
            }
        case .staff(.keeper):
            return Look(shirt: hex(0x7C8C48), pants: hex(0x6A733E), skin: skins[0], hair: hex(0x5A3A22), hairStyle: .short,
                        hat: .brim, hatColor: hex(0xC9A66B), shorts: true, accent: hex(0x5A4630))
        case .staff(.maintenance):
            return Look(shirt: hex(0xE8E2D4), pants: hex(0x3F72B8), skin: skins[4], hair: hex(0x1C1514), hairStyle: .short,
                        hat: .cap, hatColor: hex(0x3F72B8), overalls: true)
        }
    }

    static func make(_ kind: PersonKind, pose: PersonPose, frame: Int, baby _: Bool = false) -> SpriteImage {
        let lk = look(kind)
        let f = max(0, frame) % max(1, SpriteKey.frameCount(pose))
        let isStaff: Bool
        let role: StaffRole?
        if case let .staff(r) = kind { isStaff = true; role = r } else { isStaff = false; role = nil }
        let size = CGSize(width: 24, height: 25)
        let origin = P(11, 5)
        return Bake.character(size: size, origin: origin, rim: 0.55, shadowScale: 0.7, contact: { c in
            Bake.contactShadow(c, at: P(pose == .sit ? 1.5 : 0.2, 0), rx: 3.4 * lk.scale, ry: 1.1, opacity: 0.38)
        }) { c in
            c.ctx.scaleBy(x: lk.scale, y: lk.scale)
            draw(c, lk, pose: pose, frame: f, staff: isStaff, role: role)
        }
    }

    static func shade(_ col: RGBA) -> Pal { Pal(col.lighter(0.32), col, col.darker(0.32)) }

    static func draw(_ c: Canvas, _ lk: Look, pose: PersonPose, frame: Int, staff: Bool, role: StaffRole?) {
        let isKid = lk.scale < 0.9
        let headR: CGFloat = isKid ? 3.3 : 2.85
        var bob: CGFloat = 0
        var legA: [CGFloat] = [0, 0]   // far, near
        var armA: [CGFloat] = [0.08, -0.08]
        if pose == .walk {
            let p = CGFloat(frame) / CGFloat(SpriteKey.walkFrames) * .pi * 2 + .pi / 4
            legA = [0.5 * sin(p), -0.5 * sin(p)]
            armA = [-0.55 * sin(p), 0.55 * sin(p)]
            bob = 0.45 * abs(cos(p))
        }
        let sitting = pose == .sit
        let hipY: CGFloat = sitting ? 4.4 : 5.2 + bob
        let shoulderY = hipY + 5.0
        let pantsP = shade(lk.pants)
        let shirtP = shade(lk.shirt)
        let skinP = Pal(lk.skin.0.lighter(0.15), lk.skin.0, lk.skin.1)
        let shoe = hex(0x3A2E2A)

        func leg(_ hip: CGPoint, _ a: CGFloat, near: Bool) {
            let pal = near ? pantsP : pantsP.darker(0.2)
            if sitting {
                let knee = hip + P(3.4, 0.2)
                let foot = knee + P(0.4, -3.9)
                let path = Shape.tube([hip, knee, foot], 2.4, 1.9)
                c.shade(path, pal, highlight: 0.3, shadow: 0.3)
                if lk.shorts { c.clipped(path) { c.fill(Shape.poly([knee + P(-0.6, 3), knee + P(4, 3), foot + P(3, -2), foot + P(-3, -2)]), skinP.mid) } }
                c.shade(Shape.ellipse(foot + P(0.7, -0.2), 1.4, 0.75), Pal.from(shoe), highlight: 0.3, shadow: 0.2)
                if near { c.hairline(path, alpha: 0.5, width: 0.3) }
                return
            }
            let L = hipY - 0.6
            let foot = hip + P(sin(a) * L, -cos(a) * L) + P(0, max(0, a) * 0.8)
            let path = Shape.limb(hip, foot, 2.3, 1.8)
            c.shade(path, pal, highlight: 0.3, shadow: 0.3, lightDir: P(1, 0.2))
            if lk.shorts {
                c.clipped(path) {
                    c.fill(Shape.circle(foot, L * 0.55), near ? skinP.mid : skinP.dark)
                }
            }
            c.shade(Shape.ellipse(foot + P(0.55, -0.1), 1.35, 0.72), Pal.from(shoe), highlight: 0.35, shadow: 0.2)
            if near { c.hairline(path, alpha: 0.45, width: 0.3) }
        }

        func arm(_ sh: CGPoint, _ a: CGFloat, near: Bool, hand override: CGPoint? = nil) -> CGPoint {
            let L: CGFloat = 4.2
            let hand = override ?? (sh + P(sin(a) * L, -cos(a) * L))
            let pal = near ? shirtP : shirtP.darker(0.2)
            let sleeve = Shape.limb(sh, sh.lerp(hand, 0.55), 1.9, 1.7)
            let forearm = Shape.limb(sh.lerp(hand, 0.45), hand, 1.4, 1.3)
            c.shade(forearm, near ? skinP : skinP.darker(0.12), highlight: 0.3, shadow: 0.3)
            c.shade(sleeve, staff && role == .maintenance ? Pal.from(lk.shirt.darker(near ? 0 : 0.15)) : pal, highlight: 0.3, shadow: 0.3)
            c.fill(Shape.circle(hand, 0.85), near ? skinP.mid : skinP.dark)
            return hand
        }

        // far side
        leg(P(-0.6, hipY), legA[0], near: false)
        let farShoulder = P(-0.9, shoulderY - 0.4)
        _ = arm(farShoulder, armA[0], near: false)
        // backpack / satchel
        if let acc = lk.accent {
            let pack = Shape.roundRect(CGRect(x: -3.6, y: hipY + 1.2, width: 2.6, height: 3.6), 1)
            c.shade(pack, Pal.from(acc), highlight: 0.4, shadow: 0.3)
        }
        leg(P(0.5, hipY), legA[1], near: true)

        // torso
        let torso = Shape.blob([P(-2.2, hipY - 0.3), P(-2.6, hipY + 2.4), P(-2.0, shoulderY + 0.2), P(0, shoulderY + 0.9),
                                P(2.0, shoulderY + 0.2), P(2.6, hipY + 2.4), P(2.2, hipY - 0.3), P(0, hipY - 0.8)], tension: 0.9)
        c.shade(torso, shirtP, highlight: 0.45, shadow: 0.4)
        if lk.overalls {
            c.clipped(torso) {
                c.shade(Shape.roundRect(CGRect(x: -2.8, y: hipY - 1, width: 5.6, height: 3.6), 0.6), pantsP, highlight: 0.3, shadow: 0.3)
                c.shade(Shape.roundRect(CGRect(x: -0.6, y: hipY + 2, width: 2.8, height: 2.6), 0.5), pantsP, highlight: 0.3, shadow: 0.2)
                c.stroke(Shape.curve([P(-1.6, hipY + 2.4), P(-1.2, shoulderY + 0.4)]), pantsP.mid, 0.7)
                c.fill(Shape.circle(P(1.6, hipY + 4), 0.3), hex(0xF2C14E))
            }
        } else if staff && role == .keeper {
            c.clipped(torso) {
                c.stroke(Shape.curve([P(-1.8, shoulderY), P(1.6, hipY)]), hex(0x5A4630), 0.8)   // satchel strap
                c.shade(Shape.ellipse(P(1.4, shoulderY - 1.6), 0.8, 0.7), Pal(0xFBE9A8, 0xF2C14E, 0xB88A22), highlight: 0.5, shadow: 0.2) // badge
            }
        } else {
            c.clipped(torso) { c.blob(P(0.6, shoulderY), 2.2, 0.8, shirtP.light.alpha(0.4)) }  // collar light
        }
        if staff && role == .keeper {
            // satchel on the hip
            c.shade(Shape.roundRect(CGRect(x: 0.8, y: hipY - 0.4, width: 2.4, height: 2.0), 0.5), Pal(0x8A6A4C, 0x5A4630, 0x3A2C1E), highlight: 0.3, shadow: 0.3)
        }

        // head
        let hc = P(0.4, shoulderY + headR * 0.86 + 0.2)
        func headAndHair() {
            // hair behind the head
            switch lk.hairStyle {
            case .long:
                c.shade(Shape.blob([hc + P(-3.2, 1.6), hc + P(-3.6, -3.4), hc + P(-1, -4.2), hc + P(0.4, -1.6), hc + P(0.6, 2.8)], tension: 1),
                        shade(lk.hair), highlight: 0.4, shadow: 0.3)
            case .ponytail:
                c.shade(Shape.tube([hc + P(-2.2, 1.6), hc + P(-4.2, 1.0), hc + P(-4.6, -1.8)], 2.0, 1.2), shade(lk.hair), highlight: 0.4, shadow: 0.3)
            case .bun:
                c.shade(Shape.circle(hc + P(-1.6, headR + 0.4), 1.45), shade(lk.hair), highlight: 0.5, shadow: 0.3)
            default: break
            }
            let head = Shape.circle(hc, headR)
            c.shade(head, skinP, highlight: 0.55, shadow: 0.35)
            // ear
            c.fill(Shape.ellipse(hc + P(-0.7, -0.1), 0.6, 0.75), skinP.dark.alpha(0.8))
            // hair cap
            let hairP = shade(lk.hair)
            let capPts: [CGPoint]
            switch lk.hairStyle {
            case .curly:
                var pts: [CGPoint] = []
                for i in 0..<11 {
                    let a = CGFloat.pi * (0.0 + CGFloat(i) / 10 * 1.15) - 0.1
                    let r = headR + (i % 2 == 0 ? 0.75 : 0.35)
                    pts.append(hc + P(cos(a) * r * 0.98, sin(a) * r))
                }
                pts.append(hc + P(-headR - 0.2, -1.4))
                pts.append(hc + P(-0.6, 0.6))
                pts.append(hc + P(1.6, 1.2))
                capPts = pts
            case .grey, .short:
                capPts = [hc + P(2.6, 1.5), hc + P(1.8, headR + 0.45), hc + P(-1.4, headR + 0.4), hc + P(-headR - 0.25, 0.6),
                          hc + P(-headR + 0.1, -1.2), hc + P(-1.0, 0.4), hc + P(1.2, 1.0)]
            case .long, .ponytail, .bun:
                capPts = [hc + P(2.7, 1.2), hc + P(1.8, headR + 0.4), hc + P(-1.4, headR + 0.45), hc + P(-headR - 0.3, 0.4),
                          hc + P(-headR - 0.1, -1.6), hc + P(-0.9, 0.2), hc + P(1.4, 1.6)]
            }
            let cap = Shape.blob(capPts, tension: 0.9)
            c.shade(cap, hairP, highlight: 0.5, shadow: 0.3)
            c.hairline(cap, alpha: 0.4, width: 0.25)
            // face
            AnimalArt.eye(c, hc + P(1.45, 0.15), 0.42, closed: false)
            c.blob(hc + P(1.6, -1.0), 0.75, 0.45, hex(0xF0907A, 0.45))
            c.stroke(Shape.curve([hc + P(1.9, -1.35), hc + P(2.3, -1.5), hc + P(2.6, -1.25)]), skinP.dark.darker(0.3).alpha(0.6), 0.22)
            // hats
            switch lk.hat {
            case .none: break
            case .sunHat, .brim:
                let brimW: CGFloat = lk.hat == .brim ? 4.6 : 4.3
                let crown = Shape.blob([hc + P(-2.4, headR - 0.6), hc + P(-1.8, headR + 1.7), hc + P(1.8, headR + 1.8), hc + P(2.5, headR - 0.5)], tension: 0.9)
                let brim = Shape.ellipse(hc + P(0.2, headR - 0.5), brimW, 1.0, rotation: -0.06)
                let hp = Pal.from(lk.hatColor, spread: 0.7)
                c.shade(brim, hp, highlight: 0.4, shadow: 0.35)
                c.shade(crown, hp, highlight: 0.5, shadow: 0.3)
                c.clipped(crown) {
                    c.fill(Shape.poly([hc + P(-3, headR - 0.2), hc + P(3, headR - 0.2), hc + P(3, headR + 0.4), hc + P(-3, headR + 0.4)]),
                           lk.hat == .brim ? hex(0x5A4630) : hex(0xE2685E))
                }
                c.hairline(brim, alpha: 0.4, width: 0.25)
            case .cap, .kidCap:
                let hp = Pal.from(lk.hatColor, spread: 0.6)
                let crown = Shape.blob([hc + P(-2.6, headR - 0.9), hc + P(-1.8, headR + 1.0), hc + P(1.4, headR + 1.1), hc + P(2.4, headR - 0.6)], tension: 0.9)
                c.shade(crown, hp, highlight: 0.5, shadow: 0.3)
                let bill = Shape.blob([hc + P(1.6, headR - 0.4), hc + P(4.4, headR - 0.9), hc + P(4.2, headR - 1.4), hc + P(1.6, headR - 1.1)], tension: 0.5)
                c.shade(bill, hp.darker(0.1), highlight: 0.3, shadow: 0.2)
                c.hairline(bill, alpha: 0.4, width: 0.25)
            }
        }
        headAndHair()

        // near arm (and props for the work pose)
        let nearShoulder = P(0.6, shoulderY - 0.5)
        if pose == .work {
            if staff && role == .keeper {
                // carrying a feed bucket
                let hand = arm(nearShoulder, 0.5, near: true, hand: nearShoulder + P(2.8, -3.0))
                let bucket = Shape.poly([hand + P(-1.6, -0.6), hand + P(1.8, -0.6), hand + P(1.3, -3.6), hand + P(-1.1, -3.6)])
                c.shade(bucket, Pal(0xB8C2C8, 0x8A969E, 0x5E6A72), highlight: 0.5, shadow: 0.3)
                c.fill(Shape.ellipse(hand + P(0.1, -0.6), 1.7, 0.45), hex(0xC9A24A))
                c.stroke(Shape.curve([hand + P(-1.5, -0.6), hand + P(0.1, 0.9), hand + P(1.7, -0.6)]), hex(0x5E6A72), 0.3)
                c.hairline(bucket, alpha: 0.5, width: 0.25)
            } else if staff {
                // broom sweeping
                let hand = arm(nearShoulder, 0.6, near: true, hand: nearShoulder + P(2.4, -2.2))
                c.stroke(Shape.curve([hand + P(-1.6, 3.6), hand + P(1.8, -4.8)]), hex(0x8A6A4C), 0.6)
                let bristles = Shape.poly([hand + P(1.0, -4.4), hand + P(2.8, -5.0), hand + P(4.0, -7.0), hand + P(0.8, -6.8)])
                c.shade(bristles, Pal(0xF2D58E, 0xD9B060, 0xA67F35), highlight: 0.4, shadow: 0.3)
                c.hairline(bristles, alpha: 0.4, width: 0.25)
            } else {
                // a guest taking a photo
                let hand = arm(nearShoulder, 0, near: true, hand: hc + P(2.6, -0.8))
                let cam = Shape.roundRect(CGRect(x: hand.x - 0.2, y: hand.y - 0.4, width: 2.4, height: 1.7), 0.35)
                c.shade(cam, Pal(0x5A5F66, 0x3A3E44, 0x202326), highlight: 0.4, shadow: 0.2)
                c.fill(Shape.circle(P(hand.x + 1.4, hand.y + 0.45), 0.45), hex(0x9AD0E8))
            }
        } else if sitting {
            _ = arm(nearShoulder, 0.6, near: true, hand: P(3.2, hipY + 0.6))
        } else {
            _ = arm(nearShoulder, armA[1], near: true)
        }
        _ = isKid
    }
}
