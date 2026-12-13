import CoreGraphics
import Foundation

/// A bitmap drawing surface measured in points (y up), baked at `scale` pixels per point.
/// The coordinate origin is moved to `origin`, which is the sprite's anchor (usually the ground
/// contact point), so drawing code can work relative to the ground.
final class Canvas {
    let ctx: CGContext
    let scale: CGFloat
    let size: CGSize
    let origin: CGPoint
    let pixelWidth: Int
    let pixelHeight: Int

    /// Light direction in screen space (top-right), normalised.
    static let light = P(0.62, 0.78)

    init(size: CGSize, origin: CGPoint, scale: CGFloat = SpriteFactory.bakeScale) {
        self.size = size
        self.origin = origin
        self.scale = scale
        pixelWidth = max(1, Int((size.width * scale).rounded(.up)))
        pixelHeight = max(1, Int((size.height * scale).rounded(.up)))
        ctx = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
                        space: RGBA.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.setShouldAntialias(true)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: origin.x, y: origin.y)
    }

    /// Anchor in unit coordinates for SKSpriteNode.
    var anchor: CGPoint { CGPoint(x: origin.x / size.width, y: origin.y / size.height) }

    /// Rect of the whole canvas in local (origin-relative) coordinates.
    var bounds: CGRect { CGRect(x: -origin.x, y: -origin.y, width: size.width, height: size.height) }

    func image() -> CGImage { ctx.makeImage()! }

    // MARK: Basic fills

    func fill(_ path: CGPath, _ c: RGBA) {
        ctx.addPath(path)
        ctx.setFillColor(c.cg)
        ctx.fillPath()
    }

    func stroke(_ path: CGPath, _ c: RGBA, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.addPath(path)
        ctx.setStrokeColor(c.cg)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    /// Hairline used on inner character shapes (ears, near legs).
    func hairline(_ path: CGPath, alpha: CGFloat = 0.8, width: CGFloat = 0.35) {
        stroke(path, PostFX.outlineColor.alpha(alpha), width)
    }

    func clipped(_ path: CGPath, evenOdd: Bool = false, _ body: () -> Void) {
        ctx.saveGState()
        ctx.addPath(path)
        if evenOdd { ctx.clip(using: .evenOdd) } else { ctx.clip() }
        body()
        ctx.restoreGState()
    }

    func group(_ body: () -> Void) {
        ctx.saveGState()
        body()
        ctx.restoreGState()
    }

    // MARK: Soft painting

    /// Fill a path blurred by `blur` points (drawn via an off-canvas shadow, so it is soft-edged).
    func blurFill(_ path: CGPath, _ c: RGBA, blur: CGFloat) {
        let far = size.width * 2 + 200
        let t = ctx.ctm
        let k = sqrt(abs(t.a * t.d - t.b * t.c))
        ctx.saveGState()
        // The source is translated far off-canvas in user space; the shadow offset (device space) brings it back.
        ctx.setShadow(offset: CGSize(width: t.a * far, height: t.b * far), blur: blur * k * 2, color: c.cg)
        ctx.translateBy(x: -far, y: 0)
        ctx.addPath(path)
        ctx.setFillColor(hex(0x000000).cg)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Blurred stroke.
    func blurStroke(_ path: CGPath, _ c: RGBA, width: CGFloat, blur: CGFloat) {
        let stroked = path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4)
        blurFill(stroked, c, blur: blur)
    }

    /// Soft radial blob: colour at the centre fading to transparent at the ellipse edge.
    func blob(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ color: RGBA, rotation: CGFloat = 0, core: CGFloat = 0) {
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: rotation)
        ctx.scaleBy(x: rx, y: ry)
        let g = CGGradient(colorsSpace: RGBA.sRGB,
                           colors: [color.cg, color.cg, color.alpha(color.a * 0.45).cg, color.alpha(0).cg] as CFArray,
                           locations: [0, core, (1 + core) / 2, 1])!
        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        ctx.restoreGState()
    }

    /// Linear gradient over the current clip.
    func linear(_ colors: [RGBA], from a: CGPoint, to b: CGPoint, locations: [CGFloat]? = nil) {
        let g = CGGradient(colorsSpace: RGBA.sRGB, colors: colors.map { $0.cg } as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// Soft inner shadow: darkens the inside of `path` along the edges facing away from `offset`.
    /// `offset` points toward where the shadow should NOT be (e.g. toward the light).
    func innerShadow(_ path: CGPath, _ c: RGBA, offset: CGPoint, blur: CGFloat) {
        let box = path.boundingBoxOfPath.insetBy(dx: -40, dy: -40)
        let t = ctx.ctm
        let k = sqrt(abs(t.a * t.d - t.b * t.c))
        clipped(path) {
            ctx.setShadow(offset: CGSize(width: offset.x * k, height: offset.y * k), blur: blur * k * 2, color: c.cg)
            let outer = CGMutablePath()
            outer.addRect(box)
            outer.addPath(path)
            ctx.addPath(outer)
            ctx.setFillColor(c.alpha(1).cg)
            ctx.fillPath(using: .evenOdd)
        }
    }

    /// The core shading routine: smooth gradient from shadow (bottom-left) to light (top-right),
    /// a blurred highlight inside the silhouette, a soft inner shadow on the far side and
    /// optional warm rim light along the top edge.
    func shade(_ path: CGPath, _ pal: Pal, highlight: CGFloat = 0.55, shadow: CGFloat = 0.45,
               rim: CGFloat = 0, lightDir: CGPoint = Canvas.light, hlPos: CGPoint? = nil) {
        let bb = path.boundingBoxOfPath
        let c = P(bb.midX, bb.midY)
        let ext = max(bb.width, bb.height) * 0.5
        let a = c - P(lightDir.x * bb.width * 0.5, lightDir.y * bb.height * 0.5)
        let b = c + P(lightDir.x * bb.width * 0.5, lightDir.y * bb.height * 0.5)
        clipped(path) {
            linear([pal.dark, pal.mid, pal.mid, pal.light], from: a, to: b, locations: [0, 0.42, 0.58, 1])
            if highlight > 0 {
                let hp = hlPos ?? P(bb.midX + bb.width * 0.2, bb.midY + bb.height * 0.22)
                blob(hp, bb.width * 0.42, bb.height * 0.36, pal.light.lighter(0.25).alpha(highlight))
            }
        }
        if shadow > 0 {
            innerShadow(path, pal.dark.darker(0.25).alpha(shadow), offset: P(ext * 0.18 + 0.4, ext * 0.22 + 0.4), blur: ext * 0.35 + 0.4)
        }
        if rim > 0 {
            innerShadow(path, hex(0xFFF2D8, rim), offset: P(-0.25, -0.7), blur: 0.45)
        }
    }

    // MARK: Paper grain

    /// Warm paper-grain noise over everything drawn so far (keeps existing alpha).
    func grain(_ opacity: CGFloat = 0.11) {
        ctx.saveGState()
        ctx.setBlendMode(.sourceAtop)
        ctx.setAlpha(opacity)
        let tile = Grain.tile
        let tw = CGFloat(tile.width) / scale, th = CGFloat(tile.height) / scale
        ctx.draw(tile, in: CGRect(x: -origin.x, y: -origin.y, width: tw, height: th), byTiling: true)
        ctx.restoreGState()
    }
}

enum Grain {
    /// A 192px tile of warm-brown speckle noise with soft clumps.
    static let tile: CGImage = {
        let n = 192
        var rng = RNG(0xBEEF)
        var px = [UInt8](repeating: 0, count: n * n * 4)
        var vals = [CGFloat](repeating: 0, count: n * n)
        for i in 0..<(n * n) { vals[i] = rng.unit() }
        // light smoothing for clumpy, paper-like grain
        var sm = vals
        for y in 0..<n {
            for x in 0..<n {
                var s: CGFloat = 0
                for (dx, dy, w) in [(0, 0, 0.5), (1, 0, 0.125), (-1, 0, 0.125), (0, 1, 0.125), (0, -1, 0.125)] as [(Int, Int, CGFloat)] {
                    s += vals[((y + dy + n) % n) * n + (x + dx + n) % n] * w
                }
                sm[y * n + x] = s
            }
        }
        for i in 0..<(n * n) {
            let v = sm[i]
            let a = max(0, min(1, (v - 0.35) * 2.2))
            let r: CGFloat = 0.42, g: CGFloat = 0.30, b: CGFloat = 0.18
            px[i * 4 + 0] = UInt8(r * a * 255)
            px[i * 4 + 1] = UInt8(g * a * 255)
            px[i * 4 + 2] = UInt8(b * a * 255)
            px[i * 4 + 3] = UInt8(a * 255)
        }
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: RGBA.sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }()
}
