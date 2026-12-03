import CoreGraphics
import Foundation

/// Guest-plaza objects: extra food/drink stands and carts (1×1 tile, scenery look like `Buildings`),
/// plus rotatable seating that goes on path tiles (rotation semantics as `ObjectArt.bench(rotation:)`:
/// 0 = front toward +y / screen down-left, 1 = toward +x, 2 = toward -y, 3 = toward -x).
enum PlazaArt {
    static func make(_ id: String, rotation: Int) -> SpriteImage? {
        switch id {
        case "pizzaStand": return pizzaStand()
        case "iceCreamCart": return iceCreamCart()
        case "coffeeKiosk": return coffeeKiosk()
        case "lemonadeCart": return lemonadeCart()
        case "balloonCart": return balloonCart()
        case "picnicTable": return picnicTable(rotation: rotation)
        case "cafeTable": return cafeTable(rotation: rotation)
        case "shadeBench": return shadeBench(rotation: rotation)
        case "logSeat": return logSeat(rotation: rotation)
        default: return nil
        }
    }

    static let ids = ["pizzaStand", "iceCreamCart", "coffeeKiosk", "lemonadeCart", "balloonCart",
                      "picnicTable", "cafeTable", "shadeBench", "logSeat"]
    static let rotatable: Set<String> = ["picnicTable", "cafeTable", "shadeBench", "logSeat"]

    // MARK: - Shared bits

    static let X = P(0.894, -0.447), Y = P(-0.894, -0.447)
    /// Screen point for tile-space (x, y) in points along the iso axes, z up.
    static func tp(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat = 0) -> CGPoint { X * x + Y * y + P(0, z) }
    /// Cast-shadow offset per point of height (light from the top-right, shadow falls down-left).
    static let shadowPerZ = P(-0.36, -0.22)

    static let wood = Pal(0xC79A6B, 0x9C744E, 0x6E5036)
    static let iron = Pal(0x6D747A, 0x474D52, 0x2C3034)

    static func smallShadow(_ c: Canvas, a: CGFloat, b: CGFloat, off: CGPoint = P(-4, -2.4)) {
        Bake.castShadow(c, Shape.diamond(off, a, b), opacity: 0.28, blur: 1.8)
        Bake.castShadow(c, Shape.diamond(P(-0.8, -0.5), a * 0.92, b * 0.92), opacity: 0.2, blur: 0.9)
    }

    /// A wheel standing in the plane of a +y face (axis along tile y): circle through tile X and up.
    static func wheel(_ c: Canvas, at p: CGPoint, r: CGFloat, rim: Pal, hub: RGBA, onXFace: Bool = false) {
        let ax = onXFace ? P(-Y.x, -Y.y) : X
        let t = CGAffineTransform(a: ax.x * r, b: ax.y * r, c: 0, d: r, tx: p.x, ty: p.y)
        let tire = Shape.transformed(Shape.circle(.zero, 1), t)
        c.shade(tire, Pal(0x5A5450, 0x3A3532, 0x221E1C), highlight: 0.3, shadow: 0.3)
        let ring = Shape.transformed(Shape.circle(.zero, 0.78), t)
        c.shade(ring, rim, highlight: 0.5, shadow: 0.3)
        let inner = Shape.transformed(Shape.circle(.zero, 0.58), t)
        c.fill(inner, rim.dark.alpha(0.55))
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3 + 0.3
            let q = P(cos(a) * 0.62, sin(a) * 0.62).applying(t)
            c.stroke(Shape.curve([p, q]), rim.light.alpha(0.9), 0.35)
        }
        c.shade(Shape.transformed(Shape.circle(.zero, 0.22), t), Pal.from(hub, spread: 0.5), highlight: 0.5, shadow: 0.2)
    }

    /// Cart body on wheels: box lifted off the ground, trim bands, two wheels on the near (+y) face.
    static func cartBody(_ c: Canvas, _ box: IsoBox, body: Pal, trim: Pal, top: Pal, wheelR: CGFloat, rim: Pal, hub: RGBA, lift: CGFloat) {
        // chassis rail under the body
        let rail = Shape.poly([box.L + P(1, 0.2), box.B, box.R + P(-1, 0.2), box.R + P(-1, -0.9), box.B + P(0, -1.1), box.L + P(1, -0.9)])
        c.fill(rail, hex(0x3A3532, 0.85))
        box.walls(c, pal: body)
        c.shade(box.leftQuad(0, 1, 0, 0.2), trim.darker(0.15), highlight: 0.1, shadow: 0.2)
        c.shade(box.rightQuad(0, 1, 0, 0.2), trim, highlight: 0.3, shadow: 0.2)
        c.shade(box.leftQuad(0, 1, 0.86, 1), trim.darker(0.1), highlight: 0.2, shadow: 0.1)
        c.shade(box.rightQuad(0, 1, 0.86, 1), trim.lighter(0.05), highlight: 0.3, shadow: 0.1)
        box.top(c, pal: top)
        // wheels on the near-left face
        for u: CGFloat in [0.2, 0.8] {
            let g = box.L.lerp(box.B, u) + P(0, -lift) + Y * 0.9
            wheel(c, at: g + P(0, wheelR), r: wheelR, rim: rim, hub: hub)
        }
    }

    /// Striped market parasol seen from above. `top` is the centre of the rim plane, `R` the radius in
    /// tile points (projected to an iso ellipse).
    static func parasol(_ c: Canvas, top: CGPoint, R: CGFloat, colors: (RGBA, RGBA), n: Int = 8, dome: CGFloat? = nil, valance: Bool = true) {
        let rx = R * 1.264, ry = R * 0.632
        let apex = top + P(0, dome ?? ry * 0.85)
        func rim(_ th: CGFloat) -> CGPoint { top + P(rx * cos(th), ry * sin(th)) }
        let off: CGFloat = .pi / CGFloat(n) * 0.5
        var wedges: [(mid: CGFloat, path: CGPath, col: RGBA)] = []
        for i in 0..<n {
            let t0 = CGFloat(i) / CGFloat(n) * 2 * .pi + off
            let t1 = CGFloat(i + 1) / CGFloat(n) * 2 * .pi + off
            var pts = [apex]
            for k in 0...4 {
                let th = t0 + (t1 - t0) * CGFloat(k) / 4
                let sag: CGFloat = (k == 0 || k == 4) ? 0 : -0.7 * sin(CGFloat(k) / 4 * .pi)
                pts.append(rim(th) + P(0, sag))
            }
            wedges.append(((t0 + t1) / 2, Shape.poly(pts), i % 2 == 0 ? colors.0 : colors.1))
        }
        // back (far, sin > 0) first
        for w in wedges.sorted(by: { sin($0.mid) > sin($1.mid) }) {
            // brightness from facing the top-right light
            let lit = cos(w.mid - 0.45)
            var col = w.col
            col = lit > 0 ? col.lighter(0.12 * lit) : col.darker(-0.16 * lit)
            c.shade(w.path, Pal.from(col, spread: 0.45), highlight: 0.25, shadow: 0.15, lightDir: P(0.5, 1))
        }
        if valance {
            // little scalloped flaps along the front rim
            let m = n * 2
            for i in 0..<m {
                let t0 = .pi + CGFloat(i) / CGFloat(m) * .pi, t1 = .pi + CGFloat(i + 1) / CGFloat(m) * .pi
                let a = rim(t0), b = rim(t1)
                let sc = CGMutablePath()
                sc.move(to: a); sc.addQuadCurve(to: b, control: a.lerp(b, 0.5) + P(0, -1.9)); sc.closeSubpath()
                let base = (i / 2) % 2 == 0 ? colors.0 : colors.1
                c.fill(sc, base.darker(0.12))
            }
        }
        c.shade(Shape.circle(apex + P(0, 0.6), 0.9), Pal(0xFFF4D8, 0xE8D3A6, 0xB09468), highlight: 0.5, shadow: 0.2)
    }

    static func ellipsePoly(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, n: Int = 20) -> CGPath {
        Shape.poly((0..<n).map { i in
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi
            return c + P(rx * cos(a), ry * sin(a))
        })
    }

    // MARK: - Pizza stand

    static func pizzaStand() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 66, height: 70), origin: Buildings.origin, soften: 0.4, shadow: { c in Buildings.footprintShadow(c) }) { c in
            let box = IsoBox(c: .zero, a: 21, b: 10.5, h: 16)
            box.walls(c, pal: Pal(0xFBEBD2, 0xEBD3AE, 0xC2A27C))
            // brick lower half with mortar lines
            let brick = Pal(0xD27A55, 0xB25A3C, 0x7E3A26)
            for (face, quad, dark) in [(box.leftFace, box.leftQuad(0, 1, 0, 0.34), true), (box.rightFace, box.rightQuad(0, 1, 0, 0.34), false)] {
                _ = face
                c.shade(quad, dark ? brick.darker(0.18) : brick, highlight: dark ? 0.1 : 0.3, shadow: 0.2)
                c.clipped(quad) {
                    for row in 0..<4 {
                        let v = CGFloat(row + 1) * 0.085
                        let pt: (CGFloat, CGFloat) -> CGPoint = dark ? box.left : box.right
                        c.stroke(Shape.curve([pt(0, v), pt(1, v)]), hex(0xF2DCC0, 0.5), 0.3)
                        for k in 0..<9 {
                            let u = (CGFloat(k) + (row % 2 == 0 ? 0.5 : 0)) / 9
                            c.stroke(Shape.curve([pt(u, v - 0.085), pt(u, v)]), hex(0xF2DCC0, 0.4), 0.25)
                        }
                    }
                }
            }
            // wood-fired oven mouth on the left wall: brick arch with fire glow
            let mouthC = box.left(0.5, 0.0)
            let arch = CGMutablePath()
            let ml = box.left(0.3, 0.06), mr = box.left(0.7, 0.06)
            arch.move(to: ml)
            arch.addLine(to: mr)
            arch.addCurve(to: ml, control1: mr + P(0, 7.5), control2: ml + P(0, 7.5))
            arch.closeSubpath()
            c.shade(arch.copy(strokingWithWidth: 2.2, lineCap: .round, lineJoin: .round, miterLimit: 4), brick.lighter(0.1), highlight: 0.3, shadow: 0.2)
            c.fill(arch, hex(0x2C1A14))
            c.clipped(arch) {
                c.blob(mouthC + P(0, 1.2), 4, 2.6, hex(0xFF9A3C, 0.95))
                c.blob(mouthC + P(0.4, 1.0), 2.2, 1.4, hex(0xFFE08A, 0.9))
            }
            // serving window + counter
            let win = box.rightQuad(0.16, 0.86, 0.42, 0.8)
            c.shade(win, Pal(0x6A4A38, 0x4A3328, 0x2C1E17), highlight: 0, shadow: 0.4, lightDir: P(-1, -1))
            c.blob(box.right(0.5, 0.58), 5, 2.5, hex(0xF29A3C, 0.45))
            let counter = Shape.poly([box.right(0.12, 0.42), box.right(0.9, 0.42), box.right(0.9, 0.42) + P(1.6, -1.6), box.right(0.12, 0.42) + P(1.6, -1.6)])
            c.shade(counter, Pal(0xE0B98A, 0xB98D5E, 0x8A6440), highlight: 0.4, shadow: 0.2)
            // two pizzas on the counter
            for u: CGFloat in [0.32, 0.66] {
                let p = box.right(u, 0.44) + P(0.9, -0.3)
                c.shade(Shape.ellipse(p, 2.6, 1.2), Pal(0xF2C27A, 0xD9964A, 0xA8682C), highlight: 0.4, shadow: 0.2)
                c.fill(Shape.ellipse(p + P(0, 0.05), 2.0, 0.85), hex(0xF6D46A))
                for d in [P(-0.9, 0.2), P(0.7, 0.3), P(0.1, -0.35)] { c.fill(Shape.ellipse(p + d, 0.42, 0.26), hex(0xC8402E)) }
            }
            Buildings.awning(c, box, u0: 0.06, u1: 0.96, v: 0.92, colors: (hex(0xD8352E), hex(0xFFF8EE)), stripes: 8, depth: 3.6)
            // terracotta tiled roof
            box.hipRoof(c, rise: 10, overhang: 3.5, pal: Pal(0xEE9A68, 0xCC6A40, 0x8E4326))
            // brick chimney on the back-left slope with a puff of smoke
            let ch = IsoBox(c: P(-10, box.h + 2.5), a: 2.8, b: 1.4, h: 11)
            ch.walls(c, pal: brick)
            c.clipped(Shape.union([ch.leftFace, ch.rightFace])) {
                for i in 1..<6 {
                    let v = CGFloat(i) / 6
                    c.stroke(Shape.curve([ch.left(0, v), ch.left(1, v), ch.right(1, v)]), hex(0xF2DCC0, 0.4), 0.25)
                }
            }
            let cap = IsoBox(c: P(-10, box.h + 13.5), a: 3.4, b: 1.7, h: 1.2)
            cap.walls(c, pal: Pal(0x9A9088, 0x746A62, 0x4E4640))
            cap.top(c, pal: Pal(0x3A3230, 0x2A2422, 0x1A1614))
            for (d, r, a) in [(P(-0.5, 3.4), 1.8, 0.55), (P(-2.2, 6.0), 2.3, 0.45), (P(-4.4, 8.6), 2.6, 0.32)] as [(CGPoint, CGFloat, CGFloat)] {
                c.blob(P(-10, box.h + 14.5) + d, r, r * 0.85, hex(0xF4F0EA, a))
            }
            // sign: a pizza slice on a green disc
            Buildings.roundSign(c, at: P(2, box.h + 17), r: 7, ring: hex(0x3E9A52), face: hex(0xFFF4DE)) { p, r in
                let tip = p + P(0, -r * 0.78)
                let l = p + P(-r * 0.62, r * 0.42), rr = p + P(r * 0.62, r * 0.42)
                let slice = CGMutablePath()
                slice.move(to: tip); slice.addLine(to: rr)
                slice.addQuadCurve(to: l, control: p + P(0, r * 0.62)); slice.closeSubpath()
                c.shade(slice, Pal(0xFFE07A, 0xF6C44A, 0xC8922A), highlight: 0.5, shadow: 0.25)
                c.stroke(Shape.curve([l + P(0.1, 0.1), p + P(0, r * 0.66), rr + P(-0.1, 0.1)]), hex(0xC07A3A), 1.3)
                for d in [P(-1.3, 1.2), P(1.4, 1.0), P(0.0, -1.0), P(-0.2, 2.6)] {
                    c.shade(Shape.circle(p + d, 0.8), Pal(0xE8604A, 0xC8382A, 0x8E2218), highlight: 0.4, shadow: 0.2)
                }
            }
        }
    }

    // MARK: - Ice cream cart

    static func iceCreamCart() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 56, height: 62), origin: P(28, 14), soften: 0.38, shadow: { c in
            smallShadow(c, a: 14, b: 7, off: P(-3.4, -2.2))
            Bake.castShadow(c, ellipsePoly(P(0, 0) + shadowPerZ * 26, 12.6, 6.3), opacity: 0.16, blur: 2.2)
        }) { c in
            let lift: CGFloat = 3.6
            let box = IsoBox(c: P(0, lift), a: 12, b: 6, h: 8.5)
            // push handle out of the +x end (drawn first: it sits behind the body)
            let h0 = box.right(0.75, 0.85), h1 = h0 + X * 4.5 + P(0, 1.6)
            c.shade(Shape.limb(h0, h1, 0.9, 0.9), iron, highlight: 0.3, shadow: 0.2)
            c.shade(Shape.limb(h1 + Y * 1.6, h1 - Y * 1.6, 1.3, 1.3), Pal(0xF6C8D4, 0xE89AB0, 0xB86A80), highlight: 0.4, shadow: 0.2)
            // parasol pole behind the lid
            let poleBase = box.c + P(0, box.h)
            c.shade(Shape.limb(poleBase, poleBase + P(0, 17), 0.9, 0.8), Pal(0xF4F0EA, 0xD8D0C4, 0x9A9286), highlight: 0.4, shadow: 0.2)
            cartBody(c, box, body: Pal(0xD4F2E4, 0xB4E2CF, 0x7EB8A2), trim: Pal(0xFAC4D2, 0xF29AB4, 0xC06A84),
                     top: Pal(0xFFF8EE, 0xF4EADA, 0xCFC0A8), wheelR: 3.6, rim: Pal(0xFAD4DE, 0xF29AB4, 0xB86A80), hub: hex(0xFFF4E4), lift: lift)
            // two freezer lids on top
            for (d, col) in [(P(-4.5, 0.3), hex(0xF29AB4)), (P(4.5, -0.3), hex(0x8AD2B6))] as [(CGPoint, RGBA)] {
                let p = box.c + P(0, box.h) + d
                c.shade(Shape.ellipse(p, 3.4, 1.6), Pal.from(col, spread: 0.6), highlight: 0.5, shadow: 0.25)
                c.fill(Shape.ellipse(p + P(0, 0.5), 1.0, 0.45), col.lighter(0.4))
            }
            // re-draw pole through the lid zone so it reads in front of the far lid
            c.shade(Shape.limb(poleBase + P(0, 0.3), poleBase + P(0, 17), 0.9, 0.8), Pal(0xF4F0EA, 0xD8D0C4, 0x9A9286), highlight: 0.4, shadow: 0.2)
            // cone decal on the front face
            let dp = box.left(0.5, 0.55)
            c.shade(Shape.ellipse(dp, 2.6, 2.6), Pal(0xFFFDF8, 0xF8EEE0, 0xD8C8B0), highlight: 0.3, shadow: 0.2)
            c.fill(Shape.poly([dp + P(-1.0, 0.3), dp + P(1.0, 0.3), dp + P(0, -2.0)]), hex(0xD9A35A))
            c.fill(Shape.circle(dp + P(0, 0.9), 1.0), hex(0xF29AB4))
            // striped parasol
            parasol(c, top: poleBase + P(0, 17), R: 10, colors: (hex(0xF6A6BE), hex(0xFFF8F0)), n: 8)
            // sign: a cone on a pink disc atop the parasol
            Buildings.roundSign(c, at: poleBase + P(0, 30), r: 5.8, ring: hex(0xEC7FA0), face: hex(0xFFF6EE)) { p, r in
                let cone = Shape.poly([p + P(-r * 0.42, r * 0.05), p + P(r * 0.42, r * 0.05), p + P(0, -r * 0.85)])
                c.shade(cone, Pal(0xF2C88A, 0xD9A35A, 0xA8743A), highlight: 0.4, shadow: 0.25)
                c.clipped(cone) {
                    c.stroke(Shape.curve([p + P(-r * 0.4, -r * 0.1), p + P(r * 0.1, -r * 0.7)]), hex(0xA8743A, 0.7), 0.3)
                    c.stroke(Shape.curve([p + P(r * 0.4, -r * 0.1), p + P(-r * 0.1, -r * 0.7)]), hex(0xA8743A, 0.7), 0.3)
                }
                c.shade(Shape.circle(p + P(-r * 0.16, r * 0.3), r * 0.36), Pal(0xBDEBD8, 0x8AD2B6, 0x5AA08A), highlight: 0.5, shadow: 0.2)
                c.shade(Shape.circle(p + P(r * 0.12, r * 0.45), r * 0.38), Pal(0xFAC4D2, 0xF29AB4, 0xC06A84), highlight: 0.5, shadow: 0.2)
                c.fill(Shape.circle(p + P(r * 0.16, r * 0.86), r * 0.1), hex(0xD8352E))
            }
        }
    }

    // MARK: - Coffee kiosk

    static func coffeeKiosk() -> SpriteImage {
        Bake.scenery(size: Buildings.size, origin: Buildings.origin, soften: 0.4, shadow: { c in Buildings.footprintShadow(c, a: 19, b: 9.5) }) { c in
            let box = IsoBox(c: .zero, a: 16, b: 8, h: 17)
            let green = Pal(0x4F8A66, 0x356E4E, 0x1F4A33)
            let cream = Pal(0xFFF6E4, 0xF2E3C6, 0xC9B28E)
            box.walls(c, pal: green)
            c.shade(box.leftQuad(0, 1, 0, 0.12), cream.darker(0.22), highlight: 0.1, shadow: 0.2)
            c.shade(box.rightQuad(0, 1, 0, 0.12), cream, highlight: 0.3, shadow: 0.2)
            // vertical cream pinstripes (panelling)
            for u: CGFloat in [0.25, 0.5, 0.75] {
                c.stroke(Shape.curve([box.left(u, 0.14), box.left(u, 0.9)]), cream.mid.alpha(0.25), 0.35)
            }
            // serving hatch with warm light and a cream counter
            let win = box.rightQuad(0.14, 0.86, 0.38, 0.78)
            c.shade(win, Pal(0x5A4232, 0x3E2C22, 0x241812), highlight: 0, shadow: 0.4, lightDir: P(-1, -1))
            c.blob(box.right(0.5, 0.55), 5, 2.5, hex(0xF2C47A, 0.45))
            // espresso machine silhouette inside
            c.clipped(win) {
                c.shade(Shape.roundRect(CGRect(x: box.right(0.58, 0.46).x - 1.6, y: box.right(0.58, 0.46).y, width: 3.4, height: 3.2), 0.5),
                        Pal(0xD8DCE0, 0xA8B0B6, 0x6A7278), highlight: 0.5, shadow: 0.2)
            }
            let counter = Shape.poly([box.right(0.1, 0.38), box.right(0.92, 0.38), box.right(0.92, 0.38) + P(1.6, -1.6), box.right(0.1, 0.38) + P(1.6, -1.6)])
            c.shade(counter, cream, highlight: 0.4, shadow: 0.2)
            for u: CGFloat in [0.26, 0.42] {
                let p = box.right(u, 0.41) + P(0.8, -0.2)
                c.shade(Shape.roundRect(CGRect(x: p.x - 0.75, y: p.y - 0.3, width: 1.5, height: 1.9), 0.4), Pal(0xFFFFFF, 0xF2EEE8, 0xC8C0B4), highlight: 0.4, shadow: 0.2)
                c.fill(Shape.ellipse(p + P(0, 1.6), 0.75, 0.3), hex(0x6B4430))
            }
            // chalkboard menu on the left wall
            let board = box.leftQuad(0.22, 0.78, 0.32, 0.76)
            c.shade(board, Pal(0x4A4642, 0x34302C, 0x221E1C), highlight: 0.2, shadow: 0.3)
            c.stroke(board, cream.mid.alpha(0.8), 0.5)
            c.fill(Shape.circle(box.left(0.38, 0.6), 0.7), hex(0xF4EBDD, 0.7))
            for v: CGFloat in [0.48, 0.58] {
                c.stroke(Shape.curve([box.left(0.32, v), box.left(0.68, v)]), hex(0xF4EBDD, 0.6), 0.4)
            }
            // cream top band
            c.shade(box.leftQuad(0, 1, 0.88, 1), cream.darker(0.2), highlight: 0.1, shadow: 0.1)
            c.shade(box.rightQuad(0, 1, 0.88, 1), cream, highlight: 0.3, shadow: 0.1)
            Buildings.awning(c, box, u0: 0.06, u1: 0.96, v: 0.86, colors: (hex(0x2E6E4C), hex(0xFFF4DE)), stripes: 7, depth: 3.2)
            box.hipRoof(c, rise: 12, overhang: 3, pal: Pal(0x5E9A74, 0x3E7A56, 0x245038), apexScale: 0)
            // sign: a steaming cup on a brown disc
            Buildings.roundSign(c, at: P(0, box.h + 18), r: 6.8, ring: hex(0x7A4E34), face: hex(0xFFF4E2)) { p, r in
                let cup = CGMutablePath()
                cup.move(to: p + P(-r * 0.5, r * 0.02))
                cup.addLine(to: p + P(r * 0.5, r * 0.02))
                cup.addQuadCurve(to: p + P(-r * 0.5, r * 0.02), control: p + P(0, -r * 1.05))
                cup.closeSubpath()
                c.stroke(Shape.ellipse(p + P(r * 0.52, -r * 0.18), r * 0.2, r * 0.17), hex(0xF2EEE8), 0.7)
                c.shade(cup, Pal(0xFFFFFF, 0xF2EEE8, 0xC8C0B4), highlight: 0.4, shadow: 0.25)
                c.fill(Shape.ellipse(p + P(0, r * 0.02), r * 0.5, r * 0.13), hex(0x6B4430))
                c.fill(Shape.ellipse(p + P(0, -r * 0.6), r * 0.62, r * 0.12), hex(0x7A4E34, 0.7))   // saucer
                for dx: CGFloat in [-0.22, 0.2] {
                    let b = p + P(r * dx, r * 0.22)
                    c.stroke(Shape.curve([b, b + P(-0.5, 0.9), b + P(0.4, 1.8), b + P(-0.1, 2.6)]), hex(0xB8A08A, 0.85), 0.5)
                }
            }
        }
    }

    // MARK: - Lemonade cart

    static func lemonadeCart() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 56, height: 66), origin: P(28, 14), soften: 0.38, shadow: { c in
            smallShadow(c, a: 15, b: 7.5, off: P(-3.6, -2.4))
        }) { c in
            let lift: CGFloat = 3.6
            let box = IsoBox(c: P(0, lift), a: 13, b: 6.5, h: 9)
            let top = box.c + P(0, box.h)
            // sign pole at the back corner
            let poleBase = top + P(-4, 2.2)
            c.shade(Shape.limb(poleBase, poleBase + P(0, 19), 0.9, 0.8), Pal(0xFFFFFF, 0xE8E2D6, 0xA8A090), highlight: 0.4, shadow: 0.2)
            cartBody(c, box, body: Pal(0xFFEA8A, 0xF6D255, 0xC89E22), trim: Pal(0xFFFFFF, 0xF4F0E6, 0xC8C0AE),
                     top: Pal(0xFFF6D8, 0xF6E6B0, 0xCCB478), wheelR: 3.6, rim: Pal(0xFFFFFF, 0xF2F0E8, 0xB8B2A4), hub: hex(0xF6C842), lift: lift)
            // white candy-stripe across the front face
            c.clipped(box.leftQuad(0, 1, 0.2, 0.86)) {
                for i in 0..<8 {
                    let u = CGFloat(i) / 8 + 0.03
                    c.fill(Shape.poly([box.left(u, 0.2), box.left(u + 0.05, 0.2), box.left(u + 0.05, 0.86), box.left(u, 0.86)]), hex(0xFFFFFF, 0.28))
                }
            }
            // lemon decal on the front face
            let dp = box.left(0.5, 0.53)
            c.shade(Shape.circle(dp, 2.4), Pal(0xFFFFFF, 0xF8F4E8, 0xD8D0BC), highlight: 0.3, shadow: 0.2)
            c.shade(Shape.ellipse(dp, 1.7, 1.2, rotation: 0.3), Pal(0xFFF08A, 0xF6D23A, 0xC89E12), highlight: 0.5, shadow: 0.2)
            // stack of cups on the right
            let cupsP = top + P(7, -1)
            for k in 0..<3 {
                let q = cupsP + P(0, CGFloat(k) * 0.9)
                c.shade(Shape.poly([q + P(-1.1, 0), q + P(1.1, 0), q + P(1.3, 1.2), q + P(-1.3, 1.2)]), Pal(0xFFFFFF, 0xF2EEE8, 0xC8C0B4), highlight: 0.3, shadow: 0.2)
            }
            // glass dispenser jar
            let jc = top + P(-0.5, 0.2)
            let jw: CGFloat = 4.2, jh: CGFloat = 9
            c.shade(Shape.ellipse(jc + P(0, 0.4), jw + 0.9, 1.9), Pal(0xD8DCE0, 0xA8B0B6, 0x6A7278), highlight: 0.4, shadow: 0.2) // base
            let body = CGMutablePath()
            body.addRect(CGRect(x: jc.x - jw, y: jc.y + 1, width: jw * 2, height: jh))
            body.addEllipse(in: CGRect(x: jc.x - jw, y: jc.y + 1 - jw * 0.45, width: jw * 2, height: jw * 0.9))
            let liquid = CGMutablePath()
            liquid.addRect(CGRect(x: jc.x - jw + 0.4, y: jc.y + 1, width: jw * 2 - 0.8, height: jh * 0.72))
            liquid.addEllipse(in: CGRect(x: jc.x - jw + 0.4, y: jc.y + 1 - jw * 0.42, width: jw * 2 - 0.8, height: jw * 0.84))
            c.shade(liquid, Pal(0xFFF2A0, 0xF8DC5A, 0xD8B030), highlight: 0.5, shadow: 0.2, lightDir: P(1, 0.2))
            // lemon slices floating in it
            for (d, r) in [(P(-1.8, 4.4), 1.3), (P(1.4, 2.6), 1.2), (P(0.9, 6.0), 1.1)] as [(CGPoint, CGFloat)] {
                let q = jc + d
                c.fill(Shape.circle(q, r), hex(0xFFFBE0, 0.9))
                c.fill(Shape.circle(q, r * 0.78), hex(0xF6CF2A, 0.95))
                for k in 0..<4 {
                    let a = CGFloat(k) * .pi / 4
                    c.stroke(Shape.curve([q + P(cos(a) * r * 0.75, sin(a) * r * 0.75), q - P(cos(a) * r * 0.75, sin(a) * r * 0.75)]), hex(0xFFFBE0, 0.8), 0.22)
                }
            }
            // ice cubes
            c.fill(Shape.roundRect(CGRect(x: jc.x - 0.5, y: jc.y + jh * 0.72 - 0.4, width: 1.6, height: 1.4), 0.3), hex(0xFFFFFF, 0.55))
            // glass: pale tint, rim, specular streak
            c.fill(body, hex(0xE8F6FA, 0.22))
            c.clipped(body) {
                c.linear([hex(0xFFFFFF, 0), hex(0xFFFFFF, 0.0), hex(0xFFFFFF, 0.45)], from: jc + P(-jw, 0), to: jc + P(jw, 0), locations: [0, 0.6, 1])
                c.stroke(Shape.curve([jc + P(jw * 0.55, 2), jc + P(jw * 0.55, jh - 0.5)]), hex(0xFFFFFF, 0.75), 0.7)
            }
            c.stroke(Shape.ellipse(jc + P(0, 1 + jh), jw, jw * 0.42), hex(0xFFFFFF, 0.7), 0.4)
            c.fill(Shape.ellipse(jc + P(0, 1 + jh), jw - 0.3, jw * 0.38), hex(0xF8DC5A, 0.35))
            // lid + knob
            c.shade(Shape.ellipse(jc + P(0, 1.4 + jh), jw + 0.4, 1.9), Pal(0xD8DCE0, 0xA8B0B6, 0x6A7278), highlight: 0.5, shadow: 0.2)
            c.shade(Shape.circle(jc + P(0, 2.9 + jh), 0.9), Pal(0xD8DCE0, 0xA8B0B6, 0x6A7278), highlight: 0.5, shadow: 0.2)
            // spigot on the front
            c.shade(Shape.limb(jc + P(-jw * 0.6, 2.3), jc + P(-jw * 0.6 - 1.4, 1.5), 1.1, 0.9), Pal(0xD8DCE0, 0xA8B0B6, 0x6A7278), highlight: 0.5, shadow: 0.2)
            // sign: lemon slice on a yellow disc
            Buildings.roundSign(c, at: poleBase + P(0, 25), r: 6, ring: hex(0xF2BE22), face: hex(0xFFFBEA)) { p, r in
                c.shade(Shape.circle(p, r * 0.86), Pal(0xFFF6A0, 0xF8D838, 0xC8A010), highlight: 0.4, shadow: 0.25)
                c.fill(Shape.circle(p, r * 0.7), hex(0xFFFBE6))
                c.fill(Shape.circle(p, r * 0.62), hex(0xF8D23A))
                for k in 0..<4 {
                    let a = CGFloat(k) * .pi / 4 + 0.2
                    let d = P(cos(a), sin(a)) * (r * 0.62)
                    c.stroke(Shape.curve([p + d, p - d]), hex(0xFFFBE6), 0.4)
                }
                c.fill(Shape.circle(p, r * 0.1), hex(0xFFFBE6))
            }
        }
    }

    // MARK: - Balloon cart

    static func balloonCart() -> SpriteImage {
        Bake.scenery(size: CGSize(width: 50, height: 66), origin: P(25, 13), soften: 0.35, shadow: { c in
            smallShadow(c, a: 12, b: 6, off: P(-3.2, -2.1))
            Bake.castShadow(c, ellipsePoly(shadowPerZ * 30, 9, 4.2), opacity: 0.1, blur: 2.6)
        }) { c in
            let lift: CGFloat = 3.2
            let box = IsoBox(c: P(0, lift), a: 10, b: 5, h: 7.5)
            let top = box.c + P(0, box.h)
            let holder = top + P(0, 4.5)
            // balloons: (offset from holder, radius, colour); far/high ones first
            let balloons: [(CGPoint, CGFloat, RGBA)] = [
                (P(-5.5, 25), 3.3, hex(0x6CB8E8)), (P(3.6, 27), 3.4, hex(0xF6CE3C)), (P(-0.6, 30.5), 3.5, hex(0xE8524A)),
                (P(6.8, 21.5), 3.2, hex(0xA57AD8)), (P(-8.0, 19.5), 3.1, hex(0xF29AB4)), (P(0.8, 22.5), 3.4, hex(0x5CC08A)),
                (P(-3.8, 16.5), 3.1, hex(0xF6923C)),
            ]
            // strings (behind the cart's top lip, in front of nothing else)
            for (d, r, _) in balloons {
                let knot = holder + d + P(0, -r * 1.05)
                c.stroke(Shape.curve([holder, holder.lerp(knot, 0.45) + P(d.x * 0.08 + 0.4, 0), knot]), hex(0xFFFFFF, 0.8), 0.32)
            }
            cartBody(c, box, body: Pal(0x8CC4EE, 0x5AA2DA, 0x30699E), trim: Pal(0xFFFFFF, 0xF4F0E6, 0xC8C0AE),
                     top: Pal(0xFFF8EE, 0xF4EADA, 0xCFC0A8), wheelR: 3.2, rim: Pal(0xF89A8E, 0xE8524A, 0xA8302A), hub: hex(0xFFF4E4), lift: lift)
            // stars on the front face
            for u: CGFloat in [0.28, 0.72] {
                let q = box.left(u, 0.52)
                let star = Shape.poly((0..<10).map { i in
                    let a = CGFloat(i) * .pi / 5 + .pi / 2
                    let rr: CGFloat = i % 2 == 0 ? 1.8 : 0.8
                    return q + P(cos(a) * rr, sin(a) * rr)
                })
                c.shade(star, Pal(0xFFF2A0, 0xF6CE3C, 0xC89E12), highlight: 0.4, shadow: 0.15)
            }
            // holder post where the strings are tied
            c.shade(Shape.limb(top + P(0, -0.3), holder, 1.2, 0.9), Pal(0xE8D3A6, 0xB98D5E, 0x8A6440), highlight: 0.4, shadow: 0.2)
            c.fill(Shape.circle(holder, 0.8), hex(0xFFFFFF, 0.9))
            for (d, r, col) in balloons {
                let p = holder + d
                let shape = Shape.blob([p + P(0, r * 1.02), p + P(r * 0.9, r * 0.2), p + P(r * 0.55, -r * 0.75), p + P(0, -r * 1.02),
                                        p + P(-r * 0.55, -r * 0.75), p + P(-r * 0.9, r * 0.2)], tension: 1)
                c.shade(shape, Pal.from(col, spread: 0.55), highlight: 0.35, shadow: 0.3, hlPos: p + P(r * 0.3, r * 0.4))
                c.blob(p + P(r * 0.36, r * 0.42), r * 0.3, r * 0.36, hex(0xFFFFFF, 0.75), rotation: -0.4)
                c.fill(Shape.poly([p + P(-0.5, -r * 1.12), p + P(0.5, -r * 1.12), p + P(0, -r * 0.92)]), col.darker(0.25))
            }
        }
    }

    // MARK: - Rotatable seating: a tiny box-sorted iso scene

    struct V3 { var x: CGFloat, y: CGFloat, z: CGFloat }

    /// Local frame for a rotated piece: `a` runs along its length, `b` points toward its front, z is up.
    struct Turn {
        let r: Int
        init(_ rotation: Int) { r = ((rotation % 4) + 4) % 4 }
        func tile(_ a: CGFloat, _ b: CGFloat) -> (x: CGFloat, y: CGFloat) {
            switch r {
            case 0: return (a, b)
            case 1: return (b, -a)
            case 2: return (-a, -b)
            default: return (-b, a)
            }
        }
        func p(_ a: CGFloat, _ b: CGFloat, _ z: CGFloat = 0) -> CGPoint {
            let t = tile(a, b)
            return PlazaArt.tp(t.x, t.y, z)
        }
        /// Tile-space bounds of a local box.
        func bounds(_ a0: CGFloat, _ a1: CGFloat, _ b0: CGFloat, _ b1: CGFloat, _ z0: CGFloat, _ z1: CGFloat) -> (V3, V3) {
            let p0 = tile(a0, b0), p1 = tile(a1, b1)
            return (V3(x: min(p0.x, p1.x), y: min(p0.y, p1.y), z: z0), V3(x: max(p0.x, p1.x), y: max(p0.y, p1.y), z: z1))
        }
        /// Screen direction of +a and of +b (unit length in tile points).
        var da: CGPoint { p(1, 0) - p(0, 0) }
        var db: CGPoint { p(0, 1) - p(0, 0) }
    }

    final class Scene {
        struct Part { var lo: V3; var hi: V3; var draw: (Canvas) -> Void }
        var parts: [Part] = []
        var shadows: [CGPath] = []
        var softShadows: [CGPath] = []

        func add(_ b: (V3, V3), _ draw: @escaping (Canvas) -> Void) { parts.append(Part(lo: b.0, hi: b.1, draw: draw)) }

        /// Axis-aligned box in tile space with shaded visible faces (+y face in shade, +x face lit, top).
        func box(_ b: (V3, V3), _ pal: Pal, top: Pal? = nil, shadow: Bool = true, extra: ((Canvas, V3, V3) -> Void)? = nil) {
            let lo = b.0, hi = b.1
            add(b) { c in
                let lf = Shape.poly([tp(lo.x, hi.y, lo.z), tp(hi.x, hi.y, lo.z), tp(hi.x, hi.y, hi.z), tp(lo.x, hi.y, hi.z)])
                let rf = Shape.poly([tp(hi.x, hi.y, lo.z), tp(hi.x, lo.y, lo.z), tp(hi.x, lo.y, hi.z), tp(hi.x, hi.y, hi.z)])
                let tf = Shape.poly([tp(lo.x, lo.y, hi.z), tp(hi.x, lo.y, hi.z), tp(hi.x, hi.y, hi.z), tp(lo.x, hi.y, hi.z)])
                c.shade(lf, pal.darker(0.2), highlight: 0.15, shadow: 0.3, lightDir: P(0.3, 1))
                c.shade(rf, pal, highlight: 0.35, shadow: 0.25, lightDir: P(0.6, 1))
                c.shade(tf, top ?? pal.lighter(0.12), highlight: 0.35, shadow: 0.15)
                extra?(c, lo, hi)
            }
            if shadow { shadows.append(boxShadow(lo, hi)) }
        }

        /// Shadow of a box: hull of its footprint and its top face pushed down-left by its height.
        func boxShadow(_ lo: V3, _ hi: V3) -> CGPath {
            var pts: [CGPoint] = []
            let s = shadowPerZ * hi.z, s0 = shadowPerZ * lo.z
            for (x, y) in [(lo.x, lo.y), (hi.x, lo.y), (hi.x, hi.y), (lo.x, hi.y)] {
                pts.append(tp(x, y) + s)
                pts.append(tp(x, y) + s0)
            }
            return Shape.poly(hull(pts))
        }

        func render(_ c: Canvas) {
            for i in order() { parts[i].draw(c) }
        }

        func paintShadow(_ c: Canvas) {
            if !softShadows.isEmpty { Bake.castShadow(c, Shape.union(softShadows), opacity: 0.13, blur: 1.8) }
            Bake.castShadow(c, Shape.union(shadows), opacity: 0.28, blur: 1.3)
        }

        /// -1: a is behind b, 1: b is behind a, 0: undecided (overlapping volumes).
        static func cmp(_ a: Part, _ b: Part) -> Int {
            let e: CGFloat = 0.01
            if a.hi.x <= b.lo.x + e { return -1 }
            if b.hi.x <= a.lo.x + e { return 1 }
            if a.hi.y <= b.lo.y + e { return -1 }
            if b.hi.y <= a.lo.y + e { return 1 }
            if a.hi.z <= b.lo.z + e { return -1 }
            if b.hi.z <= a.lo.z + e { return 1 }
            return 0
        }

        func order() -> [Int] {
            let n = parts.count
            var succ = Array(repeating: [Int](), count: n)
            var indeg = [Int](repeating: 0, count: n)
            for i in 0..<n {
                for j in (i + 1)..<n {
                    switch Scene.cmp(parts[i], parts[j]) {
                    case -1: succ[i].append(j); indeg[j] += 1
                    case 1: succ[j].append(i); indeg[i] += 1
                    default: break
                    }
                }
            }
            func key(_ i: Int) -> CGFloat {
                let p = parts[i]
                return (p.lo.x + p.hi.x + p.lo.y + p.hi.y) * 0.5 + (p.lo.z + p.hi.z) * 0.01
            }
            var done = [Bool](repeating: false, count: n)
            var out: [Int] = []
            while out.count < n {
                var pick = -1
                for i in 0..<n where !done[i] && indeg[i] == 0 {
                    if pick < 0 || key(i) < key(pick) { pick = i }
                }
                if pick < 0 {   // cycle: break it at the farthest remaining part
                    for i in 0..<n where !done[i] { if pick < 0 || key(i) < key(pick) { pick = i } }
                }
                done[pick] = true
                out.append(pick)
                for j in succ[pick] { indeg[j] -= 1 }
            }
            return out
        }
    }

    /// Convex hull (monotone chain), consistent winding so hulls can be unioned with non-zero fill.
    static func hull(_ pts: [CGPoint]) -> [CGPoint] {
        let s = pts.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        guard s.count > 2 else { return s }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for p in s {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        for p in s.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    /// Vertical cylinder at tile point (x, y): side band plus elliptical top.
    static func cylinder(_ c: Canvas, x: CGFloat, y: CGFloat, r: CGFloat, z0: CGFloat, z1: CGFloat, pal: Pal, top: Pal? = nil, rings: RGBA? = nil) {
        let g = tp(x, y)
        let rx = r * 1.264, ry = r * 0.632
        let side = CGMutablePath()
        side.addEllipse(in: CGRect(x: g.x - rx, y: g.y + z0 - ry, width: rx * 2, height: ry * 2))
        side.addRect(CGRect(x: g.x - rx, y: g.y + z0, width: rx * 2, height: z1 - z0))
        c.shade(side, pal, highlight: 0.35, shadow: 0.35, lightDir: P(1, 0.15))
        let tf = Shape.ellipse(g + P(0, z1), rx, ry)
        c.shade(tf, top ?? pal.lighter(0.15), highlight: 0.35, shadow: 0.15)
        if let rings {
            c.stroke(Shape.ellipse(g + P(0, z1), rx * 0.62, ry * 0.62), rings, 0.3)
            c.stroke(Shape.ellipse(g + P(0, z1), rx * 0.3, ry * 0.3), rings, 0.3)
        }
    }

    static func cylinderShadow(x: CGFloat, y: CGFloat, r: CGFloat, z: CGFloat) -> CGPath {
        let g = tp(x, y)
        var pts: [CGPoint] = []
        for i in 0..<16 {
            let a = CGFloat(i) / 16 * 2 * .pi
            let q = g + P(cos(a) * r * 1.264, sin(a) * r * 0.632)
            pts.append(q); pts.append(q + shadowPerZ * z)
        }
        return Shape.poly(hull(pts))
    }

    static func seating(_ scene: Scene, size: CGSize, origin: CGPoint, soften: CGFloat = 0.35) -> SpriteImage {
        Bake.scenery(size: size, origin: origin, soften: soften, shadow: { c in scene.paintShadow(c) }) { c in scene.render(c) }
    }

    /// Plank seams along `a` on the top face of a local box.
    static func planks(_ c: Canvas, _ t: Turn, a0: CGFloat, a1: CGFloat, bs: [CGFloat], z: CGFloat, col: RGBA) {
        for b in bs { c.stroke(Shape.curve([t.p(a0, b, z), t.p(a1, b, z)]), col, 0.3) }
    }

    // MARK: Picnic table

    static func picnicTable(rotation: Int) -> SpriteImage {
        let t = Turn(rotation)
        let s = Scene()
        let w = Pal(0xD2A574, 0xA87C52, 0x765638)
        let seam = hex(0x5A3E28, 0.45)
        let L: CGFloat = 11
        // A-frame legs (pairs splayed under each end)
        for a: CGFloat in [-8, 8] {
            for b: CGFloat in [-3.2, 2.2] {
                s.box(t.bounds(a - 0.6, a + 0.6, b, b + 1, 0, 7.2), w.darker(0.12))
            }
            for b: CGFloat in [-6.8, 5.8] {
                s.box(t.bounds(a - 0.5, a + 0.5, b, b + 1, 0, 4), w.darker(0.12))
            }
        }
        // benches on both long sides
        for b0: CGFloat in [-8.4, 5.2] {
            s.box(t.bounds(-L, L, b0, b0 + 3.2, 4, 4.9), w, top: w.lighter(0.12)) { c, _, _ in
                planks(c, t, a0: -L, a1: L, bs: [b0 + 1.6], z: 4.9, col: seam)
            }
        }
        // table top
        s.box(t.bounds(-L, L, -4.2, 4.2, 7.2, 8.4), w, top: w.lighter(0.16)) { c, _, _ in
            planks(c, t, a0: -L, a1: L, bs: [-2.1, 0, 2.1], z: 8.4, col: seam)
        }
        return seating(s, size: CGSize(width: 46, height: 34), origin: P(23, 15))
    }

    // MARK: Café table

    static func cafeTable(rotation: Int) -> SpriteImage {
        let t = Turn(rotation)
        let s = Scene()
        let teal = Pal(0x6CC8C0, 0x35A097, 0x1E6E68)
        let cream = Pal(0xFFF8EA, 0xF2E6CE, 0xC8B696)
        let metal = Pal(0x5E6A70, 0x3E474C, 0x262C30)
        // chairs at both ends, facing the table (backrest on the outer side)
        for side: CGFloat in [-1, 1] {
            let a0: CGFloat = side < 0 ? -9.6 : 6.4
            for (da, db) in [(0.2, -1.7), (2.6, -1.7), (0.2, 1.1), (2.6, 1.1)] as [(CGFloat, CGFloat)] {
                s.box(t.bounds(a0 + da, a0 + da + 0.6, db, db + 0.6, 0, 4.4), metal, shadow: true)
            }
            s.box(t.bounds(a0, a0 + 3.4, -1.9, 1.9, 4.4, 5.1), teal, top: teal.lighter(0.15))
            let ab: CGFloat = side < 0 ? a0 : a0 + 2.8
            s.box(t.bounds(ab, ab + 0.6, -1.9, 1.9, 5.1, 9.6), teal) { c, lo, hi in
                // a cut-out heart-ish hole hint: lighter rail
                _ = (lo, hi)
            }
        }
        // pedestal table
        s.add(t.bounds(-1.2, 1.2, -1.2, 1.2, 0, 7.9)) { c in
            cylinder(c, x: 0, y: 0, r: 2.2, z0: 0, z1: 0.6, pal: metal)
            c.shade(Shape.limb(tp(0, 0, 0.5), tp(0, 0, 7.9), 1.0, 1.0), metal, highlight: 0.4, shadow: 0.2)
        }
        s.shadows.append(cylinderShadow(x: 0, y: 0, r: 4.4, z: 8.6))
        s.add(t.bounds(-4.4, 4.4, -4.4, 4.4, 7.9, 8.7)) { c in
            cylinder(c, x: 0, y: 0, r: 4.4, z0: 7.9, z1: 8.7, pal: cream, top: cream.lighter(0.1))
            // a little vase with a flower
            c.shade(Shape.roundRect(CGRect(x: -0.7, y: 8.7, width: 1.4, height: 2.2), 0.6), Pal(0x9FD8D2, 0x5FB4AC, 0x35807A), highlight: 0.4, shadow: 0.2)
            c.stroke(Shape.curve([P(0, 10.6), P(0.3, 12)]), hex(0x5A9A50), 0.4)
            c.fill(Shape.circle(P(0.3, 12.2), 0.8), hex(0xF2C14E))
        }
        // parasol pole + canopy
        let zc: CGFloat = 24
        s.add(t.bounds(-0.5, 0.5, -0.5, 0.5, 8.7, zc)) { c in
            c.shade(Shape.limb(tp(0, 0, 8.7), tp(0, 0, zc + 2), 0.9, 0.8), Pal(0xF4F0EA, 0xD8D0C4, 0x9A9286), highlight: 0.4, shadow: 0.2)
        }
        let R: CGFloat = 11.5
        s.add((V3(x: -R, y: -R, z: zc), V3(x: R, y: R, z: zc + 4))) { c in
            parasol(c, top: tp(0, 0, zc), R: R, colors: (hex(0x3FA8A0), hex(0xFFF6E4)), n: 8)
        }
        s.softShadows.append(ellipsePoly(tp(0, 0) + shadowPerZ * zc, R * 1.264, R * 0.632))
        return seating(s, size: CGSize(width: 52, height: 50), origin: P(28, 13))
    }

    // MARK: Shade bench (bench under a vine pergola)

    static func shadeBench(rotation: Int) -> SpriteImage {
        let t = Turn(rotation)
        let s = Scene()
        let w = Pal(0xC79A6B, 0x9C744E, 0x6E5036)
        let post = Pal(0xEFE6D6, 0xD6C8B0, 0x9E8E74)
        let L: CGFloat = 9.5
        // bench: iron legs, slatted seat, two-rail backrest at the back (-b)
        for a: CGFloat in [-7.5, 7.5] {
            s.box(t.bounds(a - 0.5, a + 0.5, 1.0, 1.8, 0, 4), iron)
            s.box(t.bounds(a - 0.5, a + 0.5, -2.6, -1.8, 0, 9.8), iron)
        }
        s.box(t.bounds(-L, L, -1.8, 2.0, 4, 4.8), w, top: w.lighter(0.15)) { c, _, _ in
            planks(c, t, a0: -L, a1: L, bs: [-0.5, 0.75], z: 4.8, col: hex(0x5A3E28, 0.4))
        }
        for (z0, z1) in [(6.0, 7.4), (8.2, 9.6)] as [(CGFloat, CGFloat)] {
            s.box(t.bounds(-L, L, -2.6, -1.9, z0, z1), w, shadow: true)
        }
        // pergola: four posts, two beams along the bench, rafters across, vine on top
        let PA: CGFloat = 12, PB: CGFloat = 5
        let zt: CGFloat = 18
        for a in [-PA, PA] {
            for b in [-PB, PB] {
                s.box(t.bounds(a - 0.8, a + 0.8, b - 0.8, b + 0.8, 0, zt), post)
            }
        }
        for b in [-PB, PB] {
            s.box(t.bounds(-PA - 2, PA + 2, b - 0.7, b + 0.7, zt, zt + 1.4), post.lighter(0.05), shadow: false)
        }
        var rafters: [CGPath] = []
        for i in 0..<7 {
            let a = -PA + CGFloat(i) * (2 * PA / 6)
            let bb = t.bounds(a - 0.55, a + 0.55, -PB - 1.8, PB + 1.8, zt + 1.4, zt + 2.4)
            s.box(bb, post, shadow: false)
            rafters.append(Shape.poly(hull([tp(bb.0.x, bb.0.y), tp(bb.1.x, bb.0.y), tp(bb.1.x, bb.1.y), tp(bb.0.x, bb.1.y)].map { $0 + shadowPerZ * (zt + 2) })))
        }
        // vine leaves draped over the rafters (drawn last: highest)
        s.add((V3(x: -20, y: -20, z: zt + 2.4), V3(x: 20, y: 20, z: zt + 5))) { c in
            var rng = RNG("pergola-vine")
            let fol = Pal(0xB8D890, 0x78A85E, 0x3E6E36)
            // a trailing strand down one front post
            let pp = t.p(PA, PB, 0)
            for k in 0..<7 {
                let q = t.p(PA, PB, zt + 1 - CGFloat(k) * 2.2) + P(rng.range(-1.2, 1.2), 0)
                c.shade(Shape.ellipse(q, 1.4, 1.1, rotation: rng.range(-0.6, 0.6)), fol, highlight: 0.35, shadow: 0.2)
            }
            _ = pp
            for _ in 0..<44 {
                let a = rng.range(-PA - 1, PA + 1), b = rng.range(-PB - 1.4, PB + 1.4)
                let q = t.p(a, b, zt + 2.6)
                let r = rng.range(1.0, 1.9)
                let col = rng.unit() < 0.5 ? fol : fol.lighter(0.12)
                c.shade(Shape.ellipse(q, r, r * 0.7, rotation: rng.range(-0.5, 0.5)), col, highlight: 0.35, shadow: 0.25)
            }
            for _ in 0..<5 {   // a few blossoms
                let q = t.p(rng.range(-PA, PA), rng.range(-PB, PB), zt + 3.2)
                c.fill(Shape.circle(q, 0.6), hex(0xF6A6BE))
            }
        }
        // canopy shade on the ground: soft, slightly dappled
        let roof = t.bounds(-PA - 1.5, PA + 1.5, -PB - 1.6, PB + 1.6, 0, 0)
        s.softShadows.append(Shape.poly(hull([tp(roof.0.x, roof.0.y), tp(roof.1.x, roof.0.y), tp(roof.1.x, roof.1.y), tp(roof.0.x, roof.1.y)].map { $0 + shadowPerZ * (zt + 2.5) })))
        s.softShadows.append(contentsOf: rafters)
        return seating(s, size: CGSize(width: 56, height: 52), origin: P(29, 15))
    }

    // MARK: Log seat

    static func logSeat(rotation: Int) -> SpriteImage {
        let t = Turn(rotation)
        let s = Scene()
        let bark = Pal(0x9A7656, 0x6E5038, 0x4A3424)
        let grain = Pal(0xF2DCAE, 0xDDBB84, 0xAE8A56)
        // two short stump legs
        for a: CGFloat in [-6, 6] {
            let p = t.tile(a, 0)
            s.add(t.bounds(a - 2.2, a + 2.2, -2.2, 2.2, 0, 2.0)) { c in
                cylinder(c, x: p.x, y: p.y, r: 2.2, z0: 0, z1: 2.0, pal: bark, top: grain.darker(0.1), rings: hex(0x9C764A, 0.6))
            }
            s.shadows.append(cylinderShadow(x: p.x, y: p.y, r: 2.2, z: 2.0))
        }
        // a round log (axis at z0) with its top sawn flat at zt
        let L: CGFloat = 10, R: CGFloat = 3.2, z0: CGFloat = 4.9, zt: CGFloat = 6.3
        let th0 = asin((zt - z0) / R), W = R * cos(th0)
        // cross-section below the cut, from the back edge round the bottom to the front edge
        func section(_ f: CGFloat) -> [(CGFloat, CGFloat)] {
            (0...14).map { k in
                let th = (.pi - th0) + (2 * .pi - (.pi - th0) + th0) * CGFloat(k) / 14   // pi-th0 ... 2pi+th0
                return (R * f * cos(th), z0 + R * f * sin(th))
            }
        }
        let lb = t.bounds(-L, L, -R, R, z0 - R, zt)
        s.add(lb) { c in
            var pts: [CGPoint] = []
            for end: CGFloat in [-L, L] { for (b, z) in section(1) { pts.append(t.p(end, b, z)) } }
            let body = Shape.poly(hull(pts))
            c.shade(body, bark, highlight: 0.3, shadow: 0.45, lightDir: P(0.45, 1))
            c.clipped(body) {
                var rng = RNG("logseat")
                for k in 0..<7 {
                    let th = -.pi / 2 + (CGFloat(k) - 3) * 0.32
                    let bb = R * cos(th), zz = z0 + R * sin(th)
                    c.stroke(Shape.curve([t.p(-L, bb, zz), t.p(-L * 0.2, bb + rng.range(-0.25, 0.25), zz), t.p(L, bb, zz)]), hex(0x2E1F14, 0.4), 0.35)
                }
                c.shade(Shape.ellipse(t.p(3, R * 0.95, z0 - 0.6), 1.0, 0.8), Pal(0x7A5A3E, 0x5A4028, 0x3A2818), highlight: 0.2, shadow: 0.3)
                c.blob(t.p(-4, R, z0 - 1), 2.5, 1.0, hex(0x7E9A4E, 0.35))   // a little moss
            }
            // flat sawn top
            let topF = Shape.poly([t.p(-L, -W, zt), t.p(L, -W, zt), t.p(L, W, zt), t.p(-L, W, zt)])
            c.shade(topF, grain, highlight: 0.4, shadow: 0.15)
            c.clipped(topF) {
                for bb: CGFloat in [-1.6, -0.4, 0.8, 1.9] {
                    c.stroke(Shape.curve([t.p(-L, bb, zt), t.p(0, bb + 0.25, zt), t.p(L, bb, zt)]), hex(0xA8804E, 0.45), 0.28)
                }
            }
            c.stroke(Shape.curve([t.p(-L, W, zt), t.p(L, W, zt)]), hex(0x5A4028, 0.45), 0.35)
            // the end that faces the viewer (+x or +y in tile space)
            let n = t.tile(1, 0)
            let end: CGFloat = (n.x + n.y) > 0 ? L : -L
            let cap = Shape.poly(section(1).map { t.p(end, $0.0, $0.1) })
            c.shade(cap, grain, highlight: 0.3, shadow: 0.3)
            for f: CGFloat in [0.7, 0.42, 0.15] {
                c.clipped(cap) {
                    c.stroke(Shape.curve((0...16).map { k in
                        let th = CGFloat(k) / 16 * 2 * .pi
                        return t.p(end, R * f * cos(th), z0 + R * f * sin(th))
                    }), hex(0x9C764A, 0.6), 0.28)
                }
            }
            c.stroke(cap, hex(0x4A3424, 0.7), 0.55)
        }
        s.shadows.append(s.boxShadow(lb.0, V3(x: lb.1.x, y: lb.1.y, z: zt)))
        return seating(s, size: CGSize(width: 40, height: 28), origin: P(21, 12))
    }
}
