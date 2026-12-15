import Foundation

/// A themed group of levels (for example a water world or a lava world).
public struct World: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// Names the colour scheme the app uses for this world, e.g. "water" or "lava".
    public var theme: String
    public var levels: [Level]

    public init(id: String, name: String, theme: String, levels: [Level]) {
        self.id = id
        self.name = name
        self.theme = theme
        self.levels = levels
    }
}

/// Every world and level that ships with the game, in play order.
public struct LevelCatalog: Hashable, Codable, Sendable {
    public var worlds: [World]

    public init(worlds: [World]) {
        self.worlds = worlds
    }

    /// All levels in play order.
    public var allLevels: [Level] { worlds.flatMap(\.levels) }

    public func world(containing levelID: Level.ID) -> World? {
        worlds.first { $0.levels.contains { $0.id == levelID } }
    }

    public func level(withID id: Level.ID) -> Level? {
        allLevels.first { $0.id == id }
    }

    /// The level after `id` in play order, crossing into the next world if needed.
    public func level(after id: Level.ID) -> Level? {
        let all = allLevels
        guard let i = all.firstIndex(where: { $0.id == id }), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    public func level(before id: Level.ID) -> Level? {
        let all = allLevels
        guard let i = all.firstIndex(where: { $0.id == id }), i > 0 else { return nil }
        return all[i - 1]
    }

    /// The catalog bundled with the game (Resources/catalog.json).
    public static let bundled: LevelCatalog = {
        guard let url = Bundle.module.url(forResource: "catalog", withExtension: "json") else {
            fatalError("catalog.json is missing from the CrackTheIceCore bundle")
        }
        do {
            return try load(from: Data(contentsOf: url))
        } catch {
            fatalError("catalog.json could not be read: \(error)")
        }
    }()

    public static func load(from data: Data) throws -> LevelCatalog {
        try JSONDecoder().decode(LevelCatalog.self, from: data)
    }
}
