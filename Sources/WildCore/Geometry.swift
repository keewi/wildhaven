import CoreGraphics
import Foundation

/// An integer tile coordinate. Tile (x, y) covers the square [x, x+1) × [y, y+1) in tile space.
public struct TilePos: Hashable, Codable, Sendable, CustomStringConvertible {
    public var x: Int
    public var y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    /// Centre of the tile in continuous tile space.
    public var center: Vec2 { Vec2(Double(x) + 0.5, Double(y) + 0.5) }

    public var neighbors4: [TilePos] {
        [TilePos(x, y - 1), TilePos(x + 1, y), TilePos(x, y + 1), TilePos(x - 1, y)]
    }

    public var neighbors8: [TilePos] {
        var out: [TilePos] = []
        for dy in -1...1 {
            for dx in -1...1 where !(dx == 0 && dy == 0) {
                out.append(TilePos(x + dx, y + dy))
            }
        }
        return out
    }

    public func manhattan(to o: TilePos) -> Int { abs(x - o.x) + abs(y - o.y) }

    public static func + (a: TilePos, b: TilePos) -> TilePos { TilePos(a.x + b.x, a.y + b.y) }

    public var description: String { "(\(x),\(y))" }
}

/// A continuous position in tile space (not screen space).
public struct Vec2: Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public var tile: TilePos { TilePos(Int(x.rounded(.down)), Int(y.rounded(.down))) }
    public var length: Double { (x * x + y * y).squareRoot() }
    public var normalized: Vec2 { let l = length; return l > 1e-9 ? Vec2(x / l, y / l) : .zero }

    public func distance(to o: Vec2) -> Double { (self - o).length }

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
}

/// Isometric projection shared by rendering, input and art.
///
/// Screen space is SpriteKit space (y points up). The tile-space corner (x, y) is the TOP corner
/// of tile (x, y)'s diamond. The diamond's corners are:
///   top    = (x, y)
///   right  = (x+1, y)
///   bottom = (x+1, y+1)
///   left   = (x, y+1)
/// So a NORTH edge (constant y, from (x,y) to (x+1,y)) is the diamond's top-right edge, and a
/// WEST edge (constant x, from (x,y) to (x,y+1)) is the diamond's top-left edge.
public enum Iso {
    /// Width and height of one tile diamond in points at zoom 1.
    public static let tileWidth: Double = 64
    public static let tileHeight: Double = 32

    public static func toScreen(_ v: Vec2) -> CGPoint {
        CGPoint(x: (v.x - v.y) * tileWidth / 2, y: -(v.x + v.y) * tileHeight / 2)
    }

    public static func toTileSpace(_ p: CGPoint) -> Vec2 {
        let a = Double(p.x) / (tileWidth / 2)   // x - y
        let b = -Double(p.y) / (tileHeight / 2) // x + y
        return Vec2((a + b) / 2, (b - a) / 2)
    }

    /// Draw order: larger values are nearer the viewer and must be drawn on top.
    public static func depth(_ v: Vec2) -> Double { v.x + v.y }
}

public enum Facing: String, Codable, Sendable {
    case left, right

    /// Which way a sprite should face when moving by `delta` in tile space.
    public static func from(delta: Vec2, current: Facing) -> Facing {
        let sx = delta.x - delta.y
        if sx > 0.01 { return .right }
        if sx < -0.01 { return .left }
        return current
    }
}

/// Which side of a tile a fence edge sits on. Only north and west are stored; the south edge of
/// (x,y) is the north edge of (x,y+1), and the east edge of (x,y) is the west edge of (x+1,y).
public enum EdgeSide: String, Codable, Sendable, CaseIterable {
    case north, west
}

/// A unique tile edge.
public struct EdgeKey: Hashable, Codable, Sendable, CustomStringConvertible {
    public var x: Int
    public var y: Int
    public var side: EdgeSide

    public init(_ x: Int, _ y: Int, _ side: EdgeSide) {
        self.x = x
        self.y = y
        self.side = side
    }

    /// The edge shared by two 4-adjacent tiles, or nil if they are not adjacent.
    public static func between(_ a: TilePos, _ b: TilePos) -> EdgeKey? {
        let dx = b.x - a.x, dy = b.y - a.y
        switch (dx, dy) {
        case (0, -1): return EdgeKey(a.x, a.y, .north)
        case (0, 1): return EdgeKey(b.x, b.y, .north)
        case (-1, 0): return EdgeKey(a.x, a.y, .west)
        case (1, 0): return EdgeKey(b.x, b.y, .west)
        default: return nil
        }
    }

    /// The two tiles this edge separates.
    public var tiles: (TilePos, TilePos) {
        switch side {
        case .north: return (TilePos(x, y - 1), TilePos(x, y))
        case .west: return (TilePos(x - 1, y), TilePos(x, y))
        }
    }

    /// Endpoints in tile space.
    public var endpoints: (Vec2, Vec2) {
        switch side {
        case .north: return (Vec2(Double(x), Double(y)), Vec2(Double(x + 1), Double(y)))
        case .west: return (Vec2(Double(x), Double(y)), Vec2(Double(x), Double(y + 1)))
        }
    }

    public var midpoint: Vec2 {
        let (a, b) = endpoints
        return Vec2((a.x + b.x) / 2, (a.y + b.y) / 2)
    }

    public var description: String { "\(side)(\(x),\(y))" }
}
