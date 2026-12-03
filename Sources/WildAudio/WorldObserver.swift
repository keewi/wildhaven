import Foundation
import WildCore

/// Per-key minimum interval plus a global cap on how many sounds may start per second.
public struct RateLimiter {
    public var globalPerSecond: Int
    private var last: [String: TimeInterval] = [:]
    private var recent: [TimeInterval] = []

    public init(globalPerSecond: Int = 10) { self.globalPerSecond = globalPerSecond }

    /// Returns true (and records the play) if `key` may sound now.
    public mutating func allow(_ key: String, minInterval: TimeInterval, now: TimeInterval) -> Bool {
        if let t = last[key], now - t < minInterval { return false }
        recent.removeAll { now - $0 >= 1 }
        if recent.count >= globalPerSecond { return false }
        last[key] = now
        recent.append(now)
        return true
    }
}

/// Watches a `GameWorld` (polled a few times per second) and decides which cues to play and how loud the
/// ambience should be. Pure logic with an injected clock and seeded randomness, so it is fully testable.
public final class WorldObserver {
    /// Optional filter so calls come from animals the player can see (e.g. on screen).
    public var isVisible: ((Vec2) -> Bool)?

    private var rng: SeededRandom
    private var lastMessageId = 0
    private var lastIncome: Double?
    private var nextChimeAt: TimeInterval = 0
    private var nextCallAt: TimeInterval = 0

    public init(seed: UInt64 = 0xA11_CA75) { rng = SeededRandom(seed: seed) }

    /// Forget history so existing messages and income do not trigger sounds.
    public func reset(world: GameWorld, now: TimeInterval) {
        lastMessageId = world.messages.map(\.id).max() ?? 0
        lastIncome = Self.income(world)
        nextChimeAt = now + 3
        nextCallAt = now + rng.range(4, 10)
    }

    public static func income(_ w: GameWorld) -> Double {
        let m = w.finance.thisMonth
        return (m[.admissions] ?? 0) + (m[.concessions] ?? 0) + (m[.donations] ?? 0)
    }

    /// 0 = full day, 1 = full night. Mirrors the renderer's day/night wash (0 = midnight, 0.5 = noon).
    public static func nightAmount(timeOfDay t: Double) -> Double {
        if t >= 0.72 { return min(1, (t - 0.72) / 0.13) }
        if t < 0.15 { return 1 }
        if t < 0.25 { return 1 - (t - 0.15) / 0.1 }
        return 0
    }

    /// Message text and kind to cue. Text patterns match WildSim/WildAnimals messages.
    public static func cue(for m: GameMessage) -> SoundCue {
        let t = m.text
        if t.contains("had a baby") { return .babyBorn }
        if t.contains("has escaped") || t.contains("broke through") { return .escapeAlert }
        if t.contains("has arrived") { return .animalAdopted }
        if t.hasPrefix("Congratulations") { return .goalComplete }
        return .message(m.kind)
    }

    private static func priority(_ c: SoundCue) -> Int {
        switch c {
        case .escapeAlert: return 9
        case .goalComplete: return 8
        case .babyBorn: return 7
        case .animalAdopted: return 6
        case .message(.bad): return 5
        case .message(.warning): return 4
        case .message(.good): return 3
        default: return 1
        }
    }

    /// One observation step. Returns cues to play (already sparse; the director rate-limits again) and
    /// the ambience levels (before user volume).
    public func poll(world: GameWorld, paused: Bool, now: TimeInterval) -> (cues: [SoundCue], beds: BedLevels) {
        var cues: [SoundCue] = []

        // New messages: one ping per poll, the most important one.
        if let newest = world.messages.last?.id, newest > lastMessageId {
            let fresh = world.messages.filter { $0.id > lastMessageId }
            lastMessageId = newest
            if let best = fresh.map(Self.cue(for:)).max(by: { Self.priority($0) < Self.priority($1) }) {
                cues.append(best)
            }
        }

        // Income: an occasional chime while money is coming in.
        let income = Self.income(world)
        if let last = lastIncome, income > last + 0.01, !paused, now >= nextChimeAt {
            cues.append(.cash)
            nextChimeAt = now + rng.range(12, 25)
        }
        lastIncome = income

        let night = Self.nightAmount(timeOfDay: world.clock.timeOfDay)

        // Animal calls: one every 8-20 s from a random awake animal; rarer at night.
        if now >= nextCallAt {
            nextCallAt = now + rng.range(8, 20)
            if !paused, !rng.chance(night * 0.6) {
                let awake = world.animals.values.filter { a in
                    a.state != .sleeping && (isVisible?(a.pos) ?? true)
                }.sorted { $0.id < $1.id }
                if !awake.isEmpty {
                    cues.append(.animalCall(species: awake[rng.int(awake.count)].speciesId))
                }
            }
        }

        // Ambience.
        let t = world.clock.timeOfDay
        let dawnChorus = (t > 0.2 && t < 0.33) ? 1.4 : 1.0
        var birds = Float((1 - night) * 0.55 * dawnChorus)
        var crickets = Float(night * 0.6)
        let guests = Double(world.activeGuests.count)
        var crowd: Float = guests < 1 ? 0 : Float(min(1, 0.15 + (guests / 150).squareRoot()) * 0.55)
        if paused {
            birds *= 0.4
            crickets *= 0.4
            crowd *= 0.3
        }
        return (cues, BedLevels(music: 1, night: Float(night), birds: birds, crickets: crickets, crowd: crowd))
    }
}
