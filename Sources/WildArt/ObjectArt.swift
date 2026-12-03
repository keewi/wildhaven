import CoreGraphics
import Foundation
import WildCore

/// Placed objects: scenery, animal facilities and guest buildings. All use the scenery look
/// (soft edges, no outline, blurred cast shadow down-left). Anchor = tile centre on the ground.
enum ObjectArt {
    static let foliage = Pal(0xC3DDA2, 0x82A96C, 0x466F3C)
    static let woodPal = Pal(0x94735A, 0x6B4E37, 0x5A412D)

    static func make(_ id: String) -> SpriteImage {
        switch id {
        case "acacia": return acacia()
        case "oak": return oak()
        case "pine": return pine()
        case "palm": return palm()
        case "bush": return bush()
        case "tallGrass": return tallGrass()
        case "boulder": return boulder()
        case "iceRock": return iceRock()
        case "flowerBed": return flowerBed()
        case "shelter": return shelter()
        case "rockCave": return rockCave()
        case "logToy": return logPile()
        case "ballToy": return ball()
        case "hayRack": return hayRack()
        case "meatTray": return meatTray()
        case "fishBucket": return fishBucket()
        case "waterTrough": return waterTrough()
        case "snackStand": return Buildings.snackStand()
        case "drinkStand": return Buildings.drinkStand()
        case "giftShop": return Buildings.giftShop()
        case "restroom": return Buildings.restroom()
        case "bench": return bench(rotation: 0)
        case "trashCan": return trashCan()
        case "entranceGate": return Buildings.entrance()
        default: return boulder()
        }
    }

    // MARK: - Foliage

    struct Puff { var c: CGPoint; var r: CGFloat }

    /// Paint a leafy mass made of overlapping puffs, each shaded from the top-right.
    static func foliageMass(_ c: Canvas, _ puffs: [Puff], _ pal: Pal, seed: String, dabs: Int = 40, squash: CGFloat = 1) {
        var rng = RNG(seed)
        let all = Shape.union(puffs.map { Shape.ellipse($0.c, $0.r, $0.r * squash) })
        // dark base so gaps between puffs read as depth
        c.fill(all, pal.dark)
        let sorted = puffs.sorted { ($0.c.y - $0.c.x * 0.3) > ($1.c.y - $1.c.x * 0.3) }  // back (top-left) first
        for p in sorted {
            let path = Shape.ellipse(p.c, p.r, p.r * squash)
            c.clipped(path) {
                c.linear([pal.dark, pal.mid, pal.light],
                         from: p.c - P(p.r * 0.8, p.r * 0.9 * squash), to: p.c + P(p.r * 0.7, p.r * 0.8 * squash),
                         locations: [0, 0.55, 1])
                c.blob(p.c + P(p.r * 0.32, p.r * 0.35 * squash), p.r * 0.6, p.r * 0.5 * squash, pal.light.lighter(0.25).alpha(0.6))
            }
            c.innerShadow(path, pal.dark.darker(0.3).alpha(0.3), offset: P(p.r * 0.25, p.r * 0.3), blur: p.r * 0.4)
        }
        // unify the mass: one big soft light/shadow pass over all puffs
        let mb = all.boundingBoxOfPath
        c.clipped(all) {
            c.linear([pal.dark.darker(0.2).alpha(0.45), pal.dark.alpha(0), pal.light.alpha(0), pal.light.lighter(0.3).alpha(0.3)],
                     from: P(mb.minX + mb.width * 0.15, mb.minY), to: P(mb.maxX - mb.width * 0.15, mb.maxY), locations: [0, 0.4, 0.6, 1])
        }
        // leaf dabs: light on the sunny side, dark on the shadow side
        let bb = all.boundingBoxOfPath
        c.clipped(all) {
            for _ in 0..<dabs {
                let p = P(rng.range(bb.minX, bb.maxX), rng.range(bb.minY, bb.maxY))
                let rel = ((p.x - bb.midX) / bb.width * 0.8 + (p.y - bb.midY) / bb.height)
                let col = rel > 0.05 ? pal.light.lighter(0.35).alpha(0.55) : pal.dark.darker(0.15).alpha(0.4)
                c.blob(p, rng.range(1.0, 2.4), rng.range(0.7, 1.4), col, rotation: rng.range(-0.6, 0.6))
            }
        }
    }

    static func trunk(_ c: Canvas, _ pts: [CGPoint], _ w0: CGFloat, _ w1: CGFloat, pal: Pal = woodPal) {
        let path = Shape.tube(pts, w0, w1)
        c.shade(path, Pal(pal.light.lighter(0.1), pal.light.mix(pal.mid, 0.5), pal.dark), highlight: 0.4, shadow: 0.4, lightDir: P(1, 0.15))
        // bark streaks
        c.clipped(path) {
            for i in 0..<3 {
                let dx = CGFloat(i - 1) * w0 * 0.22
                c.stroke(Shape.curve(pts.map { $0 + P(dx, 0) }), pal.dark.alpha(0.3), 0.25)
            }
        }
    }

    static func groundShadow(_ c: Canvas, _ center: CGPoint, _ rx: CGFloat, _ ry: CGFloat, opacity: CGFloat = 0.28) {
        Bake.castShadow(c, Shape.ellipse(center, rx, ry), opacity: opacity, blur: max(1.2, ry * 0.5))
    }

    // MARK: - Trees

    static func acacia() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 64, height: 52), origin: P(32, 10), soften: 0.55, shadow: { c in
            groundShadow(c, P(-10, -3), 22, 6.5)
            groundShadow(c, P(-1, -0.5), 3.5, 1.4, opacity: 0.35)
        }) { c in
            trunk(c, [P(0, 0), P(0.5, 8), P(-1, 16), P(-5, 24)], 3.2, 1.6)
            trunk(c, [P(0, 7), P(3, 15), P(7, 22), P(9, 26)], 2.2, 1.3)
            trunk(c, [P(-1, 15), P(-0.5, 21), P(1, 27)], 1.6, 1.0)
            let canopy: [Puff] = [
                Puff(c: P(-14, 29), r: 7), Puff(c: P(-6, 31.5), r: 8), Puff(c: P(4, 31.5), r: 8.2),
                Puff(c: P(13, 29.5), r: 7.5), Puff(c: P(20, 28), r: 5.2), Puff(c: P(-20, 27.5), r: 4.6),
                Puff(c: P(-2, 34.5), r: 6.5), Puff(c: P(9, 33.5), r: 6),
            ]
            foliageMass(c, canopy, Pal(0xC9DE9C, 0x8BAA5E, 0x4F6E35), seed: "acacia", dabs: 70, squash: 0.48)
        }
    }

    static func oak() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 50, height: 64), origin: P(25, 9), soften: 0.6, shadow: { c in
            groundShadow(c, P(-9, -3), 16, 6)
        }) { c in
            trunk(c, [P(0, 0), P(0.4, 8), P(-0.4, 16)], 4.2, 2.6)
            trunk(c, [P(0, 9), P(4, 14), P(6, 18)], 1.8, 1.2)
            let puffs: [Puff] = [
                Puff(c: P(-9, 22), r: 8.5), Puff(c: P(8, 22), r: 9), Puff(c: P(0, 21), r: 8),
                Puff(c: P(-11, 31), r: 8), Puff(c: P(10, 31), r: 8.5), Puff(c: P(-2, 32), r: 10),
                Puff(c: P(-5, 40), r: 7.5), Puff(c: P(5, 40.5), r: 7.5), Puff(c: P(0, 45), r: 5.5),
            ]
            foliageMass(c, puffs, foliage, seed: "oak", dabs: 90)
        }
    }

    static func pine() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 38, height: 62), origin: P(19, 8), soften: 0.55, shadow: { c in
            groundShadow(c, P(-8, -3), 12, 4.8)
        }) { c in
            trunk(c, [P(0, 0), P(0, 8)], 3, 2.4)
            let pal = Pal(0xA9CB93, 0x5E8C5A, 0x2F5233)
            var rng = RNG("pine")
            let tiers: [(y: CGFloat, w: CGFloat, h: CGFloat)] = [(5, 14, 17), (16, 11.5, 15), (26, 9, 14), (36, 6.5, 12)]
            for (i, t) in tiers.enumerated() {
                // Soft, slightly scalloped tier
                var pts: [CGPoint] = [P(0, t.y + t.h)]
                let n = 7
                for k in 0...n {
                    let u = CGFloat(k) / CGFloat(n)
                    let x = t.w - u * t.w * 2
                    let y = t.y + (k % 2 == 0 ? 0 : 1.4) + sin(u * .pi) * -1.0 + rng.range(-0.3, 0.3)
                    pts.append(P(x, y))
                }
                let path = Shape.blob(pts, tension: 0.55)
                c.shade(path, pal, highlight: 0.55, shadow: 0.5, lightDir: P(0.85, 0.5))
                c.clipped(path) {
                    for _ in 0..<14 {
                        let p = P(rng.range(-t.w, t.w), rng.range(t.y, t.y + t.h * 0.7))
                        let col = p.x > 0 ? pal.light.lighter(0.3).alpha(0.5) : pal.dark.darker(0.2).alpha(0.4)
                        c.blob(p, rng.range(0.8, 1.5), rng.range(0.5, 0.9), col, rotation: p.x > 0 ? -0.5 : 0.5)
                    }
                    if i < tiers.count - 1 {
                        c.blob(P(0, t.y + t.h), t.w * 0.9, 2.4, pal.dark.darker(0.3).alpha(0.4))
                    }
                }
            }
        }
    }

    static func palm() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 54, height: 62), origin: P(24, 8), soften: 0.5, shadow: { c in
            groundShadow(c, P(-9, -3), 15, 5)
        }) { c in
            let spine = [P(0, 0), P(1.5, 12), P(4.5, 25), P(7, 38)]
            let path = Shape.tube(spine, 3.4, 2.2)
            c.shade(path, Pal(0xC8A984, 0x9A7B58, 0x6B5038), highlight: 0.45, shadow: 0.4, lightDir: P(1, 0.2))
            // trunk rings
            let s = Shape.sampleCurve(spine, 24)
            c.clipped(path) {
                for i in stride(from: 1, to: s.count - 1, by: 2) {
                    let p = s[i]
                    c.stroke(Shape.curve([p + P(-2.2, -0.5), p + P(0, 0.2), p + P(2.2, -0.5)]), hex(0x5A412D, 0.45), 0.35)
                }
            }
            let top = P(7, 38)
            let pal = Pal(0xC6DE98, 0x76A55A, 0x3E6A35)
            // fronds: back ones darker first
            let fronds: [(CGFloat, CGFloat, Bool)] = [(2.6, 16, true), (0.5, 14, true), (2.0, 13, true), (-0.2, 15, false),
                                                       (3.3, 15, false), (1.2, 12, false), (-0.8, 13, false), (4.0, 12.5, false)]
            for (ang, len, back) in fronds {
                let dir = P(cos(ang), sin(ang))
                let mid = top + dir * (len * 0.55) + P(0, 2.5)
                let tip = top + dir * len + P(0, -4.5)
                let frond = Shape.tube([top, mid, tip], 3.6, 0.6)
                let fp = back ? pal.darker(0.18) : pal
                c.shade(frond, fp, highlight: 0.45, shadow: 0.35, lightDir: P(0.5, 1))
                c.stroke(Shape.curve([top, mid, tip]), fp.dark.darker(0.2).alpha(0.55), 0.3)
                // leaflet notches
                let pts = Shape.sampleCurve([top, mid, tip], 12)
                for i in stride(from: 2, to: pts.count - 1, by: 2) {
                    let p = pts[i]
                    c.stroke(Shape.curve([p, p + P(-dir.y * 1.5, dir.x * 1.5) + P(0, -1.6)]), fp.mid.alpha(0.8), 0.45)
                }
            }
            c.shade(Shape.circle(top + P(0.5, -0.8), 1.9), Pal(0x9A7B58, 0x6B5038, 0x4A3526), highlight: 0.4, shadow: 0.3)
        }
    }

    static func bush() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 28, height: 22), origin: P(14, 6), soften: 0.55, shadow: { c in
            groundShadow(c, P(-3.5, -1.2), 10, 3.2)
        }) { c in
            let puffs: [Puff] = [
                Puff(c: P(-5, 4.5), r: 4.8), Puff(c: P(5, 4.5), r: 5), Puff(c: P(0, 4), r: 5),
                Puff(c: P(-2.5, 9), r: 5), Puff(c: P(3.5, 9.5), r: 4.6), Puff(c: P(0.5, 12.5), r: 3.4),
            ]
            foliageMass(c, puffs, Pal(0xBFDA9C, 0x77A262, 0x3F6838), seed: "bush", dabs: 34)
            // a few tiny blossoms
            for p in [P(-4, 8), P(4, 11), P(1.5, 5.5), P(-1, 12)] {
                c.fill(Shape.circle(p, 0.65), hex(0xF4E3EA))
                c.fill(Shape.circle(p + P(0.1, 0.1), 0.25), hex(0xE8B64C))
            }
        }
    }

    static func tallGrass() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 28, height: 24), origin: P(14, 6), soften: 0.4, shadow: { c in
            groundShadow(c, P(-3, -1), 10, 3, opacity: 0.22)
        }) { c in
            var rng = RNG("tallGrass")
            let pal = Pal(0xE9E2A0, 0xBFB868, 0x7C8A44)
            // three clumps, back to front
            for (cx, cy, n) in [(-5.0, 2.0, 11), (5.0, 2.5, 11), (0.0, -1.0, 14)] as [(CGFloat, CGFloat, Int)] {
                for i in 0..<n {
                    let u = CGFloat(i) / CGFloat(n - 1) - 0.5
                    let base = P(cx + u * 6, cy + rng.range(-0.5, 0.5))
                    let h = rng.range(9, 15) * (1 - abs(u) * 0.6)
                    let lean = u * 7 + rng.range(-1.5, 1.5)
                    let tip = base + P(lean, h)
                    let blade = Shape.tube([base, base + P(lean * 0.3, h * 0.55), tip], 1.3, 0.2)
                    let t = rng.unit()
                    let col = Pal(pal.light.mix(pal.mid, t * 0.5), pal.mid.mix(pal.dark, t * 0.4), pal.dark)
                    c.shade(blade, col, highlight: 0.3, shadow: 0.2, lightDir: P(1, 0.3))
                    if rng.unit() < 0.35 {
                        c.fill(Shape.ellipse(tip + P(0, -0.6), 0.6, 1.4, rotation: -lean * 0.06), hex(0xD9B970))
                    }
                }
            }
        }
    }

    static func rockShape(_ center: CGPoint, _ rx: CGFloat, _ ry: CGFloat, seed: String, n: Int = 9) -> CGPath {
        var rng = RNG(seed)
        var pts: [CGPoint] = []
        for i in 0..<n {
            let a = CGFloat(i) / CGFloat(n) * .pi * 2
            var k = rng.range(0.85, 1.08)
            if sin(a) < -0.3 { k = 1 }   // flat-ish bottom
            pts.append(center + P(cos(a) * rx * k, max(sin(a), -0.55) * ry * k))
        }
        return Shape.blob(pts, tension: 0.8)
    }

    static func boulder() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 32, height: 26), origin: P(16, 7), soften: 0.5, shadow: { c in
            groundShadow(c, P(-4.5, -1.5), 11, 3.6, opacity: 0.32)
        }) { c in
            let pal = Pal(0xD9D3C8, 0xA8A094, 0x6E675D)
            let small = rockShape(P(7, 2.5), 4.5, 3.6, seed: "b2")
            let big = rockShape(P(-1.5, 6.5), 10, 8, seed: "b1")
            c.shade(big, pal, highlight: 0.6, shadow: 0.55)
            c.clipped(big) {
                c.blob(P(-5, 3), 4, 2, hex(0x8FA07A, 0.35))   // moss hint
                c.stroke(Shape.curve([P(-2, 12), P(0, 8), P(-1, 4)]), pal.dark.alpha(0.4), 0.35)
            }
            c.shade(small, pal.lighter(0.05), highlight: 0.55, shadow: 0.5)
        }
    }

    static func iceRock() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 34, height: 30), origin: P(17, 7), soften: 0.45, shadow: { c in
            groundShadow(c, P(-4.5, -1.5), 12, 3.8, opacity: 0.22)
        }) { c in
            let pal = Pal(0xF4FBFF, 0xBCDCEB, 0x7FA9C2)
            // faceted ice: a few angular slabs with soft shading
            let slabs: [[CGPoint]] = [
                [P(-12, 0), P(-11, 9), P(-6, 14), P(-2, 8), P(-3, -1)],
                [P(-4, -1), P(-3, 11), P(1, 20), P(6, 13), P(7, 0)],
                [P(5, -0.5), P(6, 9), P(11, 11), P(13, 2)],
            ]
            for (i, s) in slabs.enumerated() {
                let path = Shape.blob(s, tension: 0.35)
                c.shade(path, i == 1 ? pal : pal.darker(0.04), highlight: 0.7, shadow: 0.45)
                c.clipped(path) {
                    let a = s[1], b = s[2]
                    c.blurStroke(Shape.curve([a + P(1, -1), b + P(0.5, -2)]), hex(0xFFFFFF, 0.8), width: 0.8, blur: 0.3)
                }
            }
            c.blob(P(1, 15), 1.5, 1.5, hex(0xFFFFFF, 0.9))
            // snow cap
            c.shade(Shape.blob([P(-2.5, 12), P(1, 20.5), P(4.5, 15), P(1, 14.5)], tension: 0.6), Pal(0xFFFFFF, 0xF4F8FB, 0xD8E4EC), highlight: 0.3, shadow: 0.2)
        }
    }

    static func flowerBed() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 44, height: 26), origin: P(22, 11), soften: 0.4, shadow: { c in
            groundShadow(c, P(-2, -1.5), 18, 7, opacity: 0.2)
        }) { c in
            // stone/wood rim and soil (iso oval)
            let rim = Shape.ellipse(P(0, 0), 18, 8.5)
            c.shade(rim, Pal(0xC4A27E, 0x977254, 0x6B4E37), highlight: 0.3, shadow: 0.4)
            let soil = Shape.ellipse(P(0, 0.6), 16.4, 7.3)
            c.shade(soil, Pal(0x8A6A4C, 0x6B4E37, 0x4E3727), highlight: 0.2, shadow: 0.5, lightDir: P(-0.6, -0.8))
            var rng = RNG("flowers")
            let colors: [RGBA] = [hex(0xE85F6B), hex(0xF2B43C), hex(0xF5F0E8), hex(0xB07CCB), hex(0xF08A5D)]
            var flowers: [CGPoint] = []
            for _ in 0..<34 {
                let x = rng.range(-1, 1), y = rng.range(-1, 1)
                if x * x + y * y < 0.82 { flowers.append(P(x * 15, y * 6 + 0.8)) }
            }
            flowers.sort { $0.y > $1.y }
            for p in flowers {
                c.blob(p + P(-0.3, 0.6), 2.0, 1.4, hex(0x5C8A48, 0.95))
                c.blob(p + P(0.4, 1.0), 1.2, 0.8, hex(0x9CC67A, 0.7))
            }
            for p in flowers {
                let col = colors[rng.int(colors.count)]
                let q = p + P(0, 1.6)
                c.fill(Shape.circle(q, 1.05), col.darker(0.18))
                c.fill(Shape.circle(q + P(0.2, 0.2), 0.8), col)
                c.fill(Shape.circle(q + P(0.3, 0.3), 0.3), hex(0xFFF6D8, 0.9))
            }
        }
    }

    // MARK: - Animal facilities

    static func shelter() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 64, height: 58), origin: P(32, 16), soften: 0.5, shadow: { c in
            Bake.castShadow(c, Shape.diamond(P(-6, -3.5), 26, 13), opacity: 0.3, blur: 2)
        }) { c in
            let box = IsoBox(c: .zero, a: 21, b: 10.5, h: 14)
            box.walls(c, pal: Pal(0xB08A68, 0x8A6A4C, 0x5E4530))
            // horizontal plank lines
            for i in 1..<4 {
                let v = CGFloat(i) / 4
                c.stroke(Shape.curve([box.left(0, v), box.left(1, v)]), hex(0x4A3526, 0.35), 0.35)
                c.stroke(Shape.curve([box.right(0, v), box.right(1, v)]), hex(0x4A3526, 0.3), 0.35)
            }
            // big open doorway on the lit face
            let door = Shape.blob([box.right(0.28, 0), box.right(0.72, 0), box.right(0.72, 0.62), box.right(0.5, 0.78), box.right(0.28, 0.62)], tension: 0.5)
            c.shade(door, Pal(0x4A3628, 0x2E211A, 0x1C140F), highlight: 0, shadow: 0.5, lightDir: P(-1, -0.5))
            c.blob(box.right(0.5, 0.05), 4, 1.2, hex(0xC9A26A, 0.5))  // straw inside
            // thatch roof
            box.hipRoof(c, rise: 15, overhang: 4, pal: Pal(0xF0D58E, 0xCFA95A, 0x8E6E33), thatch: true)
        }
    }

    static func rockCave() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 64, height: 50), origin: P(32, 15), soften: 0.55, shadow: { c in
            Bake.castShadow(c, Shape.ellipse(P(-7, -3), 26, 10), opacity: 0.32, blur: 2.2)
        }) { c in
            let pal = Pal(0xD4CCBE, 0x9F978A, 0x655E55)
            let back = rockShape(P(-4, 14), 20, 15, seed: "cave-back", n: 11)
            c.shade(back, pal.darker(0.05), highlight: 0.55, shadow: 0.55)
            let right = rockShape(P(13, 8), 12, 10, seed: "cave-r")
            let left = rockShape(P(-17, 6), 10, 8, seed: "cave-l")
            // opening
            let mouth = Shape.blob([P(-7, 0), P(5, 0), P(5.5, 9), P(-0.5, 15.5), P(-7.5, 9)], tension: 0.7)
            c.shade(mouth, Pal(0x3E352E, 0x231C17, 0x140F0C), highlight: 0, shadow: 0.6, lightDir: P(-1, -0.4))
            c.blob(P(-1, 1.5), 6, 2, hex(0x5C5046, 0.6))
            c.shade(left, pal, highlight: 0.55, shadow: 0.5)
            c.shade(right, pal.lighter(0.04), highlight: 0.6, shadow: 0.5)
            c.clipped(back) {
                c.blob(P(-12, 22), 7, 3, hex(0x8FA07A, 0.4))
                c.blob(P(4, 26), 5, 2, hex(0x8FA07A, 0.35))
            }
            // tufts of grass at the base
            for p in [P(-24, 0), P(22, 1), P(-9, -1)] {
                for k in 0..<4 {
                    let tip = p + P(CGFloat(k) * 0.8 - 1.2 + CGFloat(k) * 0.3, 3 + CGFloat(k % 2) * 1.2)
                    c.stroke(Shape.curve([p + P(CGFloat(k) * 0.6, 0), tip]), hex(0x6E9252), 0.6)
                }
            }
        }
    }

    static func logPile() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 38, height: 26), origin: P(19, 9), soften: 0.45, shadow: { c in
            groundShadow(c, P(-3, -2.5), 15, 4.5, opacity: 0.3)
        }) { c in
            // logs run along the iso axis (down-right); end grain visible on the left ends
            let dir = P(0.894, -0.447)
            func log(_ p: CGPoint, _ len: CGFloat, _ r: CGFloat) {
                let a = p - dir * (len / 2), b = p + dir * (len / 2)
                let body = Shape.limb(a, b, r * 2, r * 2)
                c.shade(body, Pal(0xA8865F, 0x7A5A3D, 0x523A27), highlight: 0.45, shadow: 0.5, lightDir: P(0.45, 1))
                c.clipped(body) {
                    c.stroke(Shape.curve([a + P(0, r * 0.3), b + P(0, r * 0.3)]), hex(0x4A3526, 0.35), 0.3)
                    c.stroke(Shape.curve([a + P(0, -r * 0.35), b + P(0, -r * 0.35)]), hex(0x4A3526, 0.3), 0.3)
                }
                let end = Shape.ellipse(a, r * 0.62, r * 0.95, rotation: 0.2)
                c.shade(end, Pal(0xF1D7A8, 0xD8B07A, 0xA9824F), highlight: 0.35, shadow: 0.3)
                c.stroke(Shape.ellipse(a, r * 0.35, r * 0.55, rotation: 0.2), hex(0x9C764A, 0.6), 0.25)
            }
            log(P(-1, 7), 22, 2.9)   // back row
            log(P(5, 4.5), 22, 2.9)
            log(P(-4, 2.5), 22, 3)   // front
            log(P(2, 9.5), 20, 2.7)  // top
        }
    }

    static func ball() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 24, height: 24), origin: P(12, 5), soften: 0.3, shadow: { c in
            groundShadow(c, P(-3.5, -0.8), 7.5, 2.4, opacity: 0.35)
        }) { c in
            let center = P(0, 7.6)
            let r: CGFloat = 7.4
            let sphere = Shape.circle(center, r)
            c.fill(sphere, hex(0xF4EFE4))
            c.clipped(sphere) {
                // coloured segments
                let cols: [RGBA] = [hex(0xE0584E), hex(0xF2C14E), hex(0x4F9DD1), hex(0x5BB07A)]
                for i in 0..<4 {
                    let a0 = CGFloat(i) * .pi / 2 + 0.3
                    let seg = CGMutablePath()
                    seg.move(to: center + P(-2, 3))
                    seg.addArc(center: center + P(-2, 3), radius: 20, startAngle: a0, endAngle: a0 + .pi / 4, clockwise: false)
                    seg.closeSubpath()
                    c.fill(seg, cols[i])
                }
                c.linear([hex(0x000000, 0.38), hex(0x000000, 0.0), hex(0xFFFFFF, 0.15)], from: center - P(r * 0.7, r * 0.8), to: center + P(r * 0.6, r * 0.7))
                c.blob(center + P(2.5, 3), 3, 2.2, hex(0xFFFFFF, 0.65))
            }
            c.innerShadow(sphere, hex(0x2A1C14, 0.35), offset: P(1.4, 1.6), blur: 1.6)
        }
    }

    // MARK: - Feeding (animal care)

    /// A box lying on the ground aligned with the tile axes: half-length `ax` along tile x (screen down-right),
    /// half-width `ay` along tile y (screen down-left), height `h`, base centred on `c`.
    struct IsoPrism {
        var c: CGPoint, ax: CGFloat, ay: CGFloat, h: CGFloat
        static let X = P(0.894, -0.447), Y = P(-0.894, -0.447)
        func p(_ sx: CGFloat, _ sy: CGFloat, _ z: CGFloat = 0) -> CGPoint { c + IsoPrism.X * (sx * ax) + IsoPrism.Y * (sy * ay) + P(0, z) }
        /// visible front-left face (+y side) and front-right face (+x end)
        var leftFace: CGPath { Shape.poly([p(-1, 1), p(1, 1), p(1, 1, h), p(-1, 1, h)]) }
        var rightFace: CGPath { Shape.poly([p(1, 1), p(1, -1), p(1, -1, h), p(1, 1, h)]) }
        func top(inset k: CGFloat = 0, z: CGFloat? = nil) -> CGPath {
            let zz = z ?? h
            let fx = 1 - k / ax, fy = 1 - k / ay
            return Shape.poly([p(-fx, -fy, zz), p(fx, -fy, zz), p(fx, fy, zz), p(-fx, fy, zz)])
        }
        var footprint: CGPath { Shape.poly([p(-1, -1), p(1, -1), p(1, 1), p(-1, 1)]) }

        func walls(_ cv: Canvas, _ pal: Pal) {
            cv.shade(leftFace, pal.darker(0.2), highlight: 0.15, shadow: 0.35, lightDir: P(0.3, 1))
            cv.shade(rightFace, pal, highlight: 0.4, shadow: 0.25, lightDir: P(0.6, 1))
        }
    }

    static func prismShadow(_ c: Canvas, _ b: IsoPrism, opacity: CGFloat = 0.3) {
        let s = P(-3.2, -2.0) * max(0.6, b.h / 6)
        let f = b.footprint
        Bake.castShadow(c, Shape.union([f, Shape.transformed(f, CGAffineTransform(translationX: s.x, y: s.y))]), opacity: opacity, blur: 1.3)
    }

    /// Wooden manger heaped with golden hay (elephants, zebras, giraffes).
    static func hayRack() -> SpriteImage {
        let box = IsoPrism(c: P(0, 0), ax: 11, ay: 5.5, h: 7)
        return Bake.scenery(size: CGSize(width: 40, height: 34), origin: P(20, 13), soften: 0.4, shadow: { c in
            prismShadow(c, box, opacity: 0.32)
        }) { c in
            let wood = Pal(0xB08860, 0x7E5C40, 0x553C28)
            let hay = Pal(0xFCE3A0, 0xE6B85C, 0xA87A30)
            var rng = RNG("hayRack")
            // legs peeking out under the box
            for (sx, sy) in [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0)] as [(CGFloat, CGFloat)] {
                let base = box.p(sx * 0.86, sy * 0.8)
                c.shade(Shape.limb(base, base + P(0, 2.2), 1.6, 1.6), wood.darker(0.2), highlight: 0.2, shadow: 0.3)
            }
            let raised = IsoPrism(c: P(0, 1.6), ax: box.ax, ay: box.ay, h: box.h - 1.6)
            // back wall of the open box (inside face), then the hay, then the front walls
            c.shade(raised.top(), wood.darker(0.35), highlight: 0.1, shadow: 0.3)
            // hay heap: one soft mound rising from the rim, fullest in the middle
            let heapC = raised.p(0, 0, raised.h)
            var outline: [CGPoint] = [raised.p(-1, 1, raised.h - 0.3), raised.p(1, 1, raised.h - 0.3), raised.p(1, -1, raised.h - 0.3)]
            for i in 0..<7 {
                let u = 1 - CGFloat(i) / 6 * 2
                let bump = (1 - u * u * 0.8) * 7.4 + rng.range(-0.6, 0.6)
                outline.append(raised.p(u * 0.95, -0.35, raised.h) + P(0, bump))
            }
            outline.append(raised.p(-1, -1, raised.h + 0.4))
            let heap = Shape.blob(outline, tension: 0.75)
            c.shade(heap, hay, highlight: 0.35, shadow: 0.35, lightDir: P(0.6, 1))
            c.clipped(heap) {
                c.blob(heapC + P(4, 5), 8, 3.2, hay.light.alpha(0.55))
                c.blob(heapC + P(-6, -1), 6, 3, hay.dark.alpha(0.35))
                for _ in 0..<110 {
                    let p = heapC + P(rng.range(-14, 14), rng.range(-6, 7))
                    let a = rng.range(-0.8, 0.8) + (rng.unit() < 0.5 ? 0 : .pi)
                    let l = rng.range(1.4, 3.2)
                    c.stroke(Shape.curve([p, p + P(cos(a) * l * 0.5, sin(a) * l * 0.3 + 0.2), p + P(cos(a) * l, sin(a) * l * 0.55)]),
                             (rng.unit() < 0.45 ? hay.dark.alpha(0.55) : hay.light.lighter(0.35).alpha(0.75)), 0.28)
                }
            }
            // straws poking out over the rim
            for _ in 0..<12 {
                let p = raised.p(rng.range(-0.9, 0.9), rng.range(-0.6, 1.0), raised.h + rng.range(0.5, 3.5))
                let a = rng.range(-2.6, 0.5)
                let l = rng.range(2, 3.6)
                c.stroke(Shape.curve([p, p + P(cos(a) * l, sin(a) * l)]), hay.mid.lighter(0.15), 0.32)
            }
            // front walls: boards with a lighter top rail
            raised.walls(c, wood)
            c.clipped(Shape.union([raised.leftFace, raised.rightFace])) {
                for k in 1..<3 {
                    let z = raised.h * CGFloat(k) / 3
                    c.stroke(Shape.curve([raised.p(-1, 1, z), raised.p(1, 1, z), raised.p(1, -1, z)]), wood.dark.alpha(0.5), 0.3)
                }
                // corner posts
                c.stroke(Shape.curve([raised.p(1, 1), raised.p(1, 1, raised.h)]), wood.light.alpha(0.5), 0.6)
            }
            c.stroke(Shape.curve([raised.p(-1, 1, raised.h), raised.p(1, 1, raised.h), raised.p(1, -1, raised.h)]), wood.light.lighter(0.25), 0.8)
            // a few strands hanging over the front edge
            for _ in 0..<5 {
                let p = raised.p(rng.range(-0.8, 0.9), 1, raised.h + 0.2)
                c.stroke(Shape.curve([p, p + P(rng.range(-0.6, 0.6), -1.2), p + P(rng.range(-1, 1), -rng.range(2, 3))]), hay.mid.alpha(0.9), 0.3)
            }
        }
    }

    /// Low stone feeding slab with a few red meat chunks (lions).
    static func meatTray() -> SpriteImage {
        let slab = IsoPrism(c: P(0, 0), ax: 10, ay: 6.5, h: 2.4)
        return Bake.scenery(size: CGSize(width: 36, height: 26), origin: P(18, 11), soften: 0.4, shadow: { c in
            prismShadow(c, slab, opacity: 0.3)
        }) { c in
            let stone = Pal(0xD9D1C4, 0xAEA699, 0x7E776C)
            slab.walls(c, stone)
            let top = slab.top()
            c.shade(top, Pal(stone.light.lighter(0.15), stone.light, stone.mid), highlight: 0.45, shadow: 0.2)
            c.clipped(top) {
                // soft stains where food has sat
                c.blob(slab.p(0.1, 0.1, slab.h), 7, 3, hex(0x9A6A5A, 0.18))
                var rng = RNG("meatTray")
                for _ in 0..<5 {
                    c.blob(slab.p(rng.range(-0.8, 0.8), rng.range(-0.8, 0.8), slab.h), rng.range(2, 4), rng.range(1, 1.8), stone.dark.alpha(0.18))
                }
            }
            c.stroke(Shape.curve([slab.p(-1, 1, slab.h), slab.p(1, 1, slab.h), slab.p(1, -1, slab.h)]), stone.light.lighter(0.4).alpha(0.8), 0.45)
            let meat = Pal(0xE98479, 0xC2413A, 0x7E2222)
            func chunk(_ p: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ rot: CGFloat, bone: Bool) {
                // contact shade on the slab
                c.blurFill(Shape.ellipse(p + P(-0.8, -0.9), rx * 0.95, ry * 0.6, rotation: rot), hex(0x3A1A14, 0.35), blur: 0.6)
                if bone {
                    let a = p + P(cos(rot), sin(rot)) * (rx * 0.9), b = a + P(cos(rot), sin(rot)) * 2.2
                    c.shade(Shape.limb(a, b, 1.1, 1.1), Pal(0xFFFCF2, 0xF0E6D0, 0xC8BBA0), highlight: 0.4, shadow: 0.3)
                    c.shade(Shape.ellipse(b, 1.1, 0.9), Pal(0xFFFCF2, 0xF0E6D0, 0xC8BBA0), highlight: 0.4, shadow: 0.3)
                }
                let body = Shape.blob([p + P(-rx, 0), p + P(-rx * 0.4, ry), p + P(rx * 0.6, ry * 0.9), p + P(rx, -ry * 0.1),
                                       p + P(rx * 0.3, -ry * 0.9), p + P(-rx * 0.6, -ry * 0.8)].map { $0.rotated(around: p, rot) }, tension: 0.9)
                c.shade(body, meat, highlight: 0.5, shadow: 0.4)
                c.clipped(body) {
                    // marbling + a glossy highlight
                    c.stroke(Shape.curve([p + P(-rx * 0.6, ry * 0.1), p + P(0, ry * 0.35), p + P(rx * 0.5, ry * 0.1)]), hex(0xF7D8CC, 0.7), 0.35)
                    c.blob(p + P(rx * 0.25, ry * 0.45), rx * 0.35, ry * 0.25, hex(0xFFFFFF, 0.45))
                }
            }
            let z = slab.h
            chunk(slab.p(-0.45, -0.2, z) + P(0, 1.6), 3.6, 2.2, 0.15, bone: true)
            chunk(slab.p(0.35, -0.35, z) + P(0, 1.5), 3.0, 1.9, -0.3, bone: false)
            chunk(slab.p(0.15, 0.45, z) + P(0, 1.6), 3.3, 2.0, 0.35, bone: false)
            chunk(slab.p(-0.55, 0.6, z) + P(0, 1.2), 2.2, 1.4, -0.1, bone: false)
        }
    }

    /// Sturdy galvanised tub brimming with silver fish (penguins).
    static func fishBucket() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 28, height: 28), origin: P(14, 8), soften: 0.35, shadow: { c in
            groundShadow(c, P(-3.4, -0.8), 9, 3.0, opacity: 0.34)
        }) { c in
            let metal = Pal(0xE4EAEE, 0xA7B3BB, 0x66737C)
            let rx0: CGFloat = 6.6, rx1: CGFloat = 8.2, hgt: CGFloat = 9
            let body = CGMutablePath()
            body.move(to: P(-rx0, 0))
            body.addLine(to: P(-rx1, hgt))
            body.addLine(to: P(rx1, hgt))
            body.addLine(to: P(rx0, 0))
            body.addArc(center: .zero, radius: 1, startAngle: 0, endAngle: .pi, clockwise: true,
                        transform: CGAffineTransform(scaleX: rx0, y: rx0 * 0.45))
            body.closeSubpath()
            c.shade(body, metal, highlight: 0.5, shadow: 0.4, lightDir: P(1, 0.1))
            c.clipped(body) {
                // ribs / bands
                for z: CGFloat in [2.2, 6.4] {
                    let r = rx0 + (rx1 - rx0) * z / hgt
                    // front half of each band only
                    func arc(_ zz: CGFloat) -> CGPath {
                        let a = CGMutablePath()
                        a.addArc(center: .zero, radius: 1, startAngle: .pi, endAngle: 2 * .pi, clockwise: false,
                                 transform: CGAffineTransform(translationX: 0, y: zz).scaledBy(x: r, y: r * 0.45))
                        return a
                    }
                    c.stroke(arc(z), metal.dark.alpha(0.45), 0.6)
                    c.stroke(arc(z + 0.45), metal.light.alpha(0.7), 0.35)
                }
                c.blob(P(3.5, 5), 2, 4, hex(0xFFFFFF, 0.4))
            }
            // rim
            let rim = Shape.ellipse(P(0, hgt), rx1, rx1 * 0.45)
            c.fill(rim, metal.dark)
            c.fill(Shape.ellipse(P(0, hgt + 0.1), rx1 - 0.6, (rx1 - 0.6) * 0.45), hex(0x5A6A74))
            // fish heaped above the rim
            var rng = RNG("fishBucket")
            let fishPal = Pal(0xFFFFFF, 0xD2DEE6, 0x7F96A6)
            // a heap of fish filling the tub
            c.shade(Shape.ellipse(P(0, hgt + 1.2), rx1 - 0.8, 3.0), Pal(0xE6EEF2, 0xA9BBC6, 0x5E7484), highlight: 0.4, shadow: 0.4)
            func fish(_ p: CGPoint, _ len: CGFloat, _ rot: CGFloat) {
                let d = P(cos(rot), sin(rot)), n = P(-sin(rot), cos(rot))
                let tail = Shape.poly([p - d * (len * 0.42), p - d * (len * 0.7) + n * (len * 0.2), p - d * (len * 0.62), p - d * (len * 0.7) - n * (len * 0.2)])
                c.shade(tail, fishPal.darker(0.1), highlight: 0.3, shadow: 0.2)
                let bodyF = Shape.ellipse(p, len * 0.48, len * 0.2, rotation: rot)
                c.shade(bodyF, fishPal, highlight: 0.6, shadow: 0.4, lightDir: P(0.4, 1))
                c.clipped(bodyF) {
                    c.blurStroke(Shape.curve([p - d * (len * 0.4) + n * (len * 0.06), p + d * (len * 0.38) + n * (len * 0.06)]), hex(0x6E8FA6, 0.5), width: 0.5, blur: 0.2)
                    c.blob(p + n * (len * 0.08), len * 0.3, len * 0.06, hex(0xFFFFFF, 0.7), rotation: rot)
                }
                c.fill(Shape.circle(p + d * (len * 0.33) + n * (len * 0.03), 0.28), hex(0x1C2228))
            }
            let fishes: [(CGPoint, CGFloat, CGFloat)] = [
                (P(-4.0, hgt + 1.0), 7.5, 0.3), (P(3.6, hgt + 0.9), 7.5, -0.25), (P(-0.6, hgt + 1.8), 8, 0.08),
                (P(4.4, hgt + 3.0), 7, 1.1), (P(-4.6, hgt + 3.2), 7, 2.4), (P(1.4, hgt + 3.6), 8, -0.3),
                (P(-1.8, hgt + 4.6), 7.5, 0.45), (P(0.4, hgt + 6.0), 7, 1.35),
            ]
            for f in fishes { fish(f.0 + P(rng.range(-0.3, 0.3), 0), f.1, f.2) }
            // wire handle
            let handle = CGMutablePath()
            handle.move(to: P(-rx1 + 0.3, hgt - 0.6))
            handle.addQuadCurve(to: P(rx1 - 0.3, hgt - 0.6), control: P(0, hgt - 5.5))
            c.stroke(handle, metal.dark, 0.55)
            c.fill(Shape.circle(P(-rx1 + 0.3, hgt - 0.6), 0.6), metal.mid)
            c.fill(Shape.circle(P(rx1 - 0.3, hgt - 0.6), 0.6), metal.mid)
        }
    }

    /// Long trough of clear blue water with a soft highlight.
    static func waterTrough() -> SpriteImage {
        let box = IsoPrism(c: P(0, 0), ax: 13, ay: 5, h: 5.2)
        return Bake.scenery(size: CGSize(width: 44, height: 28), origin: P(22, 12), soften: 0.4, shadow: { c in
            prismShadow(c, box, opacity: 0.3)
        }) { c in
            let stone = Pal(0xD4D8D6, 0xA4AAA8, 0x707876)
            box.walls(c, stone)
            // rim (top face) with an inner basin
            let rimTop = box.top()
            c.shade(rimTop, Pal(stone.light.lighter(0.2), stone.light, stone.mid), highlight: 0.4, shadow: 0.15)
            let basin = box.top(inset: 1.5)
            c.fill(basin, stone.dark)
            // water a little below the rim
            let water = box.top(inset: 1.6, z: box.h - 0.6)
            c.clipped(basin) {
                c.fill(water, hex(0x7FB3C6))
                c.clipped(water) {
                    c.linear([hex(0x5F98AE), hex(0x8CC4D6), hex(0xC6E6EE)], from: box.p(-1, 1, box.h), to: box.p(1, -1, box.h))
                    // soft highlight streak along the trough + a couple of glints
                    c.blob(box.p(0.15, -0.1, box.h), 9, 1.2, hex(0xFFFFFF, 0.65), rotation: -0.46)
                    c.blob(box.p(-0.5, 0.3, box.h), 4, 0.6, hex(0xFFFFFF, 0.5), rotation: -0.46)
                    c.blob(box.p(0.6, 0.2, box.h), 1.4, 0.4, hex(0xFFFFFF, 0.9))
                }
                // inner wall shadow along the back edge
                c.blurStroke(Shape.curve([box.p(-0.9, -0.7, box.h - 0.6), box.p(0.9, -0.7, box.h - 0.6)]), hex(0x2A3C44, 0.35), width: 1.2, blur: 0.6)
            }
            c.stroke(Shape.curve([box.p(-1, 1, box.h), box.p(1, 1, box.h), box.p(1, -1, box.h)]), stone.light.lighter(0.4).alpha(0.8), 0.45)
            // a small drip stain on the front
            c.clipped(box.leftFace) { c.blob(box.p(0.3, 1, 2.0), 1.6, 2.6, hex(0x6E8E9A, 0.25)) }
        }
    }

    /// Rotatable objects at a quarter turn; anything else ignores rotation.
    static func make(_ id: String, rotation: Int) -> SpriteImage {
        switch id {
        case "bench": return bench(rotation: rotation)
        default: return make(id)
        }
    }

    /// Rotation 0: runs along +x (screen down-right), seat faces +y (viewer-left).
    /// 1: mirrored, faces +x (viewer-right). 2 and 3: the same two lines seen from behind (seat faces away).
    static func bench(rotation: Int) -> SpriteImage {
        let r = ((rotation % 4) + 4) % 4
        let sx: CGFloat = (r == 1 || r == 3) ? -1 : 1      // mirror across the vertical axis
        let away = r >= 2                                   // seat faces away from the viewer
        return Bake.scenery(size: CGSize(width: 32, height: 24), origin: P(16, 9), soften: 0.35, shadow: { c in
            Bake.castShadow(c, Shape.poly([P(-12 * sx, 4), P(10 * sx, -7), P(6 * sx, -9), P(-15 * sx, 2)]),
                            opacity: 0.28, blur: 1.3)
        }) { c in
            let d = P(0.894 * sx, -0.447)                       // along the bench
            let toViewer = P(-0.894 * sx, -0.447)               // screen down-left (or down-right mirrored)
            let n = away ? toViewer * -1 : toViewer             // the side the seat faces
            let a = d * -10, b = d * 10
            let wood = Pal(0xC79A6B, 0x9C744E, 0x6E5036)
            let iron = Pal(0x6D747A, 0x474D52, 0x2C3034)
            let front = Shape.poly([a + n * 2.4 + P(0, 4.2), b + n * 2.4 + P(0, 4.2),
                                    b + n * 2.4 + P(0, 3.3), a + n * 2.4 + P(0, 3.3)])
            func legs(_ side: CGFloat) {   // side +1: short front legs, -1: tall back legs
                for t: CGFloat in [0.12, 0.88] {
                    let p = a.lerp(b, t)
                    if side > 0 {
                        c.shade(Shape.limb(p + n * 1.5, p + n * 1.5 + P(0, 4.2), 1.1, 1.0), iron, highlight: 0.3, shadow: 0.3)
                    } else {
                        c.shade(Shape.limb(p - n * 1.2, p - n * 1.2 + P(0, 9.5), 1.1, 1.0), iron, highlight: 0.3, shadow: 0.3)
                    }
                }
            }
            func backrest() {
                for k in 0..<2 {
                    let h = 6.6 + CGFloat(k) * 2.2
                    let o = n * -1.5 + P(0, h)
                    let slat = Shape.poly([a + o, b + o, b + o + P(0, 1.5), a + o + P(0, 1.5)])
                    c.shade(slat, wood, highlight: 0.3, shadow: 0.3, lightDir: P(0.2, 1))
                }
            }
            func seat() {
                for k in 0..<3 {
                    let o = n * (CGFloat(k) * 1.3 - 1.2) + P(0, 4.2)
                    let slat = Shape.poly([a + o, b + o, b + o + n * 1.1, a + o + n * 1.1])
                    c.shade(slat, wood.lighter(0.1), highlight: 0.4, shadow: 0.2, lightDir: P(0.2, 1))
                }
            }
            // Paint far to near.
            if away {
                legs(1); c.shade(front, wood.darker(0.2), highlight: 0.2, shadow: 0.2)
                seat(); legs(-1); backrest()
            } else {
                legs(1); legs(-1); backrest(); seat()
                c.shade(front, wood.darker(0.2), highlight: 0.2, shadow: 0.2)
            }
        }
    }

    static func trashCan() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 16, height: 22), origin: P(8, 4.5), soften: 0.3, shadow: { c in
            groundShadow(c, P(-2.5, -1), 5, 1.8, opacity: 0.35)
        }) { c in
            let body = CGMutablePath()
            body.addEllipse(in: CGRect(x: -4.6, y: -2, width: 9.2, height: 4))
            body.addRect(CGRect(x: -4.6, y: 0, width: 9.2, height: 10))
            let pal = Pal(0x8CC09A, 0x4E8A62, 0x2C5A3C)
            c.shade(body, pal, highlight: 0.5, shadow: 0.4, lightDir: P(1, 0.1))
            c.clipped(body) {
                for x: CGFloat in [-2.5, 0, 2.5] {
                    c.stroke(Shape.curve([P(x, -1), P(x, 9)]), pal.dark.alpha(0.35), 0.4)
                }
                c.blob(P(0, 6), 2, 1.6, hex(0xF2EAD8, 0.6))   // little leaf logo hint
            }
            // lid
            let lid = Shape.ellipse(P(0, 10.2), 5.4, 2.3)
            c.shade(lid, Pal(0x9FCFAA, 0x5E9A70, 0x356B48), highlight: 0.5, shadow: 0.3)
            c.shade(Shape.ellipse(P(0, 11.4), 2, 1), pal.lighter(0.1), highlight: 0.5, shadow: 0.3)
        }
    }
}

// MARK: - Iso box helper (shared by buildings)

struct IsoBox {
    var c: CGPoint
    var a: CGFloat   // half width of footprint diamond
    var b: CGFloat   // half height
    var h: CGFloat   // wall height

    var L: CGPoint { c + P(-a, 0) }
    var R: CGPoint { c + P(a, 0) }
    var B: CGPoint { c + P(0, -b) }
    var T: CGPoint { c + P(0, b) }

    /// Point on the front-left wall: u 0 = left corner → 1 = bottom corner; v 0 = ground → 1 = top.
    func left(_ u: CGFloat, _ v: CGFloat) -> CGPoint { L.lerp(B, u) + P(0, v * h) }
    /// Point on the front-right wall: u 0 = bottom corner → 1 = right corner.
    func right(_ u: CGFloat, _ v: CGFloat) -> CGPoint { B.lerp(R, u) + P(0, v * h) }

    func leftQuad(_ u0: CGFloat, _ u1: CGFloat, _ v0: CGFloat, _ v1: CGFloat) -> CGPath {
        Shape.poly([left(u0, v0), left(u1, v0), left(u1, v1), left(u0, v1)])
    }
    func rightQuad(_ u0: CGFloat, _ u1: CGFloat, _ v0: CGFloat, _ v1: CGFloat) -> CGPath {
        Shape.poly([right(u0, v0), right(u1, v0), right(u1, v1), right(u0, v1)])
    }

    var leftFace: CGPath { leftQuad(0, 1, 0, 1) }
    var rightFace: CGPath { rightQuad(0, 1, 0, 1) }
    var topFace: CGPath { Shape.diamond(c + P(0, h), a, b) }

    /// Shadow-side left wall, sunlit right wall.
    func walls(_ cv: Canvas, pal: Pal) {
        cv.shade(leftFace, pal.darker(0.22), highlight: 0.15, shadow: 0.4, lightDir: P(0.3, 1))
        cv.shade(rightFace, pal, highlight: 0.4, shadow: 0.3, lightDir: P(0.6, 1))
        // soft corner AO at the base
        cv.clipped(Shape.union([leftFace, rightFace])) {
            cv.linear([hex(0x2A2016, 0.28), hex(0x2A2016, 0)], from: B, to: B + P(0, h * 0.35))
        }
    }

    func top(_ cv: Canvas, pal: Pal) {
        cv.shade(topFace, pal.lighter(0.1), highlight: 0.4, shadow: 0.2)
    }

    /// Pyramid roof with overhang. `thatch` adds straw strokes.
    func hipRoof(_ cv: Canvas, rise: CGFloat, overhang: CGFloat, pal: Pal, thatch: Bool = false, apexScale: CGFloat = 0, stripes: RGBA? = nil) {
        let k = (a + overhang) / a
        let eL = c + P(-a * k, h - 1), eR = c + P(a * k, h - 1), eB = c + P(0, h - b * k - 1), eT = c + P(0, h + b * k - 1)
        let apex = c + P(0, h + rise)
        let ridgeL = apex + P(-a * apexScale, 0), ridgeR = apex + P(a * apexScale, 0)
        let leftF = Shape.poly([eL, eB, ridgeL.lerp(ridgeR, 0.5) + P(0, 0), ridgeL])
        let rightF = Shape.poly([eB, eR, ridgeR, ridgeL.lerp(ridgeR, 0.5)])
        _ = eT
        cv.shade(leftF, pal.darker(0.18), highlight: 0.2, shadow: 0.35, lightDir: P(0.4, 1))
        cv.shade(rightF, pal, highlight: 0.5, shadow: 0.25, lightDir: P(0.6, 1))
        if let stripes {
            for (face, e0, e1) in [(leftF, eL, eB), (rightF, eB, eR)] {
                cv.clipped(face) {
                    let n = 6
                    for i in 0..<n {
                        let a = e0.lerp(e1, CGFloat(i) / CGFloat(n)), b = e0.lerp(e1, CGFloat(i + 1) / CGFloat(n))
                        if i % 2 == 1 { cv.fill(Shape.poly([a, b, apex]), stripes.alpha(0.92)) }
                    }
                    cv.linear([hex(0x2A2016, e0 == eL ? 0.28 : 0.12), hex(0x2A2016, 0), hex(0xFFFFFF, 0.18)], from: e0.lerp(e1, 0.5), to: apex)
                }
            }
            // scalloped eave
            for (e0, e1) in [(eL, eB), (eB, eR)] {
                for i in 0..<6 {
                    let a = e0.lerp(e1, CGFloat(i) / 6), b = e0.lerp(e1, CGFloat(i + 1) / 6)
                    let sc = CGMutablePath()
                    sc.move(to: a); sc.addQuadCurve(to: b, control: a.lerp(b, 0.5) + P(0, -2.0)); sc.closeSubpath()
                    cv.fill(sc, i % 2 == 1 ? stripes.darker(0.05) : pal.mid.darker(e0 == eL ? 0.15 : 0))
                }
            }
        }
        if thatch {
            var rng = RNG("thatch")
            for face in [(leftF, eL, eB), (rightF, eB, eR)] {
                cv.clipped(face.0) {
                    for i in 0..<26 {
                        let u = CGFloat(i) / 25
                        let base = face.1.lerp(face.2, u)
                        let tip = base.lerp(apex, rng.range(0.35, 0.8))
                        cv.stroke(Shape.curve([base, tip]), (rng.unit() < 0.5 ? pal.dark : pal.light.lighter(0.2)).alpha(0.45), 0.4)
                    }
                }
            }
            // ragged eave fringe
            cv.stroke(Shape.curve([eL, eB, eR]), pal.dark.alpha(0.6), 0.9)
        } else if stripes == nil {
            cv.stroke(Shape.curve([eL, eB, eR]), pal.light.lighter(0.3).alpha(0.7), 0.5)
        }
        cv.stroke(Shape.curve([eB, ridgeL.lerp(ridgeR, 0.5)]), pal.light.lighter(0.25).alpha(0.5), 0.5)
    }
}
