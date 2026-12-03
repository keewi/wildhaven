import Foundation

public enum SaveGame {
    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Wildhaven/Saves", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func save(_ world: GameWorld, name: String) throws -> URL {
        let url = directory.appendingPathComponent("\(name).wildhaven")
        let data = try JSONEncoder().encode(world)
        try data.write(to: url, options: .atomic)
        return url
    }

    public static func load(_ url: URL) throws -> GameWorld {
        try JSONDecoder().decode(GameWorld.self, from: Data(contentsOf: url))
    }

    public static func listSaves() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls.filter { $0.pathExtension == "wildhaven" }.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da > db
        }
    }
}
