import Foundation

/// One entry in the saved-zoo list.
public struct SaveInfo: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var scenarioName: String
    public var gameDate: String
    public var savedAt: Date
    /// Where the zoo itself is stored (not encoded; filled in when listing).
    public var url: URL? = nil

    enum CodingKeys: String, CodingKey { case id, title, scenarioName, gameDate, savedAt }
}

/// Saves live in Application Support/Wildhaven/Saves as `<zooId>.wildhaven` (the world) plus
/// `<zooId>.meta` (a small SaveInfo, so the list doesn't have to read every world).
public enum SaveGame {
    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Wildhaven/Saves", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Writes the zoo to its own slot (overwriting its previous save only).
    @discardableResult
    public static func save(_ world: GameWorld, in dir: URL = directory, now: Date = Date()) throws -> SaveInfo {
        let slot = safeSlot(world.zooId)
        let url = dir.appendingPathComponent("\(slot).wildhaven")
        try JSONEncoder().encode(world).write(to: url, options: .atomic)
        let title = world.zooName.trimmingCharacters(in: .whitespacesAndNewlines)
        var info = SaveInfo(id: slot, title: title.isEmpty ? world.scenario.name : title,
                            scenarioName: world.scenario.name, gameDate: world.clock.displayDate, savedAt: now)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(info).write(to: dir.appendingPathComponent("\(slot).meta"), options: .atomic)
        info.url = url
        return info
    }

    /// Loads a zoo. Its slot id follows the file name, so older saves keep saving over themselves.
    public static func load(_ url: URL) throws -> GameWorld {
        let world = try JSONDecoder().decode(GameWorld.self, from: Data(contentsOf: url))
        world.zooId = url.deletingPathExtension().lastPathComponent
        return world
    }

    /// Every saved zoo, most recently saved first.
    public static func listSaves(in dir: URL = directory) -> [SaveInfo] {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        var out: [SaveInfo] = []
        for url in urls where url.pathExtension == "wildhaven" {
            let slot = url.deletingPathExtension().lastPathComponent
            let metaURL = dir.appendingPathComponent("\(slot).meta")
            var info: SaveInfo
            if let data = try? Data(contentsOf: metaURL), let m = try? dec.decode(SaveInfo.self, from: data) {
                info = m
            } else {
                // A save from before titles existed: read the zoo once, title it after its scenario,
                // and write the missing info file so it lists properly from now on.
                let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if let w = try? JSONDecoder().decode(GameWorld.self, from: Data(contentsOf: url)) {
                    let title = w.zooName.isEmpty ? w.scenario.name : w.zooName
                    info = SaveInfo(id: slot, title: title, scenarioName: w.scenario.name,
                                    gameDate: w.clock.displayDate, savedAt: mod)
                    let enc = JSONEncoder()
                    enc.dateEncodingStrategy = .iso8601
                    if let data = try? enc.encode(info) { try? data.write(to: metaURL, options: .atomic) }
                } else {
                    info = SaveInfo(id: slot, title: slot, scenarioName: "", gameDate: "", savedAt: mod)
                }
            }
            info.url = url
            out.append(info)
        }
        return out.sorted { $0.savedAt > $1.savedAt }
    }

    public static func delete(_ info: SaveInfo, in dir: URL = directory) {
        let fm = FileManager.default
        try? fm.removeItem(at: dir.appendingPathComponent("\(info.id).wildhaven"))
        try? fm.removeItem(at: dir.appendingPathComponent("\(info.id).meta"))
    }

    private static func safeSlot(_ id: String) -> String {
        let s = id.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == " " ? $0 : "_" }
        return s.isEmpty ? UUID().uuidString : String(s)
    }
}
