/// A reason a level can't be solved, tied to the tiles responsible where possible.
public struct LevelIssue: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// The level breaks a structural rule (see `LevelError`).
        case invalid
        /// Some ice can't be reached from the start at all.
        case unreachable
        /// A tile with a single neighbour needs that neighbour to have more steps.
        case deadEnd
        /// The light/dark checkerboard step counts don't balance.
        case parity
    }

    public var kind: Kind
    public var message: String
    /// Tiles to highlight in an editor.
    public var tiles: [GridPoint]
}

/// Quick checks that explain *why* a level is unsolvable in terms a level designer can act on.
///
/// These checks are necessary but not sufficient: a level can pass all of them and still
/// have no solution (the solver is the final word). They're the same ideas the solver
/// uses to prune its search.
public enum LevelDiagnostics {
    /// True for the "shaded" squares of the checkerboard: the colour the start tile isn't.
    /// Every step moves between a plain and a shaded square.
    public static func isShaded(_ p: GridPoint, in level: Level) -> Bool {
        (p.x + p.y) % 2 != (level.startEntry.x + level.startEntry.y) % 2
    }

    public static func issues(in level: Level) -> [LevelIssue] {
        do {
            try level.validate()
        } catch let error as LevelError {
            var tiles: [GridPoint] = []
            switch error {
            case .doorNotOnIce(let which):
                tiles = [which == "start" ? level.startEntry : level.exitEntry]
            default: break
            }
            return [LevelIssue(kind: .invalid, message: error.description, tiles: tiles)]
        } catch {
            return [LevelIssue(kind: .invalid, message: "\(error)", tiles: [])]
        }

        var issues: [LevelIssue] = []
        if let issue = parityIssue(in: level) { issues.append(issue) }
        issues += reachabilityIssues(in: level)
        issues += deadEndIssues(in: level)
        return issues
    }

    // MARK: Checks

    static func parityIssue(in level: Level) -> LevelIssue? {
        var plain = 0
        var shaded = 0
        for i in level.cells.indices {
            guard let n = level.cells[i].iceCount else { continue }
            if isShaded(level.point(at: i), in: level) { shaded += n } else { plain += n }
        }
        // The walk starts on a plain tile and alternates. If the exit tile is plain the walk
        // has an odd length and plain squares get one more step than shaded ones; if the
        // exit is shaded the two are equal.
        let exitShaded = isShaded(level.exitEntry, in: level)
        let target = exitShaded ? 0 : 1
        let difference = plain - shaded - target
        guard difference != 0 else { return nil }

        let total = plain + shaded
        let n = abs(difference)
        let fix = difference > 0
            ? "Add \(n) to shaded tiles or take \(n) away from plain tiles (any mix works)."
            : "Add \(n) to plain tiles or take \(n) away from shaded tiles (any mix works)."
        let rule = exitShaded
            ? "Because the exit tile is shaded, plain and shaded tiles need the same number of steps."
            : "Because the exit tile is plain, plain tiles need exactly one more step than shaded tiles."
        return LevelIssue(
            kind: .parity,
            message: """
            Checkerboard: every step goes from a plain square to a shaded one or back, starting on plain. \
            \(rule) Right now plain tiles have \(plain) and shaded tiles have \(shaded) (\(total) in all). \(fix)
            """,
            tiles: []
        )
    }

    static func reachabilityIssues(in level: Level) -> [LevelIssue] {
        var seen = Set([level.startEntry])
        var stack = [level.startEntry]
        while let p = stack.popLast() {
            for d in Direction.allCases {
                let q = p.moved(d)
                if level.contains(q), level[q].iceCount != nil, seen.insert(q).inserted {
                    stack.append(q)
                }
            }
        }
        let cutOff = level.cells.indices
            .map { level.point(at: $0) }
            .filter { level[$0].iceCount != nil && !seen.contains($0) }
        guard !cutOff.isEmpty else { return [] }
        let exitCutOff = cutOff.contains(level.exitEntry)
        return [LevelIssue(
            kind: .unreachable,
            message: exitCutOff
                ? "The exit can't be reached: rocks or gaps wall it off from the start."
                : "\(cutOff.count == 1 ? "This tile is" : "These tiles are") walled off from the start by rocks or gaps.",
            tiles: cutOff
        )]
    }

    static func deadEndIssues(in level: Level) -> [LevelIssue] {
        // For each tile, how many times the player must step back into each neighbour
        // because of dead-end tiles hanging off it.
        var needs: [GridPoint: (steps: Int, leaves: [GridPoint])] = [:]
        for i in level.cells.indices {
            let q = level.point(at: i)
            guard let count = level[q].iceCount else { continue }
            let open = Direction.allCases.map { q.moved($0) }.filter { level.contains($0) && level[$0].iceCount != nil }
            guard open.count == 1, let neighbour = open.first else { continue }
            // Every visit to a dead end leaves back into its neighbour, except the very last
            // step if this is the exit tile.
            let departures = count - (q == level.exitEntry ? 1 : 0)
            guard departures > 0 else { continue }
            var entry = needs[neighbour] ?? (0, [])
            entry.steps += departures
            entry.leaves.append(q)
            needs[neighbour] = entry
        }
        var issues: [LevelIssue] = []
        for (neighbour, need) in needs.sorted(by: { ($0.key.y, $0.key.x) < ($1.key.y, $1.key.x) }) {
            let has = level[neighbour].iceCount ?? 0
            guard need.steps > has else { continue }
            let leaves = need.leaves.count == 1 ? "a dead end" : "\(need.leaves.count) dead ends"
            issues.append(LevelIssue(
                kind: .deadEnd,
                message: """
                Dead end: after each visit to \(leaves), you have to step back onto the tile next to it. \
                That tile needs at least \(need.steps) but has \(has).
                """,
                tiles: [neighbour] + need.leaves
            ))
        }
        return issues
    }
}

/// A small edit that makes an unsolvable level solvable.
public struct LevelFix: Hashable, Sendable {
    public struct Change: Hashable, Sendable {
        public var point: GridPoint
        public var from: Cell
        public var to: Cell

        public var summary: String {
            func name(_ cell: Cell) -> String {
                switch cell {
                case .ice(let n): "\(n)"
                case .rock: "rock"
                case .gap: "gap"
                }
            }
            return "row \(point.y + 1), column \(point.x + 1): \(name(from)) → \(name(to))"
        }
    }

    public var changes: [Change]
    /// The level with the changes applied.
    public var level: Level

    public var points: [GridPoint] { changes.map(\.point) }

    public var summary: String {
        let text = changes.map(\.summary).joined(separator: " and ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

extension Solver {
    /// Looks for small edits that make an unsolvable level solvable: first any new value
    /// for a single tile (1–4 or a gap), then pairs of tiles each nudged by one.
    /// Smaller changes come first.
    public func suggestFixes(for level: Level, limit: Int = 6, maxSolves: Int = 400,
                             isCancelled: () -> Bool = { false }) -> [LevelFix] {
        let quick = Solver(solutionLimit: 1, stateLimit: min(stateLimit, 200_000))
        var fixes: [LevelFix] = []
        var solves = 0

        func attempt(_ changes: [(GridPoint, Cell)]) -> Level? {
            var changed = level
            for (p, cell) in changes { changed[p] = cell }
            // Cheap checks first; most candidates fail the checkerboard rule.
            guard LevelDiagnostics.issues(in: changed).isEmpty else { return nil }
            solves += 1
            return quick.solve(changed).status == .solvable ? changed : nil
        }

        func weight(_ a: Cell, _ b: Cell) -> Int { abs((a.iceCount ?? 0) - (b.iceCount ?? 0)) }

        let points = level.cells.indices.map { level.point(at: $0) }.filter { level[$0] != .rock }

        // One tile, any value.
        var singles: [(GridPoint, Cell)] = []
        for p in points {
            for cell in [Cell.gap, .ice(1), .ice(2), .ice(3), .ice(4)] where cell != level[p] {
                singles.append((p, cell))
            }
        }
        singles.sort { weight(level[$0.0], $0.1) < weight(level[$1.0], $1.1) }
        for (p, cell) in singles {
            if fixes.count >= limit || solves >= maxSolves || isCancelled() { return fixes }
            if let changed = attempt([(p, cell)]) {
                fixes.append(LevelFix(changes: [.init(point: p, from: level[p], to: cell)], level: changed))
            }
        }
        if !fixes.isEmpty { return fixes }

        // Two tiles, each up or down by one.
        func nudges(_ p: GridPoint) -> [Cell] {
            switch level[p] {
            case .ice(let n): return (n < Cell.maxIceCount ? [.ice(n + 1)] : []) + [n > 1 ? .ice(n - 1) : .gap]
            case .gap: return [.ice(1)]
            case .rock: return []
            }
        }
        for (i, p) in points.enumerated() {
            for q in points[(i + 1)...] {
                for a in nudges(p) {
                    for b in nudges(q) {
                        if fixes.count >= limit || solves >= maxSolves || isCancelled() { return fixes }
                        if let changed = attempt([(p, a), (q, b)]) {
                            fixes.append(LevelFix(changes: [.init(point: p, from: level[p], to: a),
                                                            .init(point: q, from: level[q], to: b)],
                                                  level: changed))
                        }
                    }
                }
            }
        }
        return fixes
    }
}
