import Foundation
import WildCore

/// STUB: the Simulation team replaces the internals; keep the public API.
public enum SimModule {
    /// Systems in run order (clock, fences/enclosures, economy, rating, goals).
    public static func systems() -> [GameSystem] { [] }
}

/// Builds a fresh world for a scenario (terrain, entrance, starter paths/scenery).
public enum ScenarioFactory {
    public static func make(_ def: ScenarioDef, seed: UInt64 = 1) -> GameWorld {
        let w = GameWorld(scenario: def)
        for y in 0..<w.height { w.setTerrain(.path, at: TilePos(w.width / 2, y)) }
        return w
    }
}

/// Validates and applies player commands.
public final class ZooController: ZooCommandHandler {
    public let world: GameWorld

    public init(world: GameWorld) { self.world = world }

    @discardableResult public func apply(_ cmd: ZooCommand) -> CommandResult { .fail("Not implemented yet") }
    public func preview(_ cmd: ZooCommand) -> CommandResult { .fail("Not implemented yet") }
}
