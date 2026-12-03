import Foundation

/// Poses an animal sprite can be drawn in. Walk/swim have several frames; the rest are single frames
/// unless the art module says otherwise via `SpriteKey.frameCount`.
public enum AnimalPose: String, Codable, Sendable, CaseIterable {
    case stand, walk, eat, sleep, swim
}

public enum PersonPose: String, Codable, Sendable, CaseIterable {
    case stand, walk, sit, work
}

public enum PersonKind: Hashable, Codable, Sendable {
    case guest(look: Int)   // 0..<8
    case staff(StaffRole)
}

public enum UIIcon: String, Codable, Sendable, CaseIterable {
    case cash, rating, guests, calendar, animalHappiness, terrain, path, fence, scenery, buildings,
         animals, staff, bulldoze, select, finances, goals, save, pause, play, fast, fastest, food, warning
}

/// The contract between game code and WildArt. Every visual the game draws is requested by key.
public enum SpriteKey: Hashable {
    /// Ground tile diamond. `variant` 0..<4 gives subtle painterly variation.
    case terrain(Terrain, variant: Int)
    /// A fence segment on a north (top-right) or west (top-left) tile edge.
    case fence(FenceType, side: EdgeSide, damaged: Bool)
    /// The keeper gate in an enclosure's fence: a fence segment with a hinged door staff walk through.
    case gate(FenceType, side: EdgeSide)
    /// A placed object by `ObjectDef.id`.
    case object(String)
    /// A rotatable object turned 1...3 quarter turns (rotation 0 uses `.object`).
    case turnedObject(String, rotation: Int)
    /// Animals are drawn facing RIGHT; the renderer mirrors them for left.
    /// `female` only changes the look where the species shows it (adult lionesses have no mane).
    case animal(species: String, pose: AnimalPose, frame: Int, baby: Bool, female: Bool = false)
    /// People are drawn facing RIGHT; the renderer mirrors them for left.
    case person(PersonKind, pose: PersonPose, frame: Int)
    case litter(LitterKind)
    case icon(UIIcon)

    public static let walkFrames = 4
    public static let swimFrames = 2

    /// Number of animation frames for an animal pose.
    public static func frameCount(_ pose: AnimalPose) -> Int {
        switch pose {
        case .walk: return walkFrames
        case .swim: return swimFrames
        default: return 1
        }
    }

    public static func frameCount(_ pose: PersonPose) -> Int {
        pose == .walk ? walkFrames : 1
    }
}

public extension SpriteKey {
    /// The sprite for an object at a given rotation.
    static func object(_ id: String, rotation: Int) -> SpriteKey {
        let r = ((rotation % 4) + 4) % 4
        return r == 0 || ObjectCatalog.def(id)?.isRotatable != true ? .object(id) : .turnedObject(id, rotation: r)
    }
}
