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
///
/// Everything is painted with Core Graphics and finished with Core Image post-processing:
/// scenery gets softened edges and a cast shadow; characters get a thin outline, a soft drop shadow
/// and a warm rim light. Sprites are baked once and cached. Main thread only.
public final class SpriteFactory {
    public static let shared = SpriteFactory()
    /// Sprites are baked at 3× so they stay crisp on Retina screens and when zoomed in.
    /// (The icon tool raises it before baking anything, to paint sprites large enough for an app icon.)
    public static var bakeScale: CGFloat = 3

    /// The character outline (and inner hairlines). Set before baking; sprites already baked keep the old one.
    public static func setCharacterOutline(hex v: UInt32, width: CGFloat) {
        PostFX.outlineColor = hex(v)
        PostFX.outlineWidth = width
    }

    private var cache: [SpriteKey: SpriteImage] = [:]
    private var nsCache: [SpriteKey: NSImage] = [:]

    public init() {}

    public func sprite(_ key: SpriteKey) -> SpriteImage {
        if let s = cache[key] { return s }
        let s = bake(key)
        cache[key] = s
        return s
    }

    private var leftCache: [SpriteKey: SpriteImage] = [:]

    /// Optional extra (not required by the renderer contract): a character sprite pre-baked facing LEFT,
    /// with its drop shadow still falling down-left. Mirroring a right-facing sprite in the renderer also
    /// mirrors its baked drop shadow (down-right), so prefer this for animals and people that face left.
    /// For non-character keys it returns `sprite(key)`.
    public func sprite(_ key: SpriteKey, facingLeft: Bool) -> SpriteImage {
        guard facingLeft else { return sprite(key) }
        switch key {
        case .animal, .person: break
        default: return sprite(key)
        }
        if let s = leftCache[key] { return s }
        Bake.mirror = true
        defer { Bake.mirror = false }
        let s = bake(key)
        leftCache[key] = s
        return s
    }

    /// Bake commonly used sprites ahead of time. `progress` is called with 0...1.
    public func preload(progress: ((Double) -> Void)? = nil) {
        let keys = SpriteFactory.commonKeys
        progress?(0)
        for (i, k) in keys.enumerated() {
            _ = sprite(k)
            if i % 4 == 3 || i == keys.count - 1 { progress?(Double(i + 1) / Double(keys.count)) }
        }
    }

    /// Convenience for SwiftUI/AppKit palettes.
    public func nsImage(_ key: SpriteKey) -> NSImage {
        if let n = nsCache[key] { return n }
        let s = sprite(key)
        let n = NSImage(cgImage: s.cgImage, size: s.size)
        nsCache[key] = n
        return n
    }

    // MARK: - Key sets

    /// Terrain, fences, objects, icons and the adult stand/walk frames.
    static var commonKeys: [SpriteKey] {
        var keys: [SpriteKey] = []
        for t in Terrain.allCases { for v in 0..<4 { keys.append(.terrain(t, variant: v)) } }
        for f in FenceType.allCases {
            for s in EdgeSide.allCases {
                for d in [false, true] { keys.append(.fence(f, side: s, damaged: d)) }
                keys.append(.gate(f, side: s))
            }
        }
        for o in ObjectCatalog.all {
            keys.append(.object(o.id))
            if o.isRotatable { for r in 1...3 { keys.append(.turnedObject(o.id, rotation: r)) } }
        }
        for sp in SpeciesCatalog.all {
            keys.append(.animal(species: sp.id, pose: .stand, frame: 0, baby: false))
            for f in 0..<SpriteKey.walkFrames { keys.append(.animal(species: sp.id, pose: .walk, frame: f, baby: false)) }
        }
        for i in UIIcon.allCases { keys.append(.icon(i)) }
        for l in LitterKind.allCases { keys.append(.litter(l)) }
        return keys
    }

    /// Every sprite key the game can request.
    public static var allKeys: [SpriteKey] {
        var keys: [SpriteKey] = []
        for t in Terrain.allCases { for v in 0..<4 { keys.append(.terrain(t, variant: v)) } }
        for f in FenceType.allCases {
            for s in EdgeSide.allCases {
                for d in [false, true] { keys.append(.fence(f, side: s, damaged: d)) }
                keys.append(.gate(f, side: s))
            }
        }
        for o in ObjectCatalog.all {
            keys.append(.object(o.id))
            if o.isRotatable { for r in 1...3 { keys.append(.turnedObject(o.id, rotation: r)) } }
        }
        for sp in SpeciesCatalog.all {
            for baby in [false, true] {
                for pose in AnimalPose.allCases {
                    for f in 0..<SpriteKey.frameCount(pose) {
                        keys.append(.animal(species: sp.id, pose: pose, frame: f, baby: baby))
                        if sp.id == "lion" && !baby {
                            keys.append(.animal(species: sp.id, pose: pose, frame: f, baby: baby, female: true))
                        }
                    }
                }
            }
        }
        let kinds: [PersonKind] = (0..<8).map { .guest(look: $0) } + StaffRole.allCases.map { .staff($0) }
        for k in kinds {
            for pose in PersonPose.allCases {
                for f in 0..<SpriteKey.frameCount(pose) { keys.append(.person(k, pose: pose, frame: f)) }
            }
        }
        for l in LitterKind.allCases { keys.append(.litter(l)) }
        for i in UIIcon.allCases { keys.append(.icon(i)) }
        return keys
    }

    // MARK: - Baking

    private func bake(_ key: SpriteKey) -> SpriteImage {
        if let supplied = ArtOverrides.load(key) { return supplied }
        switch key {
        case let .terrain(t, variant):
            return TerrainArt.make(t, variant: variant)
        case let .fence(type, side, damaged):
            return FenceArt.make(type, side: side, damaged: damaged)
        case let .gate(type, side):
            return FenceArt.gate(type, side: side)
        case let .turnedObject(id, rotation):
            return ObjectArt.make(id, rotation: rotation)
        case let .object(id):
            return ObjectArt.make(id)
        case let .animal(species, pose, frame, baby, female):
            return AnimalArt.make(species, pose: pose, frame: frame, baby: baby, female: female)
        case let .person(kind, pose, frame):
            return PersonArt.make(kind, pose: pose, frame: frame)
        case let .litter(kind):
            return IconArt.litter(kind)
        case let .icon(icon):
            return IconArt.make(icon)
        }
    }
}

// MARK: - Bake helpers shared by the art files

enum Bake {
    /// When true, characters are painted mirrored (facing left) before post-processing.
    static var mirror = false

    static func finish(_ img: CGImage, size: CGSize, anchor: CGPoint) -> SpriteImage {
        let tex = SKTexture(cgImage: img)
        tex.filteringMode = .linear
        return SpriteImage(texture: tex, cgImage: img, size: size, anchor: anchor)
    }

    /// Scenery: paint `body`, soften it, and put a blurred cast shadow (painted by `shadow`) beneath.
    static func scenery(size: CGSize, origin: CGPoint, soften: CGFloat = 0.6, grain: CGFloat = 0.11,
                        shadow: ((Canvas) -> Void)? = nil, body: (Canvas) -> Void) -> SpriteImage {
        let c = Canvas(size: size, origin: origin)
        body(c)
        if grain > 0 { c.grain(grain) }
        var under: CGImage?
        if let shadow {
            let s = Canvas(size: size, origin: origin)
            shadow(s)
            under = s.image()
        }
        let img = PostFX.scenery(body: c.image(), under: under, scale: c.scale, soften: soften)
        return finish(img, size: size, anchor: c.anchor)
    }

    /// Characters: paint `body`, then outline + drop shadow + rim light. `contact` paints the contact
    /// shadow (beneath, no outline); `overlay` paints things on top without outline (water ripples).
    static func character(size: CGSize, origin: CGPoint, grain: CGFloat = 0.09, rim: CGFloat = 0.65,
                          shadowScale: CGFloat = 1, shadowOpacity: CGFloat = PostFX.dropShadowOpacity,
                          outline: CGFloat = PostFX.outlineWidth,
                          contact: ((Canvas) -> Void)? = nil, overlay: ((Canvas) -> Void)? = nil,
                          body: (Canvas) -> Void) -> SpriteImage {
        let origin = mirror ? P(size.width - origin.x, origin.y) : origin
        func canvas() -> Canvas {
            let c = Canvas(size: size, origin: origin)
            if mirror { c.ctx.scaleBy(x: -1, y: 1) }
            return c
        }
        let c = canvas()
        body(c)
        if grain > 0 { c.grain(grain) }
        var under: CGImage?, over: CGImage?
        if let contact {
            let s = canvas()
            contact(s)
            under = s.image()
        }
        if let overlay {
            let s = canvas()
            overlay(s)
            over = s.image()
        }
        let img = PostFX.character(body: c.image(), under: under, over: over, scale: c.scale, outline: outline,
                                   shadowScale: shadowScale, shadowOpacity: shadowOpacity, rim: rim)
        return finish(img, size: size, anchor: c.anchor)
    }

    /// Small dark blurred ellipse under feet.
    static func contactShadow(_ c: Canvas, at p: CGPoint = .zero, rx: CGFloat, ry: CGFloat, opacity: CGFloat = 0.35) {
        c.blurFill(Shape.ellipse(p, rx, ry), hex(0x1A1410, opacity), blur: max(0.6, ry * 0.6))
    }

    /// Scenery cast shadow: a blurred dark shape, already offset down-left by the caller.
    static func castShadow(_ c: Canvas, _ path: CGPath, opacity: CGFloat = 0.28, blur: CGFloat = 1.6) {
        c.blurFill(path, hex(0x2A2016, opacity), blur: blur)
    }
}
