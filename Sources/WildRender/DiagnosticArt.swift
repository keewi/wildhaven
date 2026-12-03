#if DEBUG
import AppKit
import SpriteKit
import WildArt
import WildCore

/// Debug-only stand-in sprites that make geometry obvious in snapshots: terrain diamonds in distinct colours,
/// fence panels drawn exactly along their diamond edge, objects as iso boxes, characters as outlined capsules
/// with a "nose" on the right (so mirroring is visible). Sizes follow docs/ART_DIRECTION.md.
enum DiagnosticArt {
    private static var cache: [SpriteKey: SpriteImage] = [:]

    static func sprite(_ key: SpriteKey) -> SpriteImage? {
        if let s = cache[key] { return s }
        let s: SpriteImage
        switch key {
        case .terrain(let t, let v): s = terrain(t, v)
        case .fence(let type, let side, let damaged): s = fence(type, side, damaged)
        case .gate(let type, let side): s = fence(type, side, false)
        case .object(let id), .turnedObject(let id, _): s = object(id)
        case .animal(let sp, let pose, let frame, let baby, _): s = animal(sp, pose, frame, baby)
        case .person(let kind, let pose, let frame): s = person(kind, pose, frame)
        case .litter(let k):
            s = bake(CGSize(width: 8, height: 5), anchor: CGPoint(x: 0.5, y: 0.5)) { c, sz in
                c.setFillColor((k == .trash ? Palette.rgb(0xE8E8F0) : Palette.rgb(0x6B4E37)).cgColor)
                c.fillEllipse(in: CGRect(origin: .zero, size: sz))
            }
        case .icon: return nil
        }
        cache[key] = s
        return s
    }

    private static func bake(_ size: CGSize, anchor: CGPoint, _ draw: (CGContext, CGSize) -> Void) -> SpriteImage {
        let sc: CGFloat = 3
        let ctx = CGContext(data: nil, width: Int(size.width * sc), height: Int(size.height * sc), bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: sc, y: sc)
        draw(ctx, size)
        let img = ctx.makeImage()!
        return SpriteImage(texture: SKTexture(cgImage: img), cgImage: img, size: size, anchor: anchor)
    }

    private static func terrain(_ t: Terrain, _ v: Int) -> SpriteImage {
        let base: UInt32
        switch t {
        case .grass: base = 0xA9C48A
        case .savanna: base = 0xE3D59A
        case .dirt: base = 0xC9A27A
        case .sand: base = 0xF0E0BE
        case .rock: base = 0xA39C90
        case .snow: base = 0xF0F3F6
        case .water: base = 0x8DBACB
        case .path: base = 0xEAD8B0
        }
        return bake(CGSize(width: 64, height: 32), anchor: CGPoint(x: 0.5, y: 0.5)) { c, s in
            let shade = CGFloat(v) * 0.025
            c.addPath(HelperTextures.diamondPath(CGRect(origin: .zero, size: s)))
            c.setFillColor(Palette.rgb(base).blended(withFraction: shade, of: .black)!.cgColor)
            c.fillPath()
            c.addPath(HelperTextures.diamondPath(CGRect(origin: .zero, size: s).insetBy(dx: 0.5, dy: 0.25)))
            c.setStrokeColor(NSColor(white: 0, alpha: 0.08).cgColor)
            c.setLineWidth(0.5)
            c.strokePath()
        }
    }

    /// Canvas x ∈ [-18, 18], y ∈ [-10, 26]; the edge midpoint is the origin (the anchor).
    private static func fence(_ type: FenceType, _ side: EdgeSide, _ damaged: Bool) -> SpriteImage {
        let h: CGFloat = type == .stone ? 14 : (type == .glass ? 16 : 12)
        let color: NSColor
        switch type {
        case .wood: color = Palette.rgb(0x94735A)
        case .chainLink: color = Palette.rgb(0x9AA3AA)
        case .stone: color = Palette.rgb(0xA39C90)
        case .glass: color = Palette.rgb(0xA8D8E8, 0.75)
        }
        return bake(CGSize(width: 36, height: 36), anchor: CGPoint(x: 0.5, y: 10.0 / 36)) { c, _ in
            c.translateBy(x: 18, y: 10)
            // North = top-right diamond edge (runs down-right); west = top-left edge (runs down-left).
            let a = side == .north ? CGPoint(x: -16, y: 8) : CGPoint(x: 16, y: 8)
            let b = side == .north ? CGPoint(x: 16, y: -8) : CGPoint(x: -16, y: -8)
            let p = CGMutablePath()
            p.addLines(between: [a, b, CGPoint(x: b.x, y: b.y + h * (damaged ? 0.5 : 1)), CGPoint(x: a.x, y: a.y + h)])
            p.closeSubpath()
            c.addPath(p)
            c.setFillColor((damaged ? color.blended(withFraction: 0.4, of: .gray)! : color).cgColor)
            c.fillPath()
            c.addPath(p)
            c.setStrokeColor(Palette.rgb(0x3A2A1D).cgColor)
            c.setLineWidth(0.8)
            c.strokePath()
            c.setFillColor(NSColor.red.cgColor)  // ground-midpoint marker
            c.fillEllipse(in: CGRect(x: -1.2, y: -1.2, width: 2.4, height: 2.4))
        }
    }

    private static func box(width: CGFloat, height: CGFloat, top: NSColor, left: NSColor, right: NSColor) -> SpriteImage {
        let hw = width / 2, hh = width / 4
        let size = CGSize(width: width + 2, height: height + hh * 2 + 2)
        return bake(size, anchor: CGPoint(x: 0.5, y: (hh + 1) / size.height)) { c, s in
            c.translateBy(x: s.width / 2, y: hh + 1)
            let l = CGMutablePath(); l.addLines(between: [CGPoint(x: -hw, y: 0), CGPoint(x: 0, y: -hh), CGPoint(x: 0, y: height - hh), CGPoint(x: -hw, y: height)]); l.closeSubpath()
            let r = CGMutablePath(); r.addLines(between: [CGPoint(x: 0, y: -hh), CGPoint(x: hw, y: 0), CGPoint(x: hw, y: height), CGPoint(x: 0, y: height - hh)]); r.closeSubpath()
            let t = CGMutablePath(); t.addLines(between: [CGPoint(x: -hw, y: height), CGPoint(x: 0, y: height - hh), CGPoint(x: hw, y: height), CGPoint(x: 0, y: height + hh)]); t.closeSubpath()
            for (p, col) in [(l, left), (r, right), (t, top)] {
                c.addPath(p); c.setFillColor(col.cgColor); c.fillPath()
                c.addPath(p); c.setStrokeColor(NSColor(white: 0, alpha: 0.5).cgColor); c.setLineWidth(0.5); c.strokePath()
            }
        }
    }

    private static func object(_ id: String) -> SpriteImage {
        let cat = ObjectCatalog.def(id)?.category ?? .scenery
        let tree = ["acacia", "oak", "pine", "palm"].contains(id)
        let (w, h, col): (CGFloat, CGFloat, UInt32) = {
            if tree { return (22, 50, 0x6E9A58) }
            switch cat {
            case .foodStand, .drinkStand, .giftShop, .restroom, .entrance: return (44, 34, 0xC98F6A)
            case .shelter: return (40, 24, 0x8E8676)
            case .bench, .trashCan: return (16, 8, 0x6B4E37)
            default: return (22, 12, 0x82A96C)
            }
        }()
        let c = Palette.rgb(col)
        return box(width: w, height: h, top: c.blended(withFraction: 0.3, of: .white)!,
                   left: c.blended(withFraction: 0.25, of: .black)!, right: c)
    }

    private static func capsule(_ size: CGSize, _ color: NSColor, lowered: CGFloat = 0, bob: CGFloat = 0) -> SpriteImage {
        let canvas = CGSize(width: size.width + 6, height: size.height + 3)
        return bake(canvas, anchor: CGPoint(x: 0.5, y: 1.5 / canvas.height)) { c, s in
            let body = CGRect(x: 3, y: 1.5 + bob, width: size.width, height: size.height * (1 - lowered))
            let p = CGPath(roundedRect: body, cornerWidth: min(body.width, body.height) / 2.2, cornerHeight: min(body.width, body.height) / 2.2, transform: nil)
            c.addPath(p); c.setFillColor(color.cgColor); c.fillPath()
            c.addPath(p); c.setStrokeColor(Palette.rgb(0x111111).cgColor); c.setLineWidth(0.9); c.strokePath()
            // Nose on the right = facing right.
            let n = CGMutablePath()
            n.addLines(between: [CGPoint(x: body.maxX - 1, y: body.maxY - body.height * 0.25 - 3),
                                 CGPoint(x: s.width, y: body.maxY - body.height * 0.25),
                                 CGPoint(x: body.maxX - 1, y: body.maxY - body.height * 0.25 + 3)])
            c.addPath(n); c.setFillColor(Palette.rgb(0x111111).cgColor); c.fillPath()
            c.setFillColor(NSColor.red.cgColor)  // ground anchor marker
            c.fillEllipse(in: CGRect(x: s.width / 2 - 1.2, y: 0.3, width: 2.4, height: 2.4))
        }
    }

    private static func animal(_ sp: String, _ pose: AnimalPose, _ frame: Int, _ baby: Bool) -> SpriteImage {
        var (size, col): (CGSize, UInt32) = {
            switch sp {
            case "elephant": return (CGSize(width: 44, height: 30), 0xA8A3A4)
            case "giraffe": return (CGSize(width: 22, height: 48), 0xE2B26A)
            case "lion": return (CGSize(width: 30, height: 18), 0xC99A55)
            case "zebra": return (CGSize(width: 30, height: 22), 0xEDEDED)
            case "penguin": return (CGSize(width: 8, height: 12), 0x3E4A56)
            case "hippo": return (CGSize(width: 40, height: 20), 0xA0808E)
            case "kangaroo": return (CGSize(width: 18, height: 26), 0xD49866)
            case "flamingo": return (CGSize(width: 12, height: 26), 0xF7A0AE)
            case "polarBear": return (CGSize(width: 36, height: 22), 0xEFE7D5)
            default: return (CGSize(width: 24, height: 18), 0xCC66AA)
            }
        }()
        if baby { size = CGSize(width: size.width * 0.6, height: size.height * 0.6) }
        let lowered: CGFloat = pose == .sleep ? 0.45 : (pose == .swim ? 0.55 : (pose == .eat ? 0.15 : 0))
        return capsule(size, Palette.rgb(col), lowered: lowered, bob: pose == .walk ? CGFloat(frame % 2) : 0)
    }

    private static func person(_ kind: PersonKind, _ pose: PersonPose, _ frame: Int) -> SpriteImage {
        let col: NSColor
        switch kind {
        case .guest(let look): col = NSColor(hue: CGFloat(look) / 8, saturation: 0.6, brightness: 0.85, alpha: 1)
        case .staff(let r): col = r == .keeper ? Palette.rgb(0x6B7A3A) : Palette.rgb(0x3D63A8)
        }
        return capsule(CGSize(width: 6, height: pose == .sit ? 9 : 14), col, bob: pose == .walk ? CGFloat(frame % 2) : 0)
    }
}

extension RenderDebug {
    /// Use diagnostic geometry sprites instead of SpriteFactory (affects scenes created afterwards).
    public static func useDiagnosticArt(_ on: Bool) {
        Sprites.override = on ? { DiagnosticArt.sprite($0) } : nil
    }
}
#endif
