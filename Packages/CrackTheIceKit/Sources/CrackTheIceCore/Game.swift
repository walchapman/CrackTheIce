/// Where the player is standing.
public enum PlayerLocation: Hashable, Sendable {
    /// On the start door, before the first step.
    case startDoor
    /// On a grid tile.
    case tile(GridPoint)
    /// Through the exit door: the level is complete.
    case exited
}

/// Why a move was refused.
public enum BlockReason: Hashable, Sendable {
    /// The level is already complete.
    case finished
    /// From the start door you can only step straight onto the grid.
    case mustEnterGrid
    /// The square is a hole (open water or crumbled ice).
    case gap
    case rock
    /// That direction leads off the grid, and not through the exit.
    case edge
    /// The start door locks behind you.
    case startLocked
    /// The exit only opens once every tile has crumbled.
    case exitSealed
}

/// The result of trying to move.
public enum MoveOutcome: Hashable, Sendable {
    case moved(Step)
    case blocked(BlockReason)

    public struct Step: Hashable, Sendable {
        public var direction: Direction
        public var from: PlayerLocation
        public var to: PlayerLocation
        /// The tile that crumbled because the player stepped off it, if any.
        public var crumbled: GridPoint?
        /// True when this step went through the exit door.
        public var won: Bool { to == .exited }
    }
}

/// The live state of a puzzle being played. A value type, so copies are cheap
/// snapshots (useful for the solver, and for undo later on).
public struct GameState: Hashable, Sendable {
    public let level: Level
    /// Current cells. Ice counts go down as the player steps on them;
    /// a tile left at 0 turns into `.gap`.
    public private(set) var cells: [Cell]
    public private(set) var location: PlayerLocation
    public private(set) var facing: Direction
    public private(set) var moveCount: Int = 0

    public init(level: Level) {
        self.level = level
        self.cells = level.cells
        self.location = .startDoor
        self.facing = level.start.inward
    }

    // MARK: Queries

    public func cell(at p: GridPoint) -> Cell? {
        level.contains(p) ? cells[level.index(of: p)] : nil
    }

    /// The square the player occupies, including the door squares outside the grid.
    public var position: GridPoint {
        switch location {
        case .startDoor: level.startPosition
        case .tile(let p): p
        case .exited: level.exitPosition
        }
    }

    public var isWon: Bool { location == .exited }

    /// Steps still needed on ice (the tile under the player counts at its current value).
    public var remainingSteps: Int { cells.reduce(0) { $0 + ($1.iceCount ?? 0) } }

    /// The exit opens once there is no ice left to step on.
    public var isExitOpen: Bool { remainingSteps == 0 }

    /// Directions the player can move in right now.
    public var availableMoves: [Direction] {
        Direction.allCases.filter { check($0) == nil }
    }

    /// Squares the player can move to right now (tiles and possibly the exit door).
    public var availableTargets: [GridPoint] {
        availableMoves.map { position.moved($0) }
    }

    /// True when the level isn't finished and no move is possible.
    public var isStuck: Bool { !isWon && availableMoves.isEmpty }

    /// Returns nil if moving in `direction` is allowed, or the reason it isn't.
    public func check(_ direction: Direction) -> BlockReason? {
        switch location {
        case .exited:
            return .finished
        case .startDoor:
            guard direction == level.start.inward else { return .mustEnterGrid }
            return checkEntering(level.startEntry)
        case .tile(let p):
            let target = p.moved(direction)
            if target == level.exitPosition {
                return isExitOpen ? nil : .exitSealed
            }
            if target == level.startPosition {
                return .startLocked
            }
            guard level.contains(target) else { return .edge }
            return checkEntering(target)
        }
    }

    private func checkEntering(_ target: GridPoint) -> BlockReason? {
        switch cells[level.index(of: target)] {
        case .ice(let n): n > 0 ? nil : .gap
        case .gap: .gap
        case .rock: .rock
        }
    }

    // MARK: Moving

    /// Tries to move one square. The player turns to face `direction` even if the move is blocked.
    @discardableResult
    public mutating func move(_ direction: Direction) -> MoveOutcome {
        if !isWon { facing = direction }
        if let reason = check(direction) { return .blocked(reason) }

        let from = location
        var crumbled: GridPoint?

        // Step off the current tile: it crumbles if it has no steps left.
        if case .tile(let p) = from, cells[level.index(of: p)] == .ice(0) {
            cells[level.index(of: p)] = .gap
            crumbled = p
        }

        let target = position.moved(direction)
        if target == level.exitPosition {
            location = .exited
        } else {
            let i = level.index(of: target)
            if case .ice(let n) = cells[i] { cells[i] = .ice(n - 1) }
            location = .tile(target)
        }
        moveCount += 1
        return .moved(.init(direction: direction, from: from, to: location, crumbled: crumbled))
    }

    /// Moves toward an adjacent square (for click/tap input). Returns nil if `point` isn't adjacent.
    @discardableResult
    public mutating func move(toward point: GridPoint) -> MoveOutcome? {
        guard let direction = position.direction(to: point) else { return nil }
        return move(direction)
    }

    /// Plays a sequence of moves, stopping at the first blocked one.
    /// Returns true if every move succeeded.
    @discardableResult
    public mutating func play(_ moves: [Direction]) -> Bool {
        for m in moves {
            if case .blocked = move(m) { return false }
        }
        return true
    }
}
