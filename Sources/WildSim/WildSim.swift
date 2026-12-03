import Foundation
import WildCore

/// Simulation module: player commands, scenario setup, clock/economy, fences, enclosures, rating, goals.
public enum SimModule {
    /// Systems in run order (clock, fences/enclosures, economy, rating, goals).
    public static func systems() -> [GameSystem] {
        [ClockSystem(), FenceDecaySystem(), EnclosureSystem(), RatingSystem(), GoalsSystem()]
    }
}

/// Builds a fresh world for a scenario (terrain, entrance, starter paths/scenery).
public enum ScenarioFactory {
    public static func make(_ def: ScenarioDef, seed: UInt64 = 1) -> GameWorld {
        ScenarioBuilder.build(def, seed: seed)
    }
}

/// Validates and applies player commands.
public final class ZooController: ZooCommandHandler {
    public let world: GameWorld
    /// Randomness for names and sexes of new animals and staff.
    var rng: SeededRandom

    public init(world: GameWorld) {
        self.world = world
        self.rng = SeededRandom(seed: UInt64(truncatingIfNeeded: 0x5EED_2A11 &+ world.width &* 7919 &+ world.objects.count))
    }

    @discardableResult public func apply(_ cmd: ZooCommand) -> CommandResult { run(cmd, commit: true) }
    public func preview(_ cmd: ZooCommand) -> CommandResult { run(cmd, commit: false) }
}
