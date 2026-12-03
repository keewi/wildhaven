import Foundation
import WildCore

/// Finds enclosures and keeps `world.enclosures` in sync with fences and terrain.
///
/// Rules:
/// - A region is a 4-connected set of non-path tiles whose moves are not blocked by a fence.
/// - A region is a valid enclosure when it does not touch the map border, has at most `maxTiles` tiles and
///   every edge to a neighbouring path tile carries a fence (no open path access).
/// - New enclosures need intact fences. An existing enclosure whose fence has merely broken is kept (it is
///   "breached", which is what lets animals escape and keepers return them); removing a fence opens it for good.
/// - Ids, names, food, suitability and issues are preserved when a new region substantially overlaps an old one.
enum EnclosureDetector {
    static let maxTiles = 600

    struct Region {
        var tiles: [TilePos]
        var closed: Bool
    }

    /// Flood-fills the map. `wallsIncludeBroken`: whether broken fences still separate tiles.
    static func regions(in w: GameWorld, wallsIncludeBroken: Bool) -> [Region] {
        let width = w.width, height = w.height
        var label = [Bool](repeating: false, count: width * height)
        var out: [Region] = []
        func wall(_ a: TilePos, _ b: TilePos) -> Bool {
            guard let f = w.fence(between: a, b) else { return false }
            return wallsIncludeBroken || !f.isBroken
        }
        for y in 0..<height {
            for x in 0..<width {
                let start = TilePos(x, y)
                if label[y * width + x] || w.isPath(start) { continue }
                label[y * width + x] = true
                var queue = [start]
                var head = 0
                var leaks = false
                while head < queue.count {
                    let cur = queue[head]
                    head += 1
                    for n in cur.neighbors4 {
                        guard w.inBounds(n) else { leaks = true; continue }
                        if w.isPath(n) {
                            if !wall(cur, n) { leaks = true }
                            continue
                        }
                        if label[n.y * width + n.x] || wall(cur, n) { continue }
                        label[n.y * width + n.x] = true
                        queue.append(n)
                    }
                }
                out.append(Region(tiles: queue, closed: !leaks && queue.count <= maxTiles))
            }
        }
        return out
    }

    /// Path tiles 4-adjacent to the enclosure across a fence edge.
    static func viewingTiles(_ tiles: Set<TilePos>, in w: GameWorld) -> [TilePos] {
        var out = Set<TilePos>()
        for t in tiles {
            for n in t.neighbors4 where w.isPath(n) && w.fence(between: t, n) != nil { out.insert(n) }
        }
        return out.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
    }

    /// Picks the fence edge keepers use as a gate. Keeps `current` while it is still on the boundary.
    /// Prefers a back or side fence next to a path (out of the guests' view but easy to reach), then any
    /// fence with dry land on both sides, so the keeper can always walk through it.
    static func chooseGate(_ tiles: Set<TilePos>, in w: GameWorld, current: EdgeKey?) -> EdgeKey? {
        var best: (EdgeKey, Int, Int, Int)?
        for t in tiles {
            for n in t.neighbors4 where !tiles.contains(n) && w.inBounds(n) {
                guard w.fence(between: t, n) != nil, let e = EdgeKey.between(t, n) else { continue }
                guard let ter = w.terrain(at: n), ter != .water else { continue }
                // Dry land on the inside too, or a keeper walking in through the gate would be stuck at the pool.
                guard w.terrain(at: t) != .water else { continue }
                if let o = w.object(at: n), o.def?.category.isGuestBuilding == true { continue }
                if e == current { return e }
                let rank: Int
                if w.isPath(n) { rank = 2 }
                else if n.neighbors4.contains(where: { w.isPath($0) }) { rank = 0 }
                else { rank = 1 }
                let cand = (e, rank, n.y, n.x)
                if best == nil || (cand.1, cand.2, cand.3) < (best!.1, best!.2, best!.3) { best = cand }
            }
        }
        return best?.0
    }

    /// Recomputes enclosures. Only calls `world.setEnclosures` when something actually changed.
    /// - Parameter announce: post player messages for new, merged and opened enclosures.
    @discardableResult
    static func refresh(_ w: GameWorld, announce: Bool = true) -> Bool {
        let strict = regions(in: w, wallsIncludeBroken: false).filter(\.closed).map { Set($0.tiles) }
        var covered = Set<TilePos>()
        for r in strict { covered.formUnion(r) }
        // Regions that are only closed thanks to broken fences: candidates for keeping a breached enclosure.
        let breached = regions(in: w, wallsIncludeBroken: true)
            .filter { $0.closed && $0.tiles.contains { !covered.contains($0) } }
            .map { Set($0.tiles) }

        let old = w.enclosures.values.sorted { $0.id < $1.id }
        var usedOld = Set<Int>()

        func match(_ candidates: [Set<TilePos>]) -> [(Set<TilePos>, Enclosure?)] {
            var pairs: [(overlap: Int, newIdx: Int, old: Enclosure)] = []
            for (i, r) in candidates.enumerated() {
                for e in old where !usedOld.contains(e.id) {
                    let ov = r.count < e.tiles.count ? r.filter { e.tiles.contains($0) }.count
                                                     : e.tiles.filter { r.contains($0) }.count
                    if ov > 0, Double(ov) >= 0.5 * Double(min(r.count, e.tiles.count)) {
                        pairs.append((ov, i, e))
                    }
                }
            }
            pairs.sort { $0.overlap != $1.overlap ? $0.overlap > $1.overlap : $0.old.id < $1.old.id }
            var assigned: [Int: Enclosure] = [:]
            for p in pairs where assigned[p.newIdx] == nil && !usedOld.contains(p.old.id) {
                assigned[p.newIdx] = p.old
                usedOld.insert(p.old.id)
            }
            return candidates.enumerated().map { ($0.element, assigned[$0.offset]) }
        }

        let strictMatched = match(strict)
        let breachedMatched = match(breached).filter { $0.1 != nil }  // breached regions never create new enclosures

        var changed = false
        var result: [Enclosure] = []
        var newlyCreated: [Enclosure] = []
        var usedNames = Set(old.filter { usedOld.contains($0.id) }.map(\.name))
        var nameCounter = 1
        for (tiles, existing) in strictMatched + breachedMatched {
            let view = viewingTiles(tiles, in: w)
            if let e = existing {
                if e.tiles != tiles { e.tiles = tiles; changed = true }
                if e.viewingTiles != view { e.viewingTiles = view; changed = true }
                let gate = chooseGate(tiles, in: w, current: e.gate)
                if e.gate != gate { e.gate = gate; changed = true }
                result.append(e)
            } else {
                while usedNames.contains("Enclosure \(nameCounter)") { nameCounter += 1 }
                let e = Enclosure(id: w.makeId(), name: "Enclosure \(nameCounter)", tiles: tiles)
                usedNames.insert(e.name)
                e.viewingTiles = view
                e.gate = chooseGate(tiles, in: w, current: nil)
                result.append(e)
                newlyCreated.append(e)
                changed = true
            }
        }
        let lost = old.filter { !usedOld.contains($0.id) }
        if !lost.isEmpty { changed = true }
        guard changed else { return false }
        w.setEnclosures(result)

        if announce {
            for e in lost {
                let mergedInto = result.first { r in
                    Double(e.tiles.filter { r.tiles.contains($0) }.count) >= 0.5 * Double(e.tiles.count)
                }
                let anchor = e.tiles.min { ($0.y, $0.x) < ($1.y, $1.x) }
                if let m = mergedInto {
                    w.post("\(e.name) is now part of \(m.name).", kind: .info, subject: .enclosure(m.id))
                } else {
                    let animals = w.animals.values.filter { $0.enclosureId == e.id }.count
                    let extra = animals > 0 ? " Its animals can wander off!" : ""
                    w.post("\(e.name) is no longer fenced in.\(extra)", kind: animals > 0 ? .bad : .warning,
                           subject: anchor.map { .tile($0) })
                }
            }
            for e in newlyCreated {
                w.post("New enclosure ready: \(e.name) (\(e.tiles.count) tiles).", kind: .good, subject: .enclosure(e.id))
            }
        }
        return true
    }
}

/// Recomputes enclosures whenever fences, terrain or objects change (including fences breaking or being repaired).
final class EnclosureSystem: GameSystem {
    private var seen: (fence: Int, terrain: Int, object: Int) = (-1, -1, -1)
    private weak var lastWorld: GameWorld?

    func update(world: GameWorld, ctx: TickContext) {
        let now = (world.fenceRevision, world.terrainRevision, world.objectRevision)
        if lastWorld === world, now == seen { return }
        lastWorld = world
        seen = now
        EnclosureDetector.refresh(world)
    }
}
