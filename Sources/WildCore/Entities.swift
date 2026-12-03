import Foundation

// All mutable game state lives in these plain model classes. Behaviour lives in the systems
// (WildSim, WildAnimals, WildPeople) that update them every tick. Rendering and UI only read them
// and send changes through `ZooCommand`.

// MARK: - Fences, objects, litter

public struct Fence: Codable, Sendable, Hashable {
    public var type: FenceType
    /// 1 = brand new, 0 = broken (a gap animals can walk through).
    public var health: Double

    public init(type: FenceType, health: Double = 1) {
        self.type = type
        self.health = health
    }

    public var isBroken: Bool { health <= 0 }
}

public final class PlacedObject: Codable, Identifiable {
    public let id: Int
    public var defId: String
    public var origin: TilePos
    /// 0...1. Trash cans fill up, restrooms get dirty. Maintenance resets it.
    public var dirtiness: Double = 0
    /// Purchases made this month (for the info panel).
    public var salesThisMonth: Int = 0
    public var revenueThisMonth: Double = 0
    /// The player's price for a stand; nil = the catalog price. Optional so older saves still load.
    public var customPrice: Double?
    /// What guests pay here now.
    public var price: Double { customPrice ?? def?.salePrice ?? 0 }
    /// Quarter turns (0...3) for rotatable objects; optional so older saves still load.
    private var turns: Int?

    public init(id: Int, defId: String, origin: TilePos, rotation: Int = 0) {
        self.id = id
        self.defId = defId
        self.origin = origin
        self.turns = rotation == 0 ? nil : ((rotation % 4) + 4) % 4
    }

    /// Which way the object faces, in quarter turns: 0 = front toward +y (screen down-left),
    /// 1 = toward +x (down-right), 2 = toward -y (up-right), 3 = toward -x (up-left).
    public var rotation: Int {
        get { turns ?? 0 }
        set { let r = ((newValue % 4) + 4) % 4; turns = r == 0 ? nil : r }
    }

    public var def: ObjectDef? { ObjectCatalog.def(defId) }
    public var tiles: [TilePos] {
        let d = def
        var out: [TilePos] = []
        for dy in 0..<(d?.height ?? 1) {
            for dx in 0..<(d?.width ?? 1) { out.append(TilePos(origin.x + dx, origin.y + dy)) }
        }
        return out
    }
}

public enum LitterKind: String, Codable, Sendable, CaseIterable {
    case trash   // dropped by guests on paths
    case dung    // left by animals inside enclosures
}

public struct Litter: Codable, Identifiable, Sendable, Hashable {
    public let id: Int
    public var kind: LitterKind
    public var pos: Vec2

    public init(id: Int, kind: LitterKind, pos: Vec2) {
        self.id = id
        self.kind = kind
        self.pos = pos
    }
}

// MARK: - Enclosures

public final class Enclosure: Codable, Identifiable {
    public let id: Int
    public var name: String
    public var tiles: Set<TilePos>
    /// 0...1 food level for any feeder kind without its own entry. Setting it fills every feeder to that level.
    public var food: Double = 0.5 { didSet { stock = nil } }
    /// Food level per feeder kind (hay rack, meat tray, fish bucket), so diets don't share a supply.
    /// Optional so older saves still load.
    private var stock: [String: Double]?

    /// 0...1 food left in this enclosure's feeders of the given kind.
    public func food(_ feederId: String) -> Double { stock?[feederId] ?? food }

    public func setFood(_ value: Double, for feederId: String) {
        var s = stock ?? [:]
        s[feederId] = max(0, min(1, value))
        stock = s
    }
    /// Cached suitability per species id (0...1), recomputed by WildAnimals.
    public var suitability: [String: Double] = [:]
    /// Human-readable issues for the info panel ("Elephants want more water").
    public var issues: [String] = []
    /// Path tiles adjacent to this enclosure that guests can view from (recomputed by WildSim).
    public var viewingTiles: [TilePos] = []
    /// The fence edge keepers walk through (chosen by WildSim; nil until one is found).
    public var gate: EdgeKey?

    public init(id: Int, name: String, tiles: Set<TilePos>) {
        self.id = id
        self.name = name
        self.tiles = tiles
    }
}

// MARK: - Animals

public enum Sex: String, Codable, Sendable { case male, female }

public enum AnimalState: String, Codable, Sendable {
    case idle, wandering, eating, drinking, sleeping, playing, swimming, socializing, escaped, sick
}

public final class Animal: Codable, Identifiable {
    public let id: Int
    public var speciesId: String
    public var name: String
    public var sex: Sex
    public var ageDays: Double
    public var pos: Vec2
    public var facing: Facing = .right
    public var state: AnimalState = .idle
    /// Seconds spent in the current state (drives animation and state changes).
    public var stateTime: Double = 0
    /// Current tile path being followed (next step first).
    public var path: [TilePos] = []
    public var enclosureId: Int?

    // Needs: 1 = fully satisfied, 0 = desperate.
    public var hunger: Double = 0.8
    public var thirst: Double = 0.8
    public var energy: Double = 0.8
    public var social: Double = 0.8
    public var environment: Double = 0.5
    public var fun: Double = 0.6
    public var health: Double = 1
    /// Overall happiness 0...1, computed by WildAnimals from the needs above.
    public var happiness: Double = 0.6
    /// Days remaining until birth, if pregnant.
    public var pregnancyDays: Double?
    /// Days a mother rests after a birth before she can conceive again.
    public var breedRestDays: Double?
    /// Short thoughts for the info panel ("I miss having friends around").
    public var thoughts: [String] = []

    public init(id: Int, speciesId: String, name: String, sex: Sex, ageDays: Double, pos: Vec2) {
        self.id = id
        self.speciesId = speciesId
        self.name = name
        self.sex = sex
        self.ageDays = ageDays
        self.pos = pos
    }

    public var species: SpeciesDef? { SpeciesCatalog.def(speciesId) }
    /// Animals under 1 year old are drawn with the baby sprite.
    public var isBaby: Bool { ageDays < 360 }
}

// MARK: - People

public enum GuestState: String, Codable, Sendable {
    case entering, walking, viewing, buying, eating, resting, usingRestroom, leaving, gone
}

public final class Guest: Codable, Identifiable {
    public let id: Int
    public var name: String
    /// 0..<8 appearance variant (shirt colour, hair, size), drawn by WildArt.
    public var look: Int
    public var pos: Vec2
    public var facing: Facing = .right
    public var state: GuestState = .entering
    public var stateTime: Double = 0
    public var path: [TilePos] = []
    /// What the guest is currently heading for.
    public var goal: EntityRef?

    public var hunger: Double = 0.8
    public var thirst: Double = 0.8
    public var energy: Double = 1
    public var bladder: Double = 1
    public var happiness: Double = 0.7
    public var cash: Double
    public var minutesInZoo: Double = 0
    public var seenSpecies: Set<String> = []
    public var thoughts: [String] = []
    /// Holding an empty wrapper/cup; drops it as litter unless a trash can is nearby.
    public var carryingTrash: Bool = false

    public init(id: Int, name: String, look: Int, pos: Vec2, cash: Double) {
        self.id = id
        self.name = name
        self.look = look
        self.pos = pos
        self.cash = cash
    }
}

public enum StaffTask: Codable, Sendable, Hashable {
    case feed(enclosureId: Int)
    case cleanDung(litterId: Int)
    case repairFence(EdgeKey)
    case emptyTrash(objectId: Int)
    case cleanRestroom(objectId: Int)
    case pickUpLitter(litterId: Int)
    case recapture(animalId: Int)
    case wander
}

public final class Staff: Codable, Identifiable {
    public let id: Int
    public var name: String
    public var role: StaffRole
    public var pos: Vec2
    public var facing: Facing = .right
    public var path: [TilePos] = []
    public var task: StaffTask?
    /// Seconds spent working on the current task once arrived.
    public var taskProgress: Double = 0
    /// Keepers can be assigned to specific enclosures; empty = all.
    public var assignedEnclosures: [Int] = []
    public var isWorking: Bool = false

    public init(id: Int, name: String, role: StaffRole, pos: Vec2) {
        self.id = id
        self.name = name
        self.role = role
        self.pos = pos
    }
}

// MARK: - References & messages

/// A reference to something in the world, used for selection, goals and messages.
public enum EntityRef: Codable, Sendable, Hashable {
    case animal(Int)
    case guest(Int)
    case staff(Int)
    case object(Int)
    case enclosure(Int)
    case tile(TilePos)
    case fence(EdgeKey)
}

public struct GameMessage: Codable, Sendable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable { case info, good, warning, bad }
    public let id: Int
    public var day: Double
    public var kind: Kind
    public var text: String
    public var subject: EntityRef?
}

// MARK: - Money & time

public enum LedgerCategory: String, Codable, Sendable, CaseIterable {
    case admissions, concessions, donations, animalSales
    case construction, animalPurchases, salaries, upkeep, animalFood

    public var isIncome: Bool {
        switch self {
        case .admissions, .concessions, .donations, .animalSales: return true
        default: return false
        }
    }

    public var displayName: String {
        switch self {
        case .admissions: return "Admissions"
        case .concessions: return "Food, drinks and gifts"
        case .donations: return "Donations"
        case .animalSales: return "Animal sales"
        case .construction: return "Construction"
        case .animalPurchases: return "Animal adoptions"
        case .salaries: return "Staff salaries"
        case .upkeep: return "Upkeep"
        case .animalFood: return "Animal food"
        }
    }
}

public struct MonthSummary: Codable, Sendable, Hashable {
    public var monthIndex: Int
    public var ledger: [LedgerCategory: Double]
    public var endingCash: Double
    public var rating: Double
    public var guests: Int

    public init(monthIndex: Int, ledger: [LedgerCategory: Double], endingCash: Double, rating: Double, guests: Int) {
        self.monthIndex = monthIndex
        self.ledger = ledger
        self.endingCash = endingCash
        self.rating = rating
        self.guests = guests
    }
}

public final class Finance: Codable {
    public var cash: Double
    public var admissionPrice: Double = 15
    /// Positive amounts for both income and expenses; category says which.
    public var thisMonth: [LedgerCategory: Double] = [:]
    public var history: [MonthSummary] = []

    public init(cash: Double) { self.cash = cash }

    public func record(_ cat: LedgerCategory, _ amount: Double) {
        thisMonth[cat, default: 0] += amount
        cash += cat.isIncome ? amount : -amount
    }

    public var monthIncome: Double { thisMonth.filter { $0.key.isIncome }.values.reduce(0, +) }
    public var monthExpenses: Double { thisMonth.filter { !$0.key.isIncome }.values.reduce(0, +) }
}

public enum GameSpeed: Int, Codable, Sendable, CaseIterable {
    case paused = 0, normal = 1, fast = 2, fastest = 4

    public var multiplier: Double { Double(rawValue) }
}

public struct ZooClock: Codable, Sendable {
    /// Real seconds per game day at normal speed.
    public static let secondsPerDay: Double = 30
    public static let daysPerMonth: Double = 30
    public static let monthNames = ["January", "February", "March", "April", "May", "June", "July",
                                    "August", "September", "October", "November", "December"]

    /// Days since the game started (fractional).
    public var day: Double = 0

    public init() {}

    public var monthIndex: Int { Int(day / Self.daysPerMonth) }
    public var dayOfMonth: Int { Int(day.truncatingRemainder(dividingBy: Self.daysPerMonth)) + 1 }
    public var month: Int { monthIndex % 12 }
    public var year: Int { monthIndex / 12 + 1 }
    /// 0...1 progress through the current day.
    public var timeOfDay: Double { day - day.rounded(.down) }
    public var displayDate: String { "\(Self.monthNames[month]) \(dayOfMonth), Year \(year)" }
}
