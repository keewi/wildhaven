import Foundation

/// Campaign progress across every zoo: the best medal won in each scenario, which scenarios have been
/// started, and whether the player chose to unlock everything. Stored as one small JSON file.
public final class CampaignStore {
    public struct Data: Codable, Sendable, Hashable {
        public var medals: [String: Medal] = [:]
        public var started: Set<String> = []
        public var unlockAll = false
        public init() {}
    }

    public static let shared = CampaignStore(url: SaveGame.directory.deletingLastPathComponent().appendingPathComponent("campaign.json"))

    public let url: URL
    public private(set) var data: Data

    public init(url: URL) {
        self.url = url
        data = (try? JSONDecoder().decode(Data.self, from: Foundation.Data(contentsOf: url))) ?? Data()
    }

    public func medal(_ scenarioId: String) -> Medal? { data.medals[scenarioId] }

    /// A campaign step is open once the one before it has a medal, or once it has been started.
    public func isUnlocked(_ s: ScenarioDef) -> Bool {
        guard let step = s.campaignStep, step > 1 else { return true }
        if data.unlockAll || data.started.contains(s.id) { return true }
        guard let prev = ScenarioCatalog.campaign.first(where: { $0.campaignStep == step - 1 }) else { return true }
        return data.medals[prev.id] != nil
    }

    /// The first campaign scenario without a medal, among the unlocked ones.
    public var nextUp: ScenarioDef? {
        ScenarioCatalog.campaign.first { data.medals[$0.id] == nil && isUnlocked($0) }
    }

    public var medalCount: Int { data.medals.count }

    public func setUnlockAll(_ on: Bool) { data.unlockAll = on; write() }

    public func markStarted(_ scenarioId: String) {
        guard !data.started.contains(scenarioId) else { return }
        data.started.insert(scenarioId); write()
    }

    /// Records the zoo's medal if it is better than the best so far. Returns true if it improved.
    @discardableResult
    public func record(_ world: GameWorld) -> Bool {
        let id = world.scenario.id
        var changed = false
        if !data.started.contains(id) { data.started.insert(id); changed = true }
        var improved = false
        if let m = world.progress.medal, m > (data.medals[id] ?? .bronze) || data.medals[id] == nil {
            data.medals[id] = m; changed = true; improved = true
        }
        if changed { write() }
        return improved
    }

    private func write() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(data) { try? d.write(to: url, options: .atomic) }
    }
}
