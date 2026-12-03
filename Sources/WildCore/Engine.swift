import Foundation
import Observation

/// Time step handed to every system.
public struct TickContext {
    /// Scaled game seconds since the last tick (use for movement and animation).
    public let dt: Double
    /// Game days since the last tick (use for needs, money and decay rates).
    public let dtDays: Double

    public init(dt: Double, dtDays: Double) {
        self.dt = dt
        self.dtDays = dtDays
    }
}

/// A simulation system. Systems run in the order they were added to the engine.
public protocol GameSystem: AnyObject {
    func update(world: GameWorld, ctx: TickContext)
}

/// Every change the player can make goes through a command, so costs and rules live in one place
/// (WildSim's `ZooController`).
public enum ZooCommand {
    case paintTerrain(Terrain, [TilePos])
    case buildFence(FenceType, [EdgeKey])
    case removeFences([EdgeKey])
    /// Make this fence edge its enclosure's keeper gate.
    case setGate(EdgeKey)
    case placeObject(defId: String, at: TilePos, rotation: Int = 0)
    /// Removes the object, fence-less terrain stays. Refunds part of the cost.
    case bulldoze(TilePos)
    case adoptAnimal(speciesId: String, at: TilePos)
    case sellAnimal(id: Int)
    case hireStaff(StaffRole, at: TilePos?)
    case fireStaff(id: Int)
    case assignKeeper(staffId: Int, enclosureIds: [Int])
    case setAdmissionPrice(Double)
    /// Set what a food, drink or gift stand charges.
    case setObjectPrice(objectId: Int, price: Double)
    case renameEnclosure(id: Int, name: String)
}

public struct CommandResult {
    public var success: Bool
    public var message: String?
    public var cost: Double

    public init(success: Bool, message: String? = nil, cost: Double = 0) {
        self.success = success
        self.message = message
        self.cost = cost
    }

    public static func fail(_ msg: String) -> CommandResult { CommandResult(success: false, message: msg) }
}

public protocol ZooCommandHandler: AnyObject {
    /// Validate and apply. Deducts money on success.
    @discardableResult func apply(_ cmd: ZooCommand) -> CommandResult
    /// Validate only (for placement previews): the cost and whether it would succeed.
    func preview(_ cmd: ZooCommand) -> CommandResult
}

/// Runs the simulation. The renderer calls `tick(realDt:)` once per frame.
public final class GameEngine {
    public var world: GameWorld
    public private(set) var systems: [GameSystem] = []
    public weak var session: SessionState?

    public init(world: GameWorld) {
        self.world = world
    }

    public func add(_ system: GameSystem) { systems.append(system) }

    public func tick(realDt: Double) {
        let speed = session?.speed ?? .normal
        guard speed != .paused else { return }
        // Clamp to avoid huge jumps after a hitch; step in slices so fast speeds stay stable.
        var remaining = min(realDt, 0.25) * speed.multiplier
        while remaining > 1e-6 {
            let step = min(remaining, 1.0 / 30.0)
            remaining -= step
            let ctx = TickContext(dt: step, dtDays: step / ZooClock.secondsPerDay)
            for s in systems { s.update(world: world, ctx: ctx) }
        }
    }
}

/// What the player is doing with the mouse.
public enum Tool: Hashable {
    case select
    case terrain(Terrain)
    case path
    case fence(FenceType)
    case removeFence
    /// Move an enclosure's keeper gate to the clicked fence.
    case gate
    case object(String)
    case animal(String)
    case staff(StaffRole)
    case bulldoze
}

/// UI and input state shared between the HUD (WildUI) and the map (WildRender).
/// Observable so SwiftUI views update automatically.
@Observable
public final class SessionState {
    public var tool: Tool = .select
    public var selection: EntityRef?
    public var speed: GameSpeed = .normal
    public var hoverTile: TilePos?
    /// Short-lived feedback ("Not enough money"), shown as a toast by the HUD.
    public var toast: String?
    public var toastId: Int = 0
    /// Set by the renderer when a placement preview is active, for the HUD to show the price.
    public var previewCost: Double?
    /// Quarter turns applied to the next rotatable object placed (R turns it).
    public var placementRotation = 0
    /// HUD areas that scroll themselves (window coordinates, top-left origin): the map ignores wheel events there.
    @ObservationIgnored public var hudScrollAreas: [String: CGRect] = [:]
    /// Request the camera to centre on a tile (set by UI, consumed by the renderer).
    public var cameraFocusRequest: TilePos?
    public var showGrid: Bool = false

    public init() {}

    public func showToast(_ text: String) {
        toast = text
        toastId += 1
    }
}
