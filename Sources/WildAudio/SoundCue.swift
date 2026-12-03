import Foundation
import WildCore

/// Every one-shot sound the game can play. All of them are synthesized in code (see `EffectSynth`).
public enum SoundCue: Hashable, Sendable {
    /// Any HUD button, tab or toggle.
    case uiClick
    /// An object or building was placed (soft wooden thud).
    case place
    /// Fence edges were built.
    case fenceTick
    /// Path or terrain was painted.
    case pathTick
    /// Something was demolished or a fence removed.
    case bulldoze
    /// Income came in (small register-like chime).
    case cash
    /// A command failed (gentle low buzz).
    case error
    /// A new message in the message log, by kind.
    case message(GameMessage.Kind)
    case animalAdopted
    case babyBorn
    case escapeAlert
    case goalComplete
    /// A call for one species id; unknown ids get a generated call derived from the id.
    case animalCall(species: String)

    /// Cues that do not depend on world content (used to warm the cache).
    public static let fixed: [SoundCue] = [
        .uiClick, .place, .fenceTick, .pathTick, .bulldoze, .cash, .error,
        .message(.info), .message(.good), .message(.warning), .message(.bad),
        .animalAdopted, .babyBorn, .escapeAlert, .goalComplete,
    ]

    /// Species with hand-designed calls; everything else falls back to a generated call.
    public static let designedSpecies = ["elephant", "lion", "zebra", "giraffe", "penguin"]

    /// How many differently seeded renders exist (repeated sounds vary slightly).
    var variantCount: Int {
        switch self {
        case .fenceTick, .pathTick, .bulldoze, .uiClick: return 3
        case .animalCall: return 3
        default: return 1
        }
    }

    /// Minimum seconds between two plays of the same cue key.
    var minInterval: TimeInterval {
        switch self {
        case .uiClick: return 0.05
        case .place: return 0.06
        case .fenceTick, .pathTick: return 0.045
        case .bulldoze: return 0.12
        case .cash: return 0.6
        case .error: return 0.3
        case .message: return 0.8
        case .animalAdopted: return 0.5
        case .babyBorn: return 1.0
        case .escapeAlert, .goalComplete: return 2.0
        case .animalCall: return 1.5
        }
    }

    /// Relative loudness of each cue in the effects mix.
    var gain: Float {
        switch self {
        case .uiClick: return 0.55
        case .fenceTick, .pathTick: return 0.6
        case .animalCall: return 0.6
        case .cash: return 0.55
        case .message(.info): return 0.5
        default: return 0.75
        }
    }

    /// Key for rate limiting.
    var rateKey: String {
        switch self {
        case .message: return "message"
        case let .animalCall(species): return "call." + species
        default: return String(describing: self)
        }
    }
}
