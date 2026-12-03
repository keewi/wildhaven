import AppKit
import SpriteKit
import WildArt
import WildCore

/// Draws the ground: one sprite per tile, grouped into 16×16-tile chunks that are hidden when off-screen.
/// All terrain textures come from one SKTextureAtlas so the whole layer draws in a single batch.
/// Tiles are only re-textured when `world.terrainRevision` changes, and then only the tiles that changed.
final class TerrainRenderer {
    static let chunkSize = 16

    let root = SKNode()
    private let skirt = SKSpriteNode()
    private let gridNode = SKShapeNode()

    private var chunks: [(node: SKNode, bounds: CGRect)] = []
    private var tileNodes: [SKSpriteNode] = []
    private var tileTerrain: [Terrain?] = []
    private var revision = -1
    private var width = 0, height = 0

    private var textures: [String: SKTexture] = [:]

    init() {
        root.zPosition = ZBand.terrain
        skirt.zPosition = ZBand.landSkirt - ZBand.terrain
        root.addChild(skirt)
        gridNode.zPosition = ZBand.grid - ZBand.terrain
        gridNode.strokeColor = Palette.grid
        gridNode.lineWidth = 1
        gridNode.isAntialiased = true
        gridNode.isHidden = true
        root.addChild(gridNode)
    }

    // MARK: Build

    func rebuild(world: GameWorld) {
        for c in chunks { c.node.removeFromParent() }
        chunks = []
        width = world.width
        height = world.height
        buildAtlas()
        tileNodes = []
        tileNodes.reserveCapacity(width * height)
        tileTerrain = Array(repeating: nil, count: width * height)

        let cs = Self.chunkSize
        var chunkIndex: [Int: Int] = [:]
        let chunksX = (width + cs - 1) / cs
        for y in 0..<height {
            for x in 0..<width {
                let ci = (y / cs) * chunksX + (x / cs)
                if chunkIndex[ci] == nil {
                    let node = SKNode()
                    root.addChild(node)
                    let x0 = (x / cs) * cs, y0 = (y / cs) * cs
                    let x1 = min(width, x0 + cs), y1 = min(height, y0 + cs)
                    // Screen bounds of the chunk's diamond-shaped footprint, with margin for sprite overhang.
                    let pts = [Vec2(Double(x0), Double(y0)), Vec2(Double(x1), Double(y0)),
                               Vec2(Double(x1), Double(y1)), Vec2(Double(x0), Double(y1))].map(\.screen)
                    let minX = pts.map(\.x).min()!, maxX = pts.map(\.x).max()!
                    let minY = pts.map(\.y).min()!, maxY = pts.map(\.y).max()!
                    let b = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).insetBy(dx: -48, dy: -48)
                    chunkIndex[ci] = chunks.count
                    chunks.append((node, b))
                }
                let n = SKSpriteNode()
                n.position = TilePos(x, y).center.screen
                // Back-to-front inside the terrain band so feathered tile edges overlap consistently.
                n.zPosition = CGFloat(x + y) * 0.01
                chunks[chunkIndex[ci]!].node.addChild(n)
                tileNodes.append(n)
            }
        }
        buildSkirt()
        buildGrid()
        revision = -1
        sync(world: world)
    }

    /// Bake every terrain variant into one atlas so the ground draws as a single batch.
    private func buildAtlas() {
        guard textures.isEmpty else { return }
        var images: [String: Any] = [:]
        for t in Terrain.allCases {
            for v in 0..<4 {
                let s = Sprites.get(.terrain(t, variant: v))
                images[Self.name(t, v)] = NSImage(cgImage: s.cgImage, size: NSSize(width: s.cgImage.width, height: s.cgImage.height))
            }
        }
        let atlas = SKTextureAtlas(dictionary: images)
        for t in Terrain.allCases {
            for v in 0..<4 {
                let tex = atlas.textureNamed(Self.name(t, v))
                tex.filteringMode = .linear
                textures[Self.name(t, v)] = tex
            }
        }
    }

    private static func name(_ t: Terrain, _ v: Int) -> String { "\(t.rawValue)_\(v)" }

    static func variant(_ x: Int, _ y: Int) -> Int { Int(stableHash(x, y) % 4) }

    // MARK: Per-frame

    func sync(world: GameWorld) {
        guard world.terrainRevision != revision else { return }
        revision = world.terrainRevision
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                let t = world.terrain(at: TilePos(x, y)) ?? .grass
                if tileTerrain[i] == t { continue }
                tileTerrain[i] = t
                let v = Self.variant(x, y)
                let s = Sprites.get(.terrain(t, variant: v))
                let n = tileNodes[i]
                n.texture = textures[Self.name(t, v)] ?? s.texture
                n.size = s.size
                n.anchorPoint = s.anchor
            }
        }
    }

    func cull(visible: CGRect) {
        for c in chunks { c.node.isHidden = !c.bounds.intersects(visible) }
    }

    func setGridVisible(_ v: Bool) { gridNode.isHidden = !v }

    // MARK: Land edge and grid

    /// A soft earth "skirt" under the map: the two front faces of the land slab plus a blurred halo,
    /// baked once at low resolution (it's soft anyway).
    private func buildSkirt() {
        let w = Double(width), h = Double(height)
        let top = Vec2(0, 0).screen, right = Vec2(w, 0).screen, bottom = Vec2(w, h).screen, left = Vec2(0, h).screen
        let depth: CGFloat = 26
        let margin: CGFloat = 80
        let bounds = CGRect(x: left.x - margin, y: bottom.y - depth - margin,
                            width: right.x - left.x + margin * 2, height: top.y - bottom.y + depth + margin * 2)
        let bake: CGFloat = 0.5
        let pw = Int(bounds.width * bake), ph = Int(bounds.height * bake)
        guard pw > 0, ph > 0, let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.scaleBy(x: bake, y: bake)
        ctx.translateBy(x: -bounds.minX, y: -bounds.minY)

        // Soft halo where the land meets the sky.
        let diamond = CGMutablePath()
        diamond.addLines(between: [top, right, CGPoint(x: bottom.x, y: bottom.y - depth), left, top])
        diamond.closeSubpath()
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: -6, height: -10), blur: 40, color: Palette.rgb(0x8A6A4A, 0.45).cgColor)
        ctx.addPath(diamond)
        ctx.setFillColor(Palette.rgb(0xE8D3B4).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Front-left face (lit less) and front-right face (lit from the top right).
        func face(_ a: CGPoint, _ b: CGPoint, light: NSColor, dark: NSColor) {
            let p = CGMutablePath()
            p.addLines(between: [a, b, CGPoint(x: b.x, y: b.y - depth), CGPoint(x: a.x, y: a.y - depth)])
            p.closeSubpath()
            ctx.saveGState()
            ctx.addPath(p)
            ctx.clip()
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                               colors: [light.cgColor, dark.cgColor] as CFArray, locations: [0, 1])!
            let midTop = CGPoint(x: (a.x + b.x) / 2, y: max(a.y, b.y))
            ctx.drawLinearGradient(g, start: midTop, end: CGPoint(x: midTop.x, y: min(a.y, b.y) - depth),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.restoreGState()
        }
        face(left, bottom, light: Palette.rgb(0xA9825C), dark: Palette.rgb(0x7E6044))
        face(bottom, right, light: Palette.rgb(0xC9A27A), dark: Palette.rgb(0x94735A))

        guard let img = ctx.makeImage() else { return }
        skirt.texture = SKTexture(cgImage: img)
        skirt.size = bounds.size
        skirt.anchorPoint = .zero
        skirt.position = bounds.origin
    }

    private func buildGrid() {
        let p = CGMutablePath()
        for x in 0...width {
            p.move(to: Vec2(Double(x), 0).screen)
            p.addLine(to: Vec2(Double(x), Double(height)).screen)
        }
        for y in 0...height {
            p.move(to: Vec2(0, Double(y)).screen)
            p.addLine(to: Vec2(Double(width), Double(y)).screen)
        }
        gridNode.path = p
    }
}
