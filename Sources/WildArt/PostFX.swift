import CoreGraphics
import CoreImage
import Foundation

/// Post-processing shared by every sprite so the two looks (soft scenery, outlined characters)
/// are applied consistently.
enum PostFX {
    static let ci: CIContext = CIContext(options: [
        .workingColorSpace: RGBA.sRGB,
        .outputColorSpace: RGBA.sRGB,
        .cacheIntermediates: false,
    ])

    // Character look (ART_DIRECTION.md "Characters").
    static var outlineColor = hex(0x5E544B)          // also used for inner hairlines (Canvas.hairline)
    static var outlineWidth: CGFloat = 0.40          // visible outline at 1×, points
    static let dropShadowColor = hex(0x1A1410)
    static let dropShadowOffset = CGPoint(x: -2.6, y: -2.4)
    static let dropShadowBlur: CGFloat = 1.5
    static let dropShadowOpacity: CGFloat = 0.42
    static let rimColor = hex(0xFFF2D8)

    private static func solid(_ c: RGBA) -> CIImage { CIImage(color: CIColor(cgColor: c.cg)) }

    private static func masked(_ c: RGBA, by mask: CIImage) -> CIImage {
        solid(c).applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(),
            kCIInputMaskImageKey: mask,
        ]).cropped(to: mask.extent)
    }

    private static func render(_ img: CIImage, w: Int, h: Int) -> CGImage {
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        return ci.createCGImage(img.cropped(to: rect), from: rect, format: .RGBA8, colorSpace: RGBA.sRGB)!
    }

    /// Outline + drop shadow + warm rim light, applied to a character's alpha silhouette.
    /// - Parameters:
    ///   - body: the painted character (nothing else on it).
    ///   - under: optional layer drawn beneath everything (contact shadow).
    ///   - over: optional layer drawn on top, without outline (e.g. water ripples).
    static func character(body: CGImage, under: CGImage?, over: CGImage?, scale: CGFloat,
                          outline: CGFloat = outlineWidth, shadowScale: CGFloat = 1,
                          shadowOpacity: CGFloat = dropShadowOpacity, rim: CGFloat = 0.65) -> CGImage {
        let w = body.width, h = body.height
        var b = CIImage(cgImage: body)

        // Warm rim light: the sliver of silhouette exposed when it is shifted down a touch.
        if rim > 0 {
            let shifted = b.transformed(by: CGAffineTransform(translationX: -0.25 * scale, y: -0.75 * scale))
            let edge = b.applyingFilter("CISourceOutCompositing", parameters: [kCIInputBackgroundImageKey: shifted])
            let rimLayer = masked(rimColor.alpha(rim), by: edge)
                .applyingGaussianBlur(sigma: Double(0.35 * scale))
            b = rimLayer.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: b])
        }

        let dilated = b.applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: outline * scale])
        let outlineLayer = masked(outlineColor, by: dilated)
        let shadow = masked(dropShadowColor.alpha(shadowOpacity), by: dilated)
            .transformed(by: CGAffineTransform(translationX: dropShadowOffset.x * scale * shadowScale,
                                               y: dropShadowOffset.y * scale * shadowScale))
            .applyingGaussianBlur(sigma: Double(dropShadowBlur * scale * 0.55 * max(shadowScale, 0.5)))

        var out = shadow
        if let under { out = out.composited(over: CIImage(cgImage: under)) }
        out = outlineLayer.composited(over: out)
        out = b.composited(over: out)
        if let over { out = CIImage(cgImage: over).composited(over: out) }
        return render(out, w: w, h: h)
    }

    /// Scenery look: no outline, softened edges (blur on the finished sprite), cast shadow beneath.
    static func scenery(body: CGImage, under: CGImage?, scale: CGFloat, soften: CGFloat) -> CGImage {
        let w = body.width, h = body.height
        var b = CIImage(cgImage: body)
        if soften > 0 {
            b = b.applyingGaussianBlur(sigma: Double(soften * scale * 0.5))
        }
        var out = b
        if let under { out = b.composited(over: CIImage(cgImage: under)) }
        return render(out, w: w, h: h)
    }
}
