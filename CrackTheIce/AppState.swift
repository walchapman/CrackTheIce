import CrackTheIceCore
import Observation
import SwiftUI

/// Screens reachable from the home screen.
enum Route: Hashable {
    case levelSelect
    case play(levelID: String)
    case builder
    case playtest(Level)
}

/// Navigation shared by every screen.
@Observable
final class Router {
    var path: [Route] = []

    func goHome() { path.removeAll() }

    func goToLevelSelect() { path = [.levelSelect] }

    func play(_ levelID: String) {
        // Replace the current game rather than stacking games on top of each other.
        if case .play = path.last { path.removeLast() }
        path.append(.play(levelID: levelID))
    }
}

/// Which levels have been completed. Stored in UserDefaults.
@Observable
final class ProgressStore {
    private static let key = "completedLevels"
    private let defaults: UserDefaults

    private(set) var completed: Set<String> {
        didSet { defaults.set(Array(completed).sorted(), forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        completed = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    func markCompleted(_ levelID: String) { completed.insert(levelID) }

    func isCompleted(_ levelID: String) -> Bool { completed.contains(levelID) }

    /// The first level is always open; every other level opens once the one before it is done.
    func isUnlocked(_ levelID: String, in catalog: LevelCatalog) -> Bool {
        guard let previous = catalog.level(before: levelID) else { return true }
        return isCompleted(previous.id) || isCompleted(levelID)
    }

    func reset() { completed = [] }
}

/// UserDefaults keys for settings, used with @AppStorage.
enum SettingKey {
    static let colorblindMode = "colorblindMode"
    static let showMoveHints = "showMoveHints"
    static let builderDraft = "builderDraft"
}
