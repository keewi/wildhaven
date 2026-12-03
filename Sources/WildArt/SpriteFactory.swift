import AppKit
import SpriteKit
import WildCore

/// A baked sprite: the texture plus how to place it.
public struct SpriteImage {
    public let texture: SKTexture
    public let cgImage: CGImage
    /// Size in points at zoom 1 (the texture itself is baked at `SpriteFactory.bakeScale`).
    public let size: CGSize
    /// SKSpriteNode anchor point (0...1). For ground-standing things this is the point that touches the ground.
    public let anchor: CGPoint

    public init(texture: SKTexture, cgImage: CGImage, size: CGSize, anchor: CGPoint) {
        self.texture = texture
        self.cgImage = cgImage
        self.size = size
        self.anchor = anchor
    }
}

/// Produces every sprite in the game procedurally, in the Wildhaven art style (see docs/ART_DIRECTION.md).
/// STUB: the Art team replaces the internals; the public API must stay the same.
public final class SpriteFactory {
    public static let shared = SpriteFactory()
    /// Sprites are baked at 3× so they stay crisp on Retina screens and when zoomed in.
    public static let bakeScale: CGFloat = 3

    private var cache: [SpriteKey: SpriteImage] = [:]

    public init() {}

    public func sprite(_ key: SpriteKey) -> SpriteImage {
        if let s = cache[key] { return s }
        let s = makePlaceholder(key)
        cache[key] = s
        return s
    }

    /// Bake commonly used sprites ahead of time. `progress` is called with 0...1.
    public func preload(progress: ((Double) -> Void)? = nil) {
        progress?(1)
    }

    /// Convenience for SwiftUI/AppKit palettes.
    public func nsImage(_ key: SpriteKey) -> NSImage {
        let s = sprite(key)
        return NSImage(cgImage: s.cgImage, size: s.size)
    }

    private func makePlaceholder(_ key: SpriteKey) -> SpriteImage {
        let size: CGSize
        let anchor: CGPoint
        switch key {
        case .terrain: size = CGSize(width: 64, height: 32); anchor = CGPoint(x: 0.5, y: 0.5)
        case .fence: size = CGSize(width: 34, height: 36); anchor = CGPoint(x: 0.5, y: 0.25)
        case .icon: size = CGSize(width: 24, height: 24); anchor = CGPoint(x: 0.5, y: 0.5)
        case .litter: size = CGSize(width: 8, height: 6); anchor = CGPoint(x: 0.5, y: 0.5)
        default: size = CGSize(width: 32, height: 32); anchor = CGPoint(x: 0.5, y: 0.1)
        }
        let s = SpriteFactory.bakeScale
        let w = Int(size.width * s), h = Int(size.height * s)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(NSColor.systemPink.withAlphaComponent(0.6).cgColor)
        if case .terrain = key {
            ctx.move(to: CGPoint(x: w / 2, y: h)); ctx.addLine(to: CGPoint(x: w, y: h / 2))
            ctx.addLine(to: CGPoint(x: w / 2, y: 0)); ctx.addLine(to: CGPoint(x: 0, y: h / 2)); ctx.closePath(); ctx.fillPath()
        } else {
            ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let img = ctx.makeImage()!
        let tex = SKTexture(cgImage: img)
        return SpriteImage(texture: tex, cgImage: img, size: size, anchor: anchor)
    }
}
