import Foundation
import WildCore

/// Everything the animal brains need to know about one enclosure, computed once per
/// enclosure/terrain/object change rather than every frame. The info outlives the enclosure in the
/// world while animals still live on its tiles (a broken fence makes WildSim drop the enclosure),
/// so happy animals keep to their old home until they are unhappy enough to wander out.
final class EnclosureInfo {
    let id: Int
    let enclosure: Enclosure
    let tiles: Set<TilePos>
    let tileList: [TilePos]
    /// Feeder def id → the feeders' tiles in this enclosure.
    let feeders: [String: [TilePos]]
    /// Feeder def id → standable tiles next to such a feeder, where animals eat.
    let feedTiles: [String: [TilePos]]
    /// Feeder and trough def ids that no animal can stand next to (boxed in by fences, water or objects).
    var boxedIn: [String] = []
    /// Land tiles next to water or a water trough, where animals drink.
    let drinkTiles: [TilePos]
    /// Water tiles inside the enclosure (swimmers swim here).
    let waterTiles: [TilePos]
    let toyTiles: [TilePos]
    /// Toy tile → toy def id.
    var toyAt: [TilePos: String] = [:]
    let shelterTiles: [TilePos]
    let objectDefIds: Set<String>
    let terrainShares: [Terrain: Double]
    /// True while the enclosure exists in `world.enclosures`.
    var inWorld = true
    var dungCount = 0
    /// Strength of the weakest boundary fence (Int.max when unknown).
    var weakestFence = Int.max

    init(id: Int, enclosure: Enclosure, tiles: Set<TilePos>, tileList: [TilePos],
         feeders: [String: [TilePos]], feedTiles: [String: [TilePos]],
         drinkTiles: [TilePos], waterTiles: [TilePos], toyTiles: [TilePos], shelterTiles: [TilePos],
         objectDefIds: Set<String>, terrainShares: [Terrain: Double]) {
        self.id = id
        self.enclosure = enclosure
        self.tiles = tiles
        self.tileList = tileList
        self.feeders = feeders
        self.feedTiles = feedTiles
        self.drinkTiles = drinkTiles
        self.waterTiles = waterTiles
        self.toyTiles = toyTiles
        self.shelterTiles = shelterTiles
        self.objectDefIds = objectDefIds
        self.terrainShares = terrainShares
    }

    func eatTiles(_ sp: SpeciesDef) -> [TilePos] { feedTiles[sp.feederId] ?? [] }
    /// How much the species enjoys the best toy here (nil with no toys).
    func bestToy(for sp: SpeciesDef) -> ToyFit.Level? {
        toyAt.values.map { ToyFit.level($0, sp.id) }.max()
    }

    func hasFeeder(_ sp: SpeciesDef) -> Bool { !(feeders[sp.feederId] ?? []).isEmpty }

    /// 0 = spotless, 1 = filthy, based on dung per tile.
    var dirtiness: Double { min(1, Double(dungCount) / (4 + Double(tiles.count) / 8)) }

    static func analyze(_ enc: Enclosure, world: GameWorld) -> EnclosureInfo {
        let list = enc.tiles.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        var counts: [Terrain: Int] = [:]
        var water: [TilePos] = []
        var drink: [TilePos] = []
        var toys: [TilePos] = []
        var shelters: [TilePos] = []
        var defs: Set<String> = []
        var feeders: [String: [TilePos]] = [:]
        var troughs: [TilePos] = []
        for t in list {
            let ter = world.terrain(at: t) ?? .grass
            counts[ter, default: 0] += 1
            if ter == .water { water.append(t) }
            if let o = world.object(at: t), let d = o.def {
                defs.insert(d.id)
                if d.category == .enrichment { toys.append(t) }
                if d.category == .shelter { shelters.append(t) }
                if d.category == .feeder { feeders[d.id, default: []].append(t) }
                if d.category == .waterTrough { troughs.append(t) }
            }
            if isLandStandable(t, world: world), t.neighbors4.contains(where: { world.terrain(at: $0) == .water }) {
                drink.append(t)
            }
        }
        let total = Double(max(1, list.count))
        var shares: [Terrain: Double] = [:]
        for (k, v) in counts { shares[k] = Double(v) / total }

        // Animals eat and drink standing beside a feeder or trough (the objects themselves block the tile).
        func around(_ spots: [TilePos]) -> [TilePos] {
            var out = Set<TilePos>()
            for f in spots { for n in f.neighbors4 where enc.tiles.contains(n) && isLandStandable(n, world: world) { out.insert(n) } }
            return out.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        }
        let feedTiles = feeders.mapValues(around)
        for t in around(troughs) where !drink.contains(t) { drink.append(t) }
        var boxed: [String] = feedTiles.filter { $0.value.isEmpty }.map(\.key).sorted()
        if !troughs.isEmpty && around(troughs).isEmpty { boxed.append("waterTrough") }

        let info = EnclosureInfo(id: enc.id, enclosure: enc, tiles: enc.tiles, tileList: list,
                             feeders: feeders, feedTiles: feedTiles,
                             drinkTiles: drink, waterTiles: water, toyTiles: toys, shelterTiles: shelters,
                             objectDefIds: defs, terrainShares: shares)
        info.boxedIn = boxed
        for t in toys { if let id = world.object(at: t)?.defId { info.toyAt[t] = id } }
        info.weakestFence = world.weakestFence(of: enc)?.strength ?? Int.max
        return info
    }

    /// A land tile an animal can stand on (not water, not path, no guest building).
    static func isLandStandable(_ t: TilePos, world: GameWorld) -> Bool {
        guard let ter = world.terrain(at: t), ter != .water, ter != .path else { return false }
        if let o = world.object(at: t), let c = o.def?.category, c != .scenery && c != .enrichment && c != .shelter {
            return false
        }
        return true
    }
}

/// How well an enclosure suits a species, with plain-language issues.
enum Suitability {
    struct Result {
        var score: Double
        var terrainMatch: Double
        var issues: [String]
    }

    /// `count` is how many of the species live there; 0 means "planning" (scored for a starter group).
    static func evaluate(_ info: EnclosureInfo, species sp: SpeciesDef, count: Int) -> Result {
        var issues: [String] = []
        let plural = AnimalText.plural(sp.name)

        // Terrain match: 1 - half the L1 distance between preferred and actual shares.
        var l1 = 0.0
        for t in Terrain.allCases {
            l1 += abs((sp.terrainPrefs[t] ?? 0) - (info.terrainShares[t] ?? 0))
        }
        let terrainMatch = max(0, 1 - l1 / 2)
        var terrainIssue = false
        for (t, pref) in sp.terrainPrefs.sorted(by: { $0.value > $1.value }) {
            let share = info.terrainShares[t] ?? 0
            if t == .water {
                if pref >= 0.1 && share < pref * 0.5 {
                    issues.append("\(plural) want more water")
                    terrainIssue = true
                }
            } else if pref >= 0.25 && share < pref * 0.5 {
                issues.append(share == 0 ? "\(plural) need \(AnimalText.terrainNoun(t))"
                                         : "\(plural) want more \(AnimalText.terrainNoun(t))")
                terrainIssue = true
            }
        }
        if !terrainIssue && terrainMatch < 0.55 {
            issues.append("The ground here doesn't suit \(plural.lowercased())")
        }

        // Space.
        let n = count > 0 ? count : sp.groupMin
        let needed = Double(sp.tilesPerAnimal * max(1, n))
        let ratio = Double(info.tiles.count) / needed
        let space = pow(min(1, ratio), 0.8)
        if ratio < 1 {
            issues.append("Too small for \(AnimalText.count(n, sp))")
        }

        // Group size.
        if count > 0 && count < sp.groupMin {
            let missing = sp.groupMin - count
            issues.append("\(plural) feel lonely — add \(missing) more")
        } else if count > sp.groupMax {
            issues.append("Too many \(plural.lowercased()) — they like groups of up to \(sp.groupMax)")
        }

        // Liked objects.
        let liked = sp.likedObjects.filter { info.objectDefIds.contains($0) }.count
        let likedBonus = min(0.2, 0.07 * Double(liked))
        if liked == 0, let first = sp.likedObjects.first, let def = ObjectCatalog.def(first) {
            issues.append("\(plural) would love \(AnimalText.withArticle(def.name))")
        }

        let fav = AnimalText.withArticle(AnimalText.favoriteToy(sp).name)
        if info.toyTiles.isEmpty {
            issues.append("\(plural) have nothing to play with: add \(fav) from Care")
        } else if info.bestToy(for: sp) == .meh {
            issues.append("\(plural) don't care for these toys: they'd love \(fav)")
        }

        for id in info.boxedIn where id == sp.feederId || id == "waterTrough" {
            let name = ObjectCatalog.def(id)?.name.lowercased() ?? "feeder"
            issues.append("The \(name) is boxed in: leave a free tile beside it")
        }
        if !info.hasFeeder(sp), let f = ObjectCatalog.def(sp.feederId) {
            issues.append("\(plural) need \(AnimalText.withArticle(f.name)) to eat from")
        }
        if info.drinkTiles.isEmpty {
            issues.append("There's no water to drink: add a water trough or a pond")
        }
        if info.weakestFence < sp.minFenceStrength {
            issues.append("\(plural) can break this fence when unhappy: they need \(FenceType.needed(sp.minFenceStrength))")
        }
        let dirt = info.dirtiness
        if dirt > 0.5 { issues.append("It's getting dirty in here") }

        let score = max(0, min(1, terrainMatch * space * (1 - 0.35 * dirt) + likedBonus))
        return Result(score: score, terrainMatch: terrainMatch, issues: issues)
    }

    /// Social need target for a group of `n` animals of this species.
    static func socialTarget(_ n: Int, _ sp: SpeciesDef) -> Double {
        if n >= sp.groupMin && n <= sp.groupMax { return 1 }
        if n < sp.groupMin {
            if sp.groupMin <= 1 { return 1 }
            return 0.2 + 0.6 * Double(max(0, n - 1)) / Double(sp.groupMin - 1)
        }
        return max(0.3, 1 - 0.12 * Double(n - sp.groupMax))
    }
}
