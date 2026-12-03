import Foundation

public enum Pathfinder {
    /// A* over 4-connected tiles. Returns the steps AFTER `start`, ending at `goal`, or nil.
    /// `canStep(a, b)` decides whether moving from a to the adjacent b is allowed.
    public static func findPath(from start: TilePos, to goal: TilePos, maxNodes: Int = 6000,
                                canStep: (TilePos, TilePos) -> Bool) -> [TilePos]? {
        if start == goal { return [] }
        var open = MinHeap()
        var cameFrom: [TilePos: TilePos] = [:]
        var g: [TilePos: Int] = [start: 0]
        open.push(start, priority: start.manhattan(to: goal))
        var expanded = 0
        while let cur = open.pop() {
            if cur == goal { return reconstruct(cameFrom, goal, start) }
            expanded += 1
            if expanded > maxNodes { return nil }
            let gc = g[cur]!
            for n in cur.neighbors4 where canStep(cur, n) {
                let ng = gc + 1
                if ng < g[n] ?? Int.max {
                    g[n] = ng
                    cameFrom[n] = cur
                    open.push(n, priority: ng + n.manhattan(to: goal))
                }
            }
        }
        return nil
    }

    /// Breadth-first search for the nearest tile satisfying `isTarget`. Returns the target and the path to it.
    public static func nearest(from start: TilePos, maxNodes: Int = 6000,
                               canStep: (TilePos, TilePos) -> Bool,
                               isTarget: (TilePos) -> Bool) -> (TilePos, [TilePos])? {
        if isTarget(start) { return (start, []) }
        var queue: [TilePos] = [start]
        var head = 0
        var cameFrom: [TilePos: TilePos] = [:]
        var seen: Set<TilePos> = [start]
        while head < queue.count, seen.count <= maxNodes {
            let cur = queue[head]
            head += 1
            for n in cur.neighbors4 where !seen.contains(n) && canStep(cur, n) {
                seen.insert(n)
                cameFrom[n] = cur
                if isTarget(n) { return (n, reconstruct(cameFrom, n, start)) }
                queue.append(n)
            }
        }
        return nil
    }

    private static func reconstruct(_ cameFrom: [TilePos: TilePos], _ goal: TilePos, _ start: TilePos) -> [TilePos] {
        var out: [TilePos] = [goal]
        var cur = goal
        while let p = cameFrom[cur], p != start {
            out.append(p)
            cur = p
        }
        return out.reversed()
    }

    private struct MinHeap {
        private var items: [(TilePos, Int)] = []

        mutating func push(_ p: TilePos, priority: Int) {
            items.append((p, priority))
            var i = items.count - 1
            while i > 0 {
                let parent = (i - 1) / 2
                if items[parent].1 <= items[i].1 { break }
                items.swapAt(parent, i)
                i = parent
            }
        }

        mutating func pop() -> TilePos? {
            guard !items.isEmpty else { return nil }
            let top = items[0].0
            let last = items.removeLast()
            if !items.isEmpty {
                items[0] = last
                var i = 0
                while true {
                    let l = 2 * i + 1, r = l + 1
                    var m = i
                    if l < items.count && items[l].1 < items[m].1 { m = l }
                    if r < items.count && items[r].1 < items[m].1 { m = r }
                    if m == i { break }
                    items.swapAt(m, i)
                    i = m
                }
            }
            return top
        }
    }
}

/// Moves `pos` along `path` at `speed` tiles/second, returning the new position, remaining path
/// and facing. Used by animals, guests and staff for consistent movement.
public enum PathFollower {
    public static func step(pos: Vec2, path: [TilePos], speed: Double, dt: Double, facing: Facing)
        -> (pos: Vec2, path: [TilePos], facing: Facing) {
        var p = pos
        var remainingPath = path
        var budget = speed * dt
        var f = facing
        while budget > 0, let next = remainingPath.first {
            let target = next.center
            let delta = target - p
            let d = delta.length
            f = Facing.from(delta: delta, current: f)
            if d <= budget {
                p = target
                budget -= d
                remainingPath.removeFirst()
            } else {
                p = p + delta.normalized * budget
                budget = 0
            }
        }
        return (p, remainingPath, f)
    }
}

/// Small seeded RNG so systems can be deterministic in tests.
public struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public enum Names {
    public static let animal = ["Kibo", "Nala", "Tembo", "Zuri", "Juno", "Pip", "Olive", "Mosi", "Sora", "Baba",
                                "Kesi", "Luma", "Tiko", "Amara", "Bongo", "Wren", "Pebble", "Saffi", "Oki", "Dot"]
    public static let first = ["Ada", "Ben", "Cleo", "Dev", "Ema", "Finn", "Gia", "Hal", "Ivy", "Jun", "Kai", "Lena",
                               "Milo", "Nia", "Omar", "Pia", "Quin", "Rosa", "Sam", "Tara", "Uma", "Vic", "Wes", "Yara"]
    public static let last = ["Arden", "Brook", "Cole", "Dale", "Ellis", "Ford", "Grey", "Hart", "Iles", "Jay",
                              "Kerr", "Lane", "Moss", "North", "Oak", "Park", "Reed", "Stone", "Vale", "West"]

    public static func person<R: RandomNumberGenerator>(_ rng: inout R) -> String {
        "\(first.randomElement(using: &rng)!) \(last.randomElement(using: &rng)!)"
    }
}
