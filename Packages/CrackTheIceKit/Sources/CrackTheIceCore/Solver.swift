/// Exhaustive search for solutions, used by the level builder and the tests.
///
/// The search is a depth-first walk over (player position, remaining counts)
/// with memoization, plus a few cheap checks that cut off dead branches early:
///
/// * **Parity.** The grid is a checkerboard and every step changes colour, so the
///   remaining steps per colour must match what an alternating walk ending on
///   the exit tile can produce.
/// * **Connectivity.** All remaining ice must still be reachable from the player.
/// * **Dead ends.** A tile whose only live neighbour is `n` (and which isn't the
///   exit tile) must be left back into `n` after every visit, so `n` needs at
///   least that many steps left.
public struct Solver: Sendable {
    public enum Status: Hashable, Sendable {
        case solvable
        case unsolvable
        /// The search budget ran out before an answer was found.
        case gaveUp
    }

    public struct Result: Hashable, Sendable {
        public var status: Status
        /// Number of distinct solutions found, capped at the solver's `solutionLimit`.
        public var solutionCount: Int
        /// True if there may be more solutions than `solutionCount`.
        public var countIsCapped: Bool
        /// One full solution from the starting state, including the final step through the exit.
        public var solution: [Direction]?
        /// Number of states examined. A rough difficulty signal.
        public var statesExplored: Int
    }

    /// Stop counting once this many solutions are found.
    public var solutionLimit: Int
    /// Give up after examining this many states.
    public var stateLimit: Int

    public init(solutionLimit: Int = 2, stateLimit: Int = 3_000_000) {
        self.solutionLimit = max(1, solutionLimit)
        self.stateLimit = stateLimit
    }

    public func solve(_ level: Level) -> Result {
        solve(GameState(level: level))
    }

    /// Solves from any point in a game, which makes a hint feature easy to add later.
    public func solve(_ state: GameState) -> Result {
        if state.isWon {
            return Result(status: .solvable, solutionCount: 1, countIsCapped: false, solution: [], statesExplored: 0)
        }
        var search = Search(state: state, solutionLimit: solutionLimit, stateLimit: stateLimit)
        let count: Int
        switch state.location {
        case .startDoor:
            let entry = state.level.index(of: state.level.startEntry)
            if search.counts[entry] > 0 {
                search.counts[entry] -= 1
                search.colorTotals[search.color[entry]] -= 1
                search.remaining -= 1
                search.path.append(state.level.start.inward)
                count = search.visit(entry)
            } else {
                count = 0
            }
        case .tile(let p):
            count = search.visit(state.level.index(of: p))
        case .exited:
            count = 1
        }

        let status: Status
        if count > 0 { status = .solvable }
        else if search.gaveUp { status = .gaveUp }
        else { status = .unsolvable }
        return Result(
            status: status,
            solutionCount: count,
            countIsCapped: count >= solutionLimit || search.gaveUp,
            solution: search.firstSolution,
            statesExplored: search.explored
        )
    }
}

private struct Search {
    struct Key: Hashable {
        var counts: [UInt8]
        var position: Int
    }

    let width: Int
    let height: Int
    let exitEntry: Int
    let exitDirection: Direction
    let neighbors: [[(index: Int, direction: Direction)]]
    let color: [Int]
    let solutionLimit: Int
    let stateLimit: Int

    var counts: [UInt8]
    var colorTotals = [0, 0]
    var remaining = 0
    var path: [Direction] = []
    var firstSolution: [Direction]?
    var memo: [Key: Int] = [:]
    var explored = 0
    var gaveUp = false

    init(state: GameState, solutionLimit: Int, stateLimit: Int) {
        let level = state.level
        width = level.width
        height = level.height
        exitEntry = level.index(of: level.exitEntry)
        exitDirection = level.exitEntry.direction(to: level.exitPosition)!
        self.solutionLimit = solutionLimit
        self.stateLimit = stateLimit

        var neighbors: [[(Int, Direction)]] = []
        var color: [Int] = []
        for i in 0..<(level.width * level.height) {
            let p = level.point(at: i)
            color.append((p.x + p.y) & 1)
            neighbors.append(Direction.allCases.compactMap { d in
                let q = p.moved(d)
                return level.contains(q) ? (level.index(of: q), d) : nil
            })
        }
        self.neighbors = neighbors
        self.color = color
        counts = state.cells.map { UInt8(clamping: $0.iceCount ?? 0) }
        for (i, c) in counts.enumerated() {
            colorTotals[color[i]] += Int(c)
            remaining += Int(c)
        }
    }

    /// Number of solutions (capped) from standing on tile `p` with the current counts.
    mutating func visit(_ p: Int) -> Int {
        if remaining == 0 {
            guard p == exitEntry else { return 0 }
            if firstSolution == nil { firstSolution = path + [exitDirection] }
            return 1
        }
        if gaveUp || !looksSolvable(from: p) { return 0 }

        let key = Key(counts: counts, position: p)
        if let known = memo[key] { return known }
        explored += 1
        if explored > stateLimit {
            gaveUp = true
            return 0
        }

        var total = 0
        for (q, d) in neighbors[p] where counts[q] > 0 {
            counts[q] -= 1
            colorTotals[color[q]] -= 1
            remaining -= 1
            path.append(d)
            total += visit(q)
            path.removeLast()
            remaining += 1
            colorTotals[color[q]] += 1
            counts[q] += 1
            if total >= solutionLimit || gaveUp { break }
        }
        total = min(total, solutionLimit)
        if !gaveUp { memo[key] = total }
        return total
    }

    private func looksSolvable(from p: Int) -> Bool {
        // The exit tile must still be standing.
        if counts[exitEntry] == 0 { return false }

        // Parity: the next `remaining` steps alternate colours, starting opposite to `p`
        // and ending on the exit tile.
        let here = color[p]
        let other = 1 - here
        if colorTotals[other] != (remaining + 1) / 2 || colorTotals[here] != remaining / 2 { return false }
        let lastColor = remaining % 2 == 1 ? other : here
        if color[exitEntry] != lastColor { return false }

        // Connectivity and dead ends in one pass.
        var demand = [Int](repeating: 0, count: counts.count)
        var live = 0
        for q in counts.indices where counts[q] > 0 {
            live += 1
            guard q != exitEntry else { continue }
            var only = -1
            var liveNeighbors = 0
            for (n, _) in neighbors[q] where counts[n] > 0 || n == p {
                liveNeighbors += 1
                only = n
            }
            if liveNeighbors == 0 { return false }
            if liveNeighbors == 1 {
                demand[only] += Int(counts[q])
                if demand[only] > Int(counts[only]) { return false }
            }
        }

        var seen = [Bool](repeating: false, count: counts.count)
        var stack = [p]
        seen[p] = true
        var reached = counts[p] > 0 ? 1 : 0
        while let i = stack.popLast() {
            for (n, _) in neighbors[i] where !seen[n] && counts[n] > 0 {
                seen[n] = true
                reached += 1
                stack.append(n)
            }
        }
        return reached == live
    }
}
