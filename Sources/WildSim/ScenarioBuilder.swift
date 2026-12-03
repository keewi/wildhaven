import Foundation
import WildCore

/// Builds the starting map for a scenario. Deterministic for a given seed.
///
/// Layout (cx = map centre column, entrance at the bottom edge):
/// - a path trunk from the entrance ~10 tiles into the map, then a rectangular loop above it;
/// - soft organic patches of savanna/dirt/sand and a small pond (not in sandbox);
/// - trees and bushes scattered near the map edges, away from paths;
/// - for starter-kit scenarios, an empty wood-fenced savanna enclosure beside the trunk path.
enum ScenarioBuilder {
    static let trunkLength = 10
    static let loopHalfWidth = 7
    static let loopHeight = 10

    struct Layout {
        var trunk: [TilePos] = []
        var loop: [TilePos] = []
        /// Starter enclosure rectangle (inclusive).
        var enclosure: (x0: Int, y0: Int, x1: Int, y1: Int)?
        var paths: [TilePos] { trunk + loop }
    }

    static func layout(width w: Int, height h: Int, starter: Bool, loop: Bool) -> Layout {
        var l = Layout()
        let cx = w / 2
        let trunkTop = max(1, h - 1 - trunkLength)
        for y in trunkTop...(h - 1) { l.trunk.append(TilePos(cx, y)) }
        if loop {
            let x0 = max(2, cx - loopHalfWidth), x1 = min(w - 3, cx + loopHalfWidth)
            let yTop = max(2, trunkTop - loopHeight)
            for x in x0...x1 {
                l.loop.append(TilePos(x, trunkTop))
                l.loop.append(TilePos(x, yTop))
            }
            for y in (yTop + 1)..<trunkTop {
                l.loop.append(TilePos(x0, y))
                l.loop.append(TilePos(x1, y))
            }
        }
        if starter {
            // East of the trunk, below the loop: borders the path on its west and (partly) north sides.
            let x0 = cx + 1, x1 = min(w - 3, cx + 8)
            let y0 = trunkTop + 1, y1 = h - 4
            if x1 - x0 >= 3, y1 - y0 >= 3 { l.enclosure = (x0, y0, x1, y1) }
        }
        return l
    }

    static func build(_ def: ScenarioDef, seed: UInt64) -> GameWorld {
        let w = GameWorld(scenario: def)
        var rng = SeededRandom(seed: seed)
        let sandbox = def.goals.isEmpty && !def.starterKit
        let l = layout(width: w.width, height: w.height, starter: def.starterKit, loop: !sandbox)

        // Tiles kept clear of decoration: paths, the starter enclosure, the entrance plaza, plus a margin.
        var reserved = Set<TilePos>()
        func reserve(_ p: TilePos, margin: Int) {
            for dy in -margin...margin { for dx in -margin...margin { reserved.insert(TilePos(p.x + dx, p.y + dy)) } }
        }
        for p in l.paths { reserve(p, margin: 1) }
        reserve(w.entranceTile, margin: 3)
        if let e = l.enclosure {
            for y in e.y0...e.y1 { for x in e.x0...e.x1 { reserve(TilePos(x, y), margin: 1) } }
        }

        if !sandbox {
            // Soft terrain patches.
            let patchCount = max(4, w.width * w.height / 380)
            let kinds: [Terrain] = [.savanna, .savanna, .dirt, .dirt, .savanna, .sand]
            for i in 0..<patchCount {
                let c = TilePos(Int.random(in: 3..<(w.width - 3), using: &rng), Int.random(in: 3..<(w.height - 3), using: &rng))
                blob(w, center: c, radius: Double.random(in: 2.2...4.8, using: &rng), terrain: kinds[i % kinds.count],
                     rng: &rng) { _ in false }
            }
            // A small pond or two, away from paths and the starter enclosure.
            let ponds = w.width * w.height >= 4000 ? 2 : 1
            var placed = 0, attempts = 0
            while placed < ponds && attempts < 200 {
                attempts += 1
                let c = TilePos(Int.random(in: 5..<(w.width - 5), using: &rng), Int.random(in: 5..<(w.height - 5), using: &rng))
                let r = Double.random(in: 1.8...2.8, using: &rng)
                let span = Int(r * 1.4) + 2
                var clear = true
                for dy in -span...span where clear {
                    for dx in -span...span where reserved.contains(TilePos(c.x + dx, c.y + dy)) { clear = false; break }
                }
                guard clear else { continue }
                blob(w, center: c, radius: r, terrain: .water, rng: &rng) { reserved.contains($0) }
                placed += 1
            }
        }

        // Paths and the entrance gate.
        for p in l.paths { w.setTerrain(.path, at: p) }
        w.addObject(PlacedObject(id: w.makeId(), defId: "entranceGate", origin: w.entranceTile))

        // Starter enclosure: savanna inside a wooden fence.
        if let e = l.enclosure {
            for y in e.y0...e.y1 { for x in e.x0...e.x1 { w.setTerrain(.savanna, at: TilePos(x, y)) } }
            for x in e.x0...e.x1 {
                w.setFence(Fence(type: .wood), at: EdgeKey(x, e.y0, .north))
                w.setFence(Fence(type: .wood), at: EdgeKey(x, e.y1 + 1, .north))
            }
            for y in e.y0...e.y1 {
                w.setFence(Fence(type: .wood), at: EdgeKey(e.x0, y, .west))
                w.setFence(Fence(type: .wood), at: EdgeKey(e.x1 + 1, y, .west))
            }
        }

        // Trees and bushes near the map edges, off-path.
        if !sandbox {
            let treeCount = w.width * w.height / 55
            let edgeBand = 7
            var attempts = 0, planted = 0
            while planted < treeCount && attempts < treeCount * 20 {
                attempts += 1
                let p = TilePos(Int.random(in: 0..<w.width, using: &rng), Int.random(in: 0..<w.height, using: &rng))
                let edgeDist = min(p.x, p.y, w.width - 1 - p.x, w.height - 1 - p.y)
                guard edgeDist < edgeBand, !reserved.contains(p), w.object(at: p) == nil,
                      let t = w.terrain(at: p), t != .water, t != .path else { continue }
                let options: [String]
                switch t {
                case .savanna: options = ["acacia", "tallGrass", "tallGrass", "bush"]
                case .sand: options = ["palm", "boulder", "bush"]
                case .dirt: options = ["boulder", "bush", "pine"]
                default: options = ["oak", "oak", "pine", "bush", "bush", "flowerBed"]
                }
                w.addObject(PlacedObject(id: w.makeId(), defId: options.randomElement(using: &rng)!, origin: p))
                planted += 1
            }
        }

        EnclosureDetector.refresh(w, announce: false)
        // First steps teaches the game: a fresh zoo starts the guided lesson.
        if def.id == "firstSteps" { w.progress.lessonStep = 0 }
        w.post("Welcome to \(def.name)! \(def.blurb)", kind: .info)
        if !def.goals.isEmpty {
            w.post("Goals: " + def.goals.map(\.description).joined(separator: "; ") + ".", kind: .info)
        }
        return w
    }

    /// Paints an organic, wobbly disc of terrain.
    private static func blob(_ w: GameWorld, center c: TilePos, radius: Double, terrain: Terrain,
                             rng: inout SeededRandom, skip: (TilePos) -> Bool) {
        let p1 = Double.random(in: 0..<(2 * .pi), using: &rng)
        let p2 = Double.random(in: 0..<(2 * .pi), using: &rng)
        let k1 = Double(Int.random(in: 2...3, using: &rng))
        let span = Int(radius * 1.4) + 1
        for dy in -span...span {
            for dx in -span...span {
                let p = TilePos(c.x + dx, c.y + dy)
                guard w.inBounds(p), !skip(p) else { continue }
                let d = (Double(dx * dx + dy * dy)).squareRoot()
                let a = atan2(Double(dy), Double(dx))
                let r = radius * (1 + 0.22 * sin(k1 * a + p1) + 0.12 * sin(5 * a + p2))
                if d <= r { w.setTerrain(terrain, at: p) }
            }
        }
    }
}
