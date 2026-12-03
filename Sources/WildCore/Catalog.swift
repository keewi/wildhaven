import Foundation

// MARK: - Terrain

public enum Terrain: String, Codable, Sendable, CaseIterable {
    case grass, savanna, dirt, sand, rock, snow, water, path

    public var displayName: String {
        switch self {
        case .grass: return "Grass"
        case .savanna: return "Savanna grass"
        case .dirt: return "Dirt"
        case .sand: return "Sand"
        case .rock: return "Rocky ground"
        case .snow: return "Snow"
        case .water: return "Water"
        case .path: return "Path"
        }
    }

    /// Cost to paint one tile.
    public var cost: Double {
        switch self {
        case .grass, .dirt: return 5
        case .savanna, .sand: return 8
        case .rock, .snow: return 12
        case .water: return 20
        case .path: return 15
        }
    }

    /// Terrains shown in the terrain palette (path has its own tool).
    public static let paintable: [Terrain] = [.grass, .savanna, .dirt, .sand, .rock, .snow, .water]
}

// MARK: - Fences

public enum FenceType: String, Codable, Sendable, CaseIterable {
    case wood, chainLink, stone, glass

    public var displayName: String {
        switch self {
        case .wood: return "Wooden fence"
        case .chainLink: return "Chain-link fence"
        case .stone: return "Stone wall"
        case .glass: return "Glass barrier"
        }
    }

    public var cost: Double {
        switch self {
        case .wood: return 40
        case .chainLink: return 60
        case .stone: return 90
        case .glass: return 120
        }
    }

    /// Health lost per game day (fences decay; maintenance workers repair them).
    public var decayPerDay: Double {
        switch self {
        case .wood: return 0.012
        case .chainLink: return 0.008
        case .stone: return 0.004
        case .glass: return 0.006
        }
    }

    /// Strength class. Animals with a higher `escapeStrength` than this can break through weak fences.
    public var strength: Int {
        switch self {
        case .wood: return 1
        case .chainLink: return 2
        case .stone: return 3
        case .glass: return 2
        }
    }

    /// Guests can see through low/clear barriers, which improves viewing.
    public var guestsCanSeeThrough: Bool { self != .stone }
}

// MARK: - Placeable objects

public enum ObjectCategory: String, Codable, Sendable, CaseIterable {
    case scenery      // trees, rocks, bushes: decorate enclosures and paths
    case shelter      // animal shelters/caves
    case enrichment   // animal toys
    case feeder       // food put out for animals (keepers refill it)
    case waterTrough  // drinking water for animals
    case foodStand
    case drinkStand
    case giftShop
    case restroom
    case bench
    case trashCan
    case entrance

    /// Guest buildings must be placed on a non-path tile next to a path tile.
    public var isGuestBuilding: Bool {
        switch self {
        case .foodStand, .drinkStand, .giftShop, .restroom: return true
        default: return false
        }
    }

    /// Benches and trash cans go directly on path tiles; guests walk past them.
    public var isPathFurniture: Bool { self == .bench || self == .trashCan }
}

public struct ObjectDef: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var category: ObjectCategory
    public var cost: Double
    public var upkeepPerMonth: Double
    /// Price a guest pays for one purchase (food, drink, souvenir). 0 if nothing is sold.
    public var salePrice: Double
    /// Footprint in tiles (all v1 objects are 1×1).
    public var width: Int = 1
    public var height: Int = 1
    /// How much this object adds to guests' enjoyment of the area around it (0...1).
    public var appeal: Double
    /// Stands: how much one purchase fills hunger or thirst (0...1), and the extra happiness it brings.
    public var fill: Double = 1
    public var joy: Double = 0
    /// Drinks that perk guests up (coffee) add this much energy.
    public var energyBoost: Double = 0
    /// Seats: how fast guests rest here (1 = a plain bench) and whether they like eating at it.
    public var restRate: Double = 1
    public var isTable: Bool = false

    public init(id: String, name: String, category: ObjectCategory, cost: Double, upkeepPerMonth: Double = 0,
                salePrice: Double = 0, appeal: Double = 0.1, fill: Double = 1, joy: Double = 0,
                energyBoost: Double = 0, restRate: Double = 1, isTable: Bool = false) {
        self.fill = fill
        self.joy = joy
        self.energyBoost = energyBoost
        self.restRate = restRate
        self.isTable = isTable
        self.id = id
        self.name = name
        self.category = category
        self.cost = cost
        self.upkeepPerMonth = upkeepPerMonth
        self.salePrice = salePrice
        self.appeal = appeal
    }
}

public enum ObjectCatalog {
    public static let all: [ObjectDef] = [
        // Scenery
        ObjectDef(id: "acacia", name: "Acacia tree", category: .scenery, cost: 150, appeal: 0.15),
        ObjectDef(id: "oak", name: "Leafy tree", category: .scenery, cost: 120, appeal: 0.12),
        ObjectDef(id: "pine", name: "Pine tree", category: .scenery, cost: 120, appeal: 0.12),
        ObjectDef(id: "palm", name: "Palm tree", category: .scenery, cost: 160, appeal: 0.15),
        ObjectDef(id: "bush", name: "Bush", category: .scenery, cost: 50, appeal: 0.08),
        ObjectDef(id: "tallGrass", name: "Tall grass", category: .scenery, cost: 30, appeal: 0.05),
        ObjectDef(id: "boulder", name: "Boulder", category: .scenery, cost: 80, appeal: 0.08),
        ObjectDef(id: "iceRock", name: "Ice rock", category: .scenery, cost: 200, appeal: 0.12),
        ObjectDef(id: "flowerBed", name: "Flower bed", category: .scenery, cost: 70, appeal: 0.2),
        // Animal facilities
        ObjectDef(id: "shelter", name: "Animal shelter", category: .shelter, cost: 600, upkeepPerMonth: 25, appeal: 0.05),
        ObjectDef(id: "rockCave", name: "Rock cave", category: .shelter, cost: 800, upkeepPerMonth: 25, appeal: 0.1),
        ObjectDef(id: "hayRack", name: "Hay rack", category: .feeder, cost: 200, upkeepPerMonth: 10, appeal: 0.02),
        ObjectDef(id: "meatTray", name: "Meat tray", category: .feeder, cost: 250, upkeepPerMonth: 10, appeal: 0.02),
        ObjectDef(id: "fishBucket", name: "Fish bucket", category: .feeder, cost: 150, upkeepPerMonth: 10, appeal: 0.02),
        ObjectDef(id: "waterTrough", name: "Water trough", category: .waterTrough, cost: 180, upkeepPerMonth: 10, appeal: 0.02),
        ObjectDef(id: "logToy", name: "Log pile", category: .enrichment, cost: 250, appeal: 0.05),
        ObjectDef(id: "ballToy", name: "Big ball", category: .enrichment, cost: 300, appeal: 0.08),
        ObjectDef(id: "scratchPost", name: "Scratching post", category: .enrichment, cost: 280, appeal: 0.05),
        ObjectDef(id: "leafFeeder", name: "Leaf feeder", category: .enrichment, cost: 350, upkeepPerMonth: 10, appeal: 0.08),
        ObjectDef(id: "mudWallow", name: "Mud wallow", category: .enrichment, cost: 400, appeal: 0.06),
        ObjectDef(id: "iceBlock", name: "Ice treat block", category: .enrichment, cost: 220, upkeepPerMonth: 20, appeal: 0.08),
        ObjectDef(id: "sprinkler", name: "Mist sprinkler", category: .enrichment, cost: 450, upkeepPerMonth: 15, appeal: 0.1),
        ObjectDef(id: "sandPit", name: "Dust bath", category: .enrichment, cost: 260, appeal: 0.04),
        // Guest buildings
        ObjectDef(id: "snackStand", name: "Snack stand", category: .foodStand, cost: 1200, upkeepPerMonth: 300, salePrice: 4, appeal: 0.1, joy: 0.04),
        ObjectDef(id: "pizzaStand", name: "Pizza stand", category: .foodStand, cost: 1800, upkeepPerMonth: 380, salePrice: 6, appeal: 0.12, joy: 0.07),
        ObjectDef(id: "iceCreamCart", name: "Ice cream cart", category: .foodStand, cost: 900, upkeepPerMonth: 160, salePrice: 3, appeal: 0.14, fill: 0.4, joy: 0.09),
        ObjectDef(id: "drinkStand", name: "Drink stand", category: .drinkStand, cost: 1000, upkeepPerMonth: 250, salePrice: 3, appeal: 0.1, joy: 0.03),
        ObjectDef(id: "lemonadeCart", name: "Lemonade cart", category: .drinkStand, cost: 700, upkeepPerMonth: 120, salePrice: 2, appeal: 0.1, fill: 0.7, joy: 0.03),
        ObjectDef(id: "coffeeKiosk", name: "Coffee kiosk", category: .drinkStand, cost: 1100, upkeepPerMonth: 220, salePrice: 4, appeal: 0.1, fill: 0.8, joy: 0.03, energyBoost: 0.35),
        ObjectDef(id: "giftShop", name: "Gift shop", category: .giftShop, cost: 2500, upkeepPerMonth: 500, salePrice: 9, appeal: 0.15, joy: 0.06),
        ObjectDef(id: "balloonCart", name: "Balloon cart", category: .giftShop, cost: 800, upkeepPerMonth: 100, salePrice: 3, appeal: 0.16, joy: 0.05),
        ObjectDef(id: "restroom", name: "Restroom", category: .restroom, cost: 1500, upkeepPerMonth: 200, appeal: 0),
        ObjectDef(id: "bench", name: "Bench", category: .bench, cost: 100, upkeepPerMonth: 5, appeal: 0.05),
        ObjectDef(id: "logSeat", name: "Log seat", category: .bench, cost: 40, appeal: 0.03, restRate: 0.7),
        ObjectDef(id: "shadeBench", name: "Shaded bench", category: .bench, cost: 220, upkeepPerMonth: 6, appeal: 0.08, restRate: 1.5),
        ObjectDef(id: "picnicTable", name: "Picnic table", category: .bench, cost: 250, upkeepPerMonth: 8, appeal: 0.07, restRate: 1.1, isTable: true),
        ObjectDef(id: "cafeTable", name: "Café table", category: .bench, cost: 300, upkeepPerMonth: 10, appeal: 0.1, restRate: 1.2, isTable: true),
        ObjectDef(id: "trashCan", name: "Trash can", category: .trashCan, cost: 60, upkeepPerMonth: 5, appeal: 0),
        ObjectDef(id: "entranceGate", name: "Zoo entrance", category: .entrance, cost: 0, appeal: 0.2),
    ]

    private static let byId: [String: ObjectDef] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func def(_ id: String) -> ObjectDef? { byId[id] }

    /// Objects shown in the build palette (the entrance is pre-placed and cannot be bought).
    public static var buildable: [ObjectDef] { all.filter { $0.category != .entrance } }
}

// MARK: - Species

public struct SpeciesDef: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var cost: Double
    /// Preferred share of each terrain inside the enclosure. Values sum to ~1.
    public var terrainPrefs: [Terrain: Double]
    /// Minimum enclosure tiles needed per animal.
    public var tilesPerAnimal: Int
    /// Preferred group size range.
    public var groupMin: Int
    public var groupMax: Int
    /// Object ids this species likes having in its enclosure.
    public var likedObjects: [String]
    /// The weakest fence this species respects. If a fence's strength is lower, unhappy animals may break it.
    public var minFenceStrength: Int
    /// Can enter water tiles.
    public var swims: Bool
    /// How much guests love seeing this animal (0...1).
    public var popularity: Double
    /// Walking speed in tiles per game-second.
    public var walkSpeed: Double
    public var lifespanYears: Double
    public var gestationDays: Double
    /// Monthly food cost per animal.
    public var foodCostPerMonth: Double
    /// One-line description for the adopt panel.
    public var blurb: String
}

public enum SpeciesCatalog {
    public static let all: [SpeciesDef] = [
        SpeciesDef(id: "elephant", name: "Elephant", cost: 9000,
                   terrainPrefs: [.savanna: 0.6, .dirt: 0.25, .water: 0.15],
                   tilesPerAnimal: 30, groupMin: 2, groupMax: 6, likedObjects: ["acacia", "boulder", "logToy"],
                   minFenceStrength: 3, swims: true, popularity: 0.95, walkSpeed: 0.7, lifespanYears: 60,
                   gestationDays: 120, foodCostPerMonth: 750,
                   blurb: "Gentle giants who need lots of room, a waterhole and company."),
        SpeciesDef(id: "lion", name: "Lion", cost: 6500,
                   terrainPrefs: [.savanna: 0.7, .dirt: 0.15, .rock: 0.15],
                   tilesPerAnimal: 20, groupMin: 2, groupMax: 5, likedObjects: ["acacia", "boulder", "rockCave"],
                   minFenceStrength: 2, swims: false, popularity: 0.9, walkSpeed: 0.9, lifespanYears: 15,
                   gestationDays: 60, foodCostPerMonth: 550,
                   blurb: "Spend most of the day lounging, so give them shade and rocks."),
        SpeciesDef(id: "zebra", name: "Zebra", cost: 2500,
                   terrainPrefs: [.savanna: 0.75, .dirt: 0.15, .water: 0.1],
                   tilesPerAnimal: 12, groupMin: 3, groupMax: 10, likedObjects: ["acacia", "tallGrass"],
                   minFenceStrength: 1, swims: false, popularity: 0.6, walkSpeed: 1.1, lifespanYears: 25,
                   gestationDays: 90, foodCostPerMonth: 200,
                   blurb: "Herd animals that feel safest in a group."),
        SpeciesDef(id: "giraffe", name: "Giraffe", cost: 7000,
                   terrainPrefs: [.savanna: 0.8, .dirt: 0.2],
                   tilesPerAnimal: 25, groupMin: 2, groupMax: 6, likedObjects: ["acacia", "palm"],
                   minFenceStrength: 2, swims: false, popularity: 0.85, walkSpeed: 0.8, lifespanYears: 25,
                   gestationDays: 110, foodCostPerMonth: 375,
                   blurb: "Tall browsers that love acacia trees."),
        SpeciesDef(id: "penguin", name: "Penguin", cost: 1500,
                   terrainPrefs: [.snow: 0.5, .water: 0.35, .rock: 0.15],
                   tilesPerAnimal: 4, groupMin: 4, groupMax: 16, likedObjects: ["iceRock", "ballToy"],
                   minFenceStrength: 1, swims: true, popularity: 0.8, walkSpeed: 0.6, lifespanYears: 20,
                   gestationDays: 40, foodCostPerMonth: 100,
                   blurb: "Social swimmers that need snow and cold water. Use a glass barrier for the best view."),
        SpeciesDef(id: "hippo", name: "Hippo", cost: 8000,
                   terrainPrefs: [.water: 0.45, .dirt: 0.35, .grass: 0.2],
                   tilesPerAnimal: 22, groupMin: 2, groupMax: 6, likedObjects: ["boulder", "tallGrass", "palm"],
                   minFenceStrength: 3, swims: true, popularity: 0.85, walkSpeed: 0.6, lifespanYears: 45,
                   gestationDays: 100, foodCostPerMonth: 600,
                   blurb: "Spend their days wallowing. Give them a big pool, a muddy bank and a sturdy wall."),
        SpeciesDef(id: "kangaroo", name: "Kangaroo", cost: 3500,
                   terrainPrefs: [.grass: 0.55, .dirt: 0.3, .sand: 0.15],
                   tilesPerAnimal: 12, groupMin: 3, groupMax: 10, likedObjects: ["oak", "bush", "tallGrass"],
                   minFenceStrength: 2, swims: false, popularity: 0.7, walkSpeed: 1.2, lifespanYears: 20,
                   gestationDays: 35, foodCostPerMonth: 180,
                   blurb: "Bouncy grazers that live in mobs. A wooden fence won't stop a determined hop."),
        SpeciesDef(id: "flamingo", name: "Flamingo", cost: 2000,
                   terrainPrefs: [.water: 0.45, .sand: 0.4, .grass: 0.15],
                   tilesPerAnimal: 4, groupMin: 6, groupMax: 20, likedObjects: ["palm", "flowerBed"],
                   minFenceStrength: 1, swims: true, popularity: 0.75, walkSpeed: 0.7, lifespanYears: 40,
                   gestationDays: 30, foodCostPerMonth: 120,
                   blurb: "Wading birds that only feel at home in a big flock around a sandy lagoon."),
        SpeciesDef(id: "polarBear", name: "Polar bear", cost: 8500,
                   terrainPrefs: [.snow: 0.55, .water: 0.3, .rock: 0.15],
                   tilesPerAnimal: 26, groupMin: 2, groupMax: 4, likedObjects: ["iceRock", "ballToy", "rockCave"],
                   minFenceStrength: 3, swims: true, popularity: 0.92, walkSpeed: 0.75, lifespanYears: 25,
                   gestationDays: 70, foodCostPerMonth: 650,
                   blurb: "Powerful swimmers who need snow, deep cold water and a stone wall."),
    ]

    private static let byId: [String: SpeciesDef] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func def(_ id: String) -> SpeciesDef? { byId[id] }
}

// MARK: - Staff

public enum StaffRole: String, Codable, Sendable, CaseIterable {
    case keeper, maintenance

    public var displayName: String {
        switch self {
        case .keeper: return "Zookeeper"
        case .maintenance: return "Maintenance worker"
        }
    }

    public var salaryPerMonth: Double {
        switch self {
        case .keeper: return 3000
        case .maintenance: return 2250
        }
    }

    public var blurb: String {
        switch self {
        case .keeper: return "Feeds animals and cleans enclosures."
        case .maintenance: return "Repairs fences, empties trash and picks up litter."
        }
    }
}

// MARK: - Scenarios

public struct ScenarioGoal: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case zooRating        // reach rating >= target (0...100)
        case guestsInZoo      // have >= target guests at once
        case cash             // have >= target cash
        case speciesCount     // exhibit >= target different species
        case animalHappiness  // average animal happiness >= target (0...100)
        case totalVisitors    // guests who have ever visited
        case monthlyProfit    // profit in the last finished month
        case standSales       // food, drink and gift sales in a month (this or last)
        case babiesBorn       // babies born in this zoo
        case animalCount      // animals living in enclosures
    }

    public var kind: Kind
    public var target: Double
    /// Days the goal must stay met before it counts (nil = the moment it's reached).
    public var holdDays: Double?
    /// Cash a donor sends when the goal is completed.
    public var reward: Double?

    public init(_ kind: Kind, _ target: Double, hold: Double? = nil, reward: Double? = nil) {
        self.kind = kind
        self.target = target
        self.holdDays = hold
        self.reward = reward
    }

    public var description: String {
        let t = Int(target)
        let base: String
        switch kind {
        case .zooRating: base = "Reach a zoo rating of \(t)"
        case .guestsInZoo: base = "Have \(t) guests in the zoo"
        case .cash: base = "Have $\(t.formatted()) in the bank"
        case .speciesCount: base = "Exhibit \(t) different species"
        case .animalHappiness: base = "Keep average animal happiness at \(t)%"
        case .totalVisitors: base = "Welcome \(t.formatted()) visitors"
        case .monthlyProfit: base = "Make a $\(t.formatted()) profit in a month"
        case .standSales: base = "Sell $\(t.formatted()) of food, drinks and gifts in a month"
        case .babiesBorn: base = t == 1 ? "Welcome a baby animal" : "Welcome \(t) baby animals"
        case .animalCount: base = "Care for \(t) animals"
        }
        guard let h = holdDays, h > 0 else { return base }
        return base + " for \(Int(h)) days"
    }
}

/// Bronze for the main goals, silver for also finishing the silver goals, gold for the gold goals on top.
public enum Medal: Int, Codable, Sendable, Comparable, CaseIterable {
    case bronze = 1, silver, gold
    public static func < (a: Medal, b: Medal) -> Bool { a.rawValue < b.rawValue }
    public var name: String {
        switch self { case .bronze: return "Bronze"; case .silver: return "Silver"; case .gold: return "Gold" }
    }
}

public struct ScenarioDef: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var blurb: String
    public var startingCash: Double
    public var mapWidth: Int
    public var mapHeight: Int
    public var goals: [ScenarioGoal]
    /// Days allowed to meet all goals; nil for sandbox.
    public var deadlineDays: Double?
    /// Species available to adopt (empty = all).
    public var allowedSpecies: [String]
    /// Pre-built starter content.
    public var starterKit: Bool
    /// Extra goals for a silver medal (optional so older saves still load).
    public var bonusGoals: [ScenarioGoal]?
    /// Harder goals for gold, on top of the silver ones.
    public var goldGoals: [ScenarioGoal]?
    /// Position in the campaign (1 = first); nil for free-play maps like the sandbox.
    public var campaignStep: Int?

    public init(id: String, name: String, blurb: String, startingCash: Double, mapWidth: Int, mapHeight: Int,
                goals: [ScenarioGoal], deadlineDays: Double?, allowedSpecies: [String], starterKit: Bool) {
        self.id = id
        self.name = name
        self.blurb = blurb
        self.startingCash = startingCash
        self.mapWidth = mapWidth
        self.mapHeight = mapHeight
        self.goals = goals
        self.deadlineDays = deadlineDays
        self.allowedSpecies = allowedSpecies
        self.starterKit = starterKit
    }

    public func with(step: Int, silver: [ScenarioGoal], gold: [ScenarioGoal]) -> ScenarioDef {
        var s = self
        s.campaignStep = step; s.bonusGoals = silver; s.goldGoals = gold
        return s
    }

    /// Silver goals.
    public var bonus: [ScenarioGoal] { bonusGoals ?? [] }
    public var silver: [ScenarioGoal] { bonus }
    public var gold: [ScenarioGoal] { goldGoals ?? [] }

    /// The goals of one tier.
    public func goals(_ tier: GoalTier) -> [ScenarioGoal] {
        switch tier {
        case .bronze: return goals
        case .silver: return silver
        case .gold: return gold
        }
    }
}

/// Which medal a goal counts toward.
public enum GoalTier: Int, Sendable, CaseIterable, Hashable {
    case bronze, silver, gold
    public var medal: Medal {
        switch self { case .bronze: return .bronze; case .silver: return .silver; case .gold: return .gold }
    }
    public var name: String { medal.name }
}

public enum ScenarioCatalog {
    /// Campaign scenarios in order, then free play. Each campaign step unlocks the next.
    public static let all: [ScenarioDef] = [
        ScenarioDef(id: "firstSteps", name: "First steps",
                    blurb: "A quiet patch of land and a small budget. Build your first exhibit and welcome your first guests.",
                    startingCash: 40_000, mapWidth: 48, mapHeight: 48,
                    goals: [ScenarioGoal(.speciesCount, 2, reward: 3_000), ScenarioGoal(.guestsInZoo, 40, reward: 3_000),
                            ScenarioGoal(.zooRating, 55)],
                    deadlineDays: 360, allowedSpecies: ["zebra", "penguin", "lion"], starterKit: true)
            .with(step: 1,
                  silver: [ScenarioGoal(.totalVisitors, 400)],
                  gold: [ScenarioGoal(.speciesCount, 3), ScenarioGoal(.zooRating, 65)]),
        ScenarioDef(id: "savannaDreams", name: "Savanna dreams",
                    blurb: "Create a thriving African savanna area with happy elephants and giraffes.",
                    startingCash: 70_000, mapWidth: 64, mapHeight: 64,
                    goals: [ScenarioGoal(.speciesCount, 4, reward: 5_000), ScenarioGoal(.animalHappiness, 75, hold: 20, reward: 5_000),
                            ScenarioGoal(.zooRating, 65)],
                    deadlineDays: 720, allowedSpecies: [], starterKit: true)
            .with(step: 2,
                  silver: [ScenarioGoal(.babiesBorn, 1), ScenarioGoal(.standSales, 2_000)],
                  gold: [ScenarioGoal(.babiesBorn, 3), ScenarioGoal(.zooRating, 75)]),
        ScenarioDef(id: "riverbank", name: "Riverbank rescue",
                    blurb: "A river zoo needs new homes for hippos and flamingos. Dig pools, keep the water animals happy and win back the crowds.",
                    startingCash: 60_000, mapWidth: 56, mapHeight: 56,
                    goals: [ScenarioGoal(.speciesCount, 3, reward: 4_000), ScenarioGoal(.animalHappiness, 70, hold: 15, reward: 4_000),
                            ScenarioGoal(.guestsInZoo, 60)],
                    deadlineDays: 540, allowedSpecies: ["hippo", "flamingo", "zebra", "elephant"], starterKit: true)
            .with(step: 3,
                  silver: [ScenarioGoal(.animalCount, 12), ScenarioGoal(.monthlyProfit, 3_000)],
                  gold: [ScenarioGoal(.animalHappiness, 80, hold: 15), ScenarioGoal(.guestsInZoo, 100)]),
        ScenarioDef(id: "iceAndOutback", name: "Ice and outback",
                    blurb: "Bare land and two climates: build a frozen coast for polar bears and penguins and a grassy run for kangaroos.",
                    startingCash: 85_000, mapWidth: 64, mapHeight: 64,
                    goals: [ScenarioGoal(.speciesCount, 3, reward: 6_000), ScenarioGoal(.zooRating, 60, reward: 6_000),
                            ScenarioGoal(.cash, 60_000)],
                    deadlineDays: 720, allowedSpecies: ["polarBear", "penguin", "kangaroo", "lion"], starterKit: false)
            .with(step: 4,
                  silver: [ScenarioGoal(.animalHappiness, 80, hold: 10), ScenarioGoal(.totalVisitors, 2_000)],
                  gold: [ScenarioGoal(.babiesBorn, 2), ScenarioGoal(.cash, 100_000)]),
        ScenarioDef(id: "feastAndFun", name: "Feast and fun",
                    blurb: "Guests come hungry. Build a lively food plaza with stands, seats and fair prices, and turn snacks into profit.",
                    startingCash: 50_000, mapWidth: 56, mapHeight: 56,
                    goals: [ScenarioGoal(.standSales, 4_000, reward: 5_000), ScenarioGoal(.guestsInZoo, 90, reward: 5_000),
                            ScenarioGoal(.monthlyProfit, 5_000)],
                    deadlineDays: 540, allowedSpecies: ["zebra", "giraffe", "lion", "penguin", "flamingo"], starterKit: true)
            .with(step: 5,
                  silver: [ScenarioGoal(.zooRating, 70), ScenarioGoal(.totalVisitors, 3_000)],
                  gold: [ScenarioGoal(.standSales, 8_000), ScenarioGoal(.monthlyProfit, 10_000)]),
        ScenarioDef(id: "happyHerds", name: "Happy herds",
                    blurb: "A zoo known for content animals. Give every group the toys, terrain and company it loves, and raise the next generation.",
                    startingCash: 90_000, mapWidth: 64, mapHeight: 64,
                    goals: [ScenarioGoal(.speciesCount, 5, reward: 6_000), ScenarioGoal(.babiesBorn, 3, reward: 6_000),
                            ScenarioGoal(.animalHappiness, 85, hold: 30)],
                    deadlineDays: 720, allowedSpecies: [], starterKit: false)
            .with(step: 6,
                  silver: [ScenarioGoal(.animalCount, 25), ScenarioGoal(.zooRating, 75)],
                  gold: [ScenarioGoal(.babiesBorn, 8), ScenarioGoal(.animalHappiness, 90, hold: 20)]),
        ScenarioDef(id: "grandZoo", name: "Wildhaven grand",
                    blurb: "The big one. A huge site, every species and a city full of visitors. Build the finest zoo in the land.",
                    startingCash: 120_000, mapWidth: 80, mapHeight: 80,
                    goals: [ScenarioGoal(.speciesCount, 8, reward: 10_000), ScenarioGoal(.guestsInZoo, 150, reward: 10_000),
                            ScenarioGoal(.zooRating, 80, hold: 15), ScenarioGoal(.cash, 150_000)],
                    deadlineDays: 1_080, allowedSpecies: [], starterKit: false)
            .with(step: 7,
                  silver: [ScenarioGoal(.totalVisitors, 8_000), ScenarioGoal(.animalHappiness, 80, hold: 30)],
                  gold: [ScenarioGoal(.zooRating, 90), ScenarioGoal(.guestsInZoo, 250)]),
        ScenarioDef(id: "sandbox", name: "Sandbox",
                    blurb: "Lots of money, lots of land and no goals. Build the zoo you want.",
                    startingCash: 500_000, mapWidth: 80, mapHeight: 80,
                    goals: [], deadlineDays: nil, allowedSpecies: [], starterKit: false),
    ]

    /// The campaign, in order.
    public static var campaign: [ScenarioDef] {
        all.filter { $0.campaignStep != nil }.sorted { ($0.campaignStep ?? 0) < ($1.campaignStep ?? 0) }
    }

    /// The scenario the campaign leads to after `id`, if any.
    public static func next(after id: String) -> ScenarioDef? {
        guard let step = def(id)?.campaignStep else { return nil }
        return campaign.first { $0.campaignStep == step + 1 }
    }

    public static func def(_ id: String) -> ScenarioDef? { all.first { $0.id == id } }
}

public extension SpeciesDef {
    /// The feeder this species eats from: grazers and browsers (incl. hippos and kangaroos) take hay,
    /// lions meat, penguins, flamingos and polar bears fish.
    var feederId: String {
        switch id {
        case "lion": return "meatTray"
        case "penguin", "flamingo", "polarBear": return "fishBucket"
        default: return "hayRack"
        }
    }
}

public extension ObjectDef {
    /// Objects whose facing matters and can be turned before placing (R).
    var isRotatable: Bool { category == .bench }

    /// What guests think is a fair price for this item; charging more upsets them, less pleases them.
    var fairPrice: Double { (salePrice * 1.3).rounded() }
}


/// How much each species enjoys each toy. Playing with a loved toy clears boredom fast; one they don't
/// care for barely helps. Any toy not listed for a species is a plain "likes it".
public enum ToyFit {
    public enum Level: Int, Comparable, Sendable {
        case meh, likes, loves
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
        /// Multiplier on how fast playing raises fun.
        public var multiplier: Double {
            switch self { case .meh: return 0.25; case .likes: return 1.0; case .loves: return 2.2 }
        }
        public var label: String {
            switch self { case .meh: return "Not interested"; case .likes: return "Likes it"; case .loves: return "Loves it" }
        }
    }

    static let table: [String: (loves: Set<String>, meh: Set<String>)] = [
        "logToy": (["elephant", "lion", "kangaroo"], ["flamingo", "penguin"]),
        "ballToy": (["penguin", "polarBear", "elephant"], ["flamingo", "giraffe", "zebra"]),
        "scratchPost": (["lion", "polarBear"], ["penguin", "flamingo", "hippo"]),
        "leafFeeder": (["giraffe", "elephant"], ["lion", "penguin", "polarBear", "flamingo", "hippo"]),
        "mudWallow": (["hippo", "elephant", "zebra"], ["penguin", "flamingo", "polarBear", "lion"]),
        "iceBlock": (["polarBear", "penguin"], ["giraffe", "zebra", "kangaroo", "flamingo"]),
        "sprinkler": (["flamingo", "hippo"], ["lion", "kangaroo"]),
        "sandPit": (["kangaroo", "zebra"], ["penguin", "hippo", "polarBear", "flamingo"]),
    ]

    public static func level(_ toyId: String, _ speciesId: String) -> Level {
        guard let row = table[toyId] else { return .likes }
        if row.loves.contains(speciesId) { return .loves }
        if row.meh.contains(speciesId) { return .meh }
        return .likes
    }

    public static func multiplier(_ toyId: String, _ speciesId: String) -> Double { level(toyId, speciesId).multiplier }

    /// Toys in catalog order.
    public static var toys: [ObjectDef] { ObjectCatalog.buildable.filter { $0.category == .enrichment } }

    /// The toys a species loves, in catalog order.
    public static func favorites(_ speciesId: String) -> [ObjectDef] { toys.filter { level($0.id, speciesId) == .loves } }

    /// The species that love a toy, in catalog order.
    public static func fans(_ toyId: String) -> [SpeciesDef] { SpeciesCatalog.all.filter { level(toyId, $0.id) == .loves } }
}
