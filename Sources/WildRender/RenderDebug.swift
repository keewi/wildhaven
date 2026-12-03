#if DEBUG
import AppKit
import ImageIO
import Metal
import SpriteKit
import UniformTypeIdentifiers
import WildArt
import WildCore

/// Debug-only helpers for checking the renderer without running the app: build a hand-made demo world and
/// render the scene offscreen (SKRenderer + Metal) to a PNG.
public enum RenderDebug {
    /// A command handler that accepts everything except building on water, so previews show both colours.
    public final class DemoCommands: ZooCommandHandler {
        let world: GameWorld
        public private(set) var applied: [String] = []
        public init(world: GameWorld) { self.world = world }

        public func preview(_ cmd: ZooCommand) -> CommandResult {
            func ok(_ tiles: [TilePos], _ cost: Double) -> CommandResult {
                tiles.contains { world.terrain(at: $0) == .water || !world.inBounds($0) }
                    ? CommandResult(success: false, message: "Can't build on water", cost: cost)
                    : CommandResult(success: true, cost: cost)
            }
            switch cmd {
            case .paintTerrain(let t, let tiles): return CommandResult(success: true, cost: t.cost * Double(tiles.count))
            case .buildFence(let type, let edges):
                return ok(edges.flatMap { [$0.tiles.0, $0.tiles.1] }.filter(world.inBounds), type.cost * Double(edges.count))
            case .placeObject(let id, let at, _): return ok([at], ObjectCatalog.def(id)?.cost ?? 0)
            case .adoptAnimal(let id, let at): return ok([at], SpeciesCatalog.def(id)?.cost ?? 0)
            case .hireStaff(_, let at): return ok(at.map { [$0] } ?? [], 0)
            default: return CommandResult(success: true)
            }
        }

        public func apply(_ cmd: ZooCommand) -> CommandResult {
            applied.append(String(describing: cmd))
            return preview(cmd)
        }
    }

    /// A small 22×22 world with every kind of thing on it, placed by hand.
    public static func makeDemoWorld() -> GameWorld {
        var s = ScenarioCatalog.all[0]
        s.mapWidth = 22
        s.mapHeight = 22
        let w = GameWorld(scenario: s)
        w.entranceTile = TilePos(11, 21)
        // Terrain patches.
        for y in 2..<10 { for x in 2..<10 { w.setTerrain(.savanna, at: TilePos(x, y)) } }
        for y in 6..<9 { for x in 6..<9 { w.setTerrain(.water, at: TilePos(x, y)) } }
        for y in 2..<9 { for x in 13..<19 { w.setTerrain(.snow, at: TilePos(x, y)) } }
        for y in 3..<5 { for x in 16..<19 { w.setTerrain(.water, at: TilePos(x, y)) } }
        for y in 13..<18 { for x in 2..<8 { w.setTerrain(.dirt, at: TilePos(x, y)) } }
        for y in 14..<18 { for x in 14..<19 { w.setTerrain(.sand, at: TilePos(x, y)) } }
        for x in 15..<18 { w.setTerrain(.rock, at: TilePos(x, 13)) }
        // Paths: spine from the entrance and a loop between the exhibits.
        for y in 10..<22 { w.setTerrain(.path, at: TilePos(11, y)) }
        for x in 1..<21 { w.setTerrain(.path, at: TilePos(x, 11)) }
        for y in 1..<11 { w.setTerrain(.path, at: TilePos(11, y)) }

        // Fenced enclosure A: tiles x 2...9, y 2...9 (wood, glass at the front-right).
        func fenceRect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ t: FenceType, front: FenceType? = nil) {
            for x in x0...x1 {
                w.setFence(Fence(type: t), at: EdgeKey(x, y0, .north))
                w.setFence(Fence(type: front ?? t), at: EdgeKey(x, y1 + 1, .north))
            }
            for y in y0...y1 {
                w.setFence(Fence(type: t), at: EdgeKey(x0, y, .west))
                w.setFence(Fence(type: front ?? t), at: EdgeKey(x1 + 1, y, .west))
            }
        }
        fenceRect(2, 2, 9, 9, .wood)
        fenceRect(13, 2, 18, 8, .chainLink, front: .glass)
        w.setFenceHealth(0.3, at: EdgeKey(2, 5, .west))   // damaged
        w.setFenceHealth(0, at: EdgeKey(5, 2, .north))    // broken
        var encA = Set<TilePos>(), encB = Set<TilePos>()
        for y in 2...9 { for x in 2...9 { encA.insert(TilePos(x, y)) } }
        for y in 2...8 { for x in 13...18 { encB.insert(TilePos(x, y)) } }
        w.setEnclosures([Enclosure(id: w.makeId(), name: "Savanna", tiles: encA),
                         Enclosure(id: w.makeId(), name: "Penguins", tiles: encB)])

        // Objects.
        let objs: [(String, Int, Int)] = [
            ("acacia", 3, 3), ("acacia", 8, 4), ("boulder", 4, 8), ("bush", 9, 9), ("rockCave", 3, 6),
            ("iceRock", 14, 3), ("ballToy", 15, 7), ("pine", 18, 8),
            ("snackStand", 10, 13), ("drinkStand", 12, 9), ("restroom", 12, 13), ("bench", 13, 11),
            ("trashCan", 9, 11), ("flowerBed", 10, 19), ("flowerBed", 12, 19), ("oak", 3, 14), ("palm", 16, 15),
            ("entranceGate", 11, 21), ("tallGrass", 6, 3), ("logToy", 7, 9),
        ]
        for (id, x, y) in objs { w.addObject(PlacedObject(id: w.makeId(), defId: id, origin: TilePos(x, y))) }

        // Animals.
        func animal(_ sp: String, _ x: Double, _ y: Double, _ st: AnimalState, _ f: Facing = .right, baby: Bool = false) {
            let a = Animal(id: w.makeId(), speciesId: sp, name: "A", sex: .female, ageDays: baby ? 100 : 2000, pos: Vec2(x, y))
            a.state = st
            a.facing = f
            a.enclosureId = 1
            w.animals[a.id] = a
        }
        animal("elephant", 5.5, 5.5, .wandering)
        animal("giraffe", 7.5, 3.6, .eating, .left)
        animal("zebra", 4.4, 4.6, .idle)
        animal("zebra", 5.1, 4.2, .wandering, .left, baby: true)
        animal("elephant", 7.4, 7.3, .swimming)
        animal("lion", 8.6, 8.8, .sleeping)
        animal("lion", 2.3, 5.0, .wandering)   // hugging the west fence (depth check)
        animal("lion", 5.9, 2.15, .idle)       // hugging the north fence near the broken gap
        for (i, p) in [(14.5, 5.5), (15.2, 5.0), (16.6, 6.2), (17.4, 3.6), (14.8, 7.9)].enumerated() {
            animal("penguin", p.0, p.1, i == 3 ? .swimming : .wandering, i % 2 == 0 ? .right : .left)
        }

        // Guests and staff.
        var look = 0
        func guest(_ x: Double, _ y: Double, _ st: GuestState, _ f: Facing = .right) {
            let g = Guest(id: w.makeId(), name: "G", look: look % 8, pos: Vec2(x, y), cash: 40)
            look += 1
            g.state = st
            g.facing = f
            w.guests[g.id] = g
        }
        guest(11.5, 18.5, .entering)
        guest(11.3, 15.2, .walking, .left)
        guest(11.7, 14.6, .walking)
        guest(13.5, 11.5, .resting)
        guest(9.6, 11.4, .viewing, .left)
        guest(6.5, 11.5, .walking, .left)
        guest(11.5, 10.1, .walking)   // right in front of the enclosure's south-east corner
        guest(15.5, 11.5, .viewing)
        guest(17.2, 11.6, .walking)
        guest(11.5, 3.5, .walking, .left)

        func staff(_ r: StaffRole, _ x: Double, _ y: Double, working: Bool, path: Bool) {
            let s = Staff(id: w.makeId(), name: "S", role: r, pos: Vec2(x, y))
            s.isWorking = working
            if path { s.path = [TilePos(Int(x), Int(y) + 1)] }
            w.staff[s.id] = s
        }
        staff(.keeper, 6.5, 9.5, working: true, path: false)
        staff(.maintenance, 2.5, 5.5, working: false, path: true)
        staff(.keeper, 13.5, 9.5, working: false, path: false)

        // Litter.
        for (i, p) in [(11.3, 16.7), (8.5, 11.6), (14.2, 11.4)].enumerated() {
            w.litter[w.makeId()] = Litter(id: 0, kind: i == 1 ? .dung : .trash, pos: Vec2(p.0, p.1))
        }
        w.litter[w.makeId()] = Litter(id: 0, kind: .dung, pos: Vec2(6.2, 4.8))
        w.clock.day = 3.35
        return w
    }

    /// Builds a ready-to-render scene around the demo world.
    public static func makeDemoScene(size: CGSize = CGSize(width: 1400, height: 900)) -> GameScene {
        let world = makeDemoWorld()
        let engine = GameEngine(world: world)
        let session = SessionState()
        session.speed = .paused
        engine.session = session
        let scene = GameScene(engine: engine, session: session, commands: DemoCommands(world: world))
        scene.size = size
        return scene
    }

    // MARK: Driving the scene without a view

    /// Runs one render frame (sync world → nodes, previews, selection) without ticking the simulation.
    public static func frame(_ scene: GameScene, dt: Double = 0) { scene.renderFrame(dt: dt) }

    /// Positions the camera (tile-space centre, zoom).
    public static func setCamera(_ scene: GameScene, center: Vec2, zoom: CGFloat) {
        scene.renderFrame(dt: 0)
        scene.cameraNode.position = center.screen
        scene.cameraNode.setScale(1 / zoom)
        scene.clampCamera()
    }

    /// Simulates the cursor at a tile-space point (hover).
    public static func hover(_ scene: GameScene, at v: Vec2) {
        scene.tools.mouseMoved(v.screen)
        scene.renderFrame(dt: 0)
    }

    /// Simulates a left-button drag from `a` to `b` (tile space), optionally releasing the button.
    public static func drag(_ scene: GameScene, from a: Vec2, to b: Vec2, release: Bool) {
        scene.tools.mouseDown(a.screen)
        scene.tools.mouseDragged(Vec2((a.x + b.x) / 2, (a.y + b.y) / 2).screen)
        scene.tools.mouseDragged(b.screen)
        if release { scene.tools.mouseUp(b.screen) }
        scene.renderFrame(dt: 0)
    }

    /// Simulates a click (select tool picks an entity).
    public static func click(_ scene: GameScene, at v: Vec2) {
        scene.tools.mouseDown(v.screen)
        scene.tools.mouseUp(v.screen)
        scene.renderFrame(dt: 0)
    }

    // MARK: Snapshot

    public enum SnapshotError: Error { case noMetal, encode }

    /// Renders the scene offscreen at `size` (points, rendered at 2×) and writes a PNG.
    public static func snapshot(scene: GameScene, size: CGSize, to url: URL, scale: CGFloat = 2) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw SnapshotError.noMetal }
        scene.size = size
        scene.renderFrame(dt: 1.0 / 60)

        let renderer = SKRenderer(device: device)
        renderer.scene = scene
        renderer.ignoresSiblingOrder = true
        renderer.shouldCullNonVisibleNodes = true

        let pw = Int(size.width * scale), ph = Int(size.height * scale)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: pw, height: ph, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .managed
        guard let tex = device.makeTexture(descriptor: desc) else { throw SnapshotError.noMetal }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = tex
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        let bg = scene.backgroundColor.usingColorSpace(.sRGB) ?? .white
        pass.colorAttachments[0].clearColor = MTLClearColor(red: Double(bg.redComponent), green: Double(bg.greenComponent),
                                                           blue: Double(bg.blueComponent), alpha: 1)

        // .resizeFill would resize the scene to the pixel viewport; .fill maps scene points onto it at `scale`.
        let mode = scene.scaleMode
        scene.scaleMode = .fill
        defer { scene.scaleMode = mode }
        // SKRenderer calls the scene's update(_:) (the sim is paused in the demo). The first frame after
        // attaching a scene can come out empty, so render a warm-up frame first.
        for i in 0..<2 {
            renderer.update(atTime: CACurrentMediaTime() + Double(i) / 60)
            guard let cb = queue.makeCommandBuffer() else { throw SnapshotError.noMetal }
            renderer.render(withViewport: CGRect(x: 0, y: 0, width: pw, height: ph), commandBuffer: cb, renderPassDescriptor: pass)
            if let blit = cb.makeBlitCommandEncoder() {
                blit.synchronize(resource: tex)
                blit.endEncoding()
            }
            cb.commit()
            cb.waitUntilCompleted()
        }

        let bytesPerRow = pw * 4
        var data = [UInt8](repeating: 0, count: bytesPerRow * ph)
        tex.getBytes(&data, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, pw, ph), mipmapLevel: 0)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let provider = CGDataProvider(data: Data(data) as CFData)!
        guard let img = CGImage(width: pw, height: ph, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw SnapshotError.encode
        }
        CGImageDestinationAddImage(dest, img, nil)
        guard CGImageDestinationFinalize(dest) else { throw SnapshotError.encode }
    }
}
#endif
