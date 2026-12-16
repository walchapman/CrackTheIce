/// Builds a level by walking it: start on an empty grid, walk the solution, and each
/// tile's number becomes how many times you stepped on it. Leaving the grid sets the exit.
/// The walk you recorded is always a valid solution of the resulting level.
public struct PathRecorder: Hashable, Sendable {
    public private(set) var width: Int
    public private(set) var height: Int
    public private(set) var start: Door?
    /// Tiles stepped on, in order.
    public private(set) var path: [GridPoint] = []
    public private(set) var exit: Door?
    /// Steps per tile, row-major.
    public private(set) var counts: [Int]

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        counts = Array(repeating: 0, count: width * height)
    }

    public var isFinished: Bool { exit != nil }

    /// Where the walker is: the start door, the last tile, or the exit door.
    public var position: GridPoint? {
        if let exit { return exit.position(width: width, height: height) }
        if let last = path.last { return last }
        return start?.position(width: width, height: height)
    }

    /// The direction the walker last moved (or would move first).
    public var facing: Direction? {
        if let exit, let last = path.last { return last.direction(to: exit.position(width: width, height: height)) }
        if path.count >= 2 { return path[path.count - 2].direction(to: path[path.count - 1]) }
        return start?.inward
    }

    public func count(at p: GridPoint) -> Int { counts[p.y * width + p.x] }

    func contains(_ p: GridPoint) -> Bool { p.x >= 0 && p.y >= 0 && p.x < width && p.y < height }

    /// The door that sits at `p`, if `p` is a square just outside the grid (not a corner).
    public func door(at p: GridPoint) -> Door? {
        if p.y == -1, (0..<width).contains(p.x) { return Door(side: .top, index: p.x) }
        if p.y == height, (0..<width).contains(p.x) { return Door(side: .bottom, index: p.x) }
        if p.x == -1, (0..<height).contains(p.y) { return Door(side: .left, index: p.y) }
        if p.x == width, (0..<height).contains(p.y) { return Door(side: .right, index: p.y) }
        return nil
    }

    /// Picks the start door. This clears any walk recorded so far.
    public mutating func setStart(_ door: Door) {
        guard door.isValid(width: width, height: height) else { return }
        reset()
        start = door
    }

    public func canStep(_ direction: Direction) -> Bool {
        guard let start, exit == nil else { return false }
        guard let last = path.last else { return direction == start.inward }
        let target = last.moved(direction)
        if contains(target) { return count(at: target) < Cell.maxIceCount }
        guard let door = door(at: target) else { return false }
        return door != start
    }

    @discardableResult
    public mutating func step(_ direction: Direction) -> Bool {
        guard canStep(direction), let start else { return false }
        let target = path.last.map { $0.moved(direction) } ?? start.entryPoint(width: width, height: height)
        if contains(target) {
            path.append(target)
            counts[target.y * width + target.x] += 1
        } else {
            exit = door(at: target)
        }
        return true
    }

    /// Steps toward an adjacent square (for clicks).
    @discardableResult
    public mutating func step(toward point: GridPoint) -> Bool {
        guard let here = position, let direction = here.direction(to: point) else { return false }
        return step(direction)
    }

    public mutating func undo() {
        if exit != nil {
            exit = nil
        } else if let last = path.popLast() {
            counts[last.y * width + last.x] -= 1
        }
    }

    /// Clears the walk but keeps the start door.
    public mutating func reset() {
        path = []
        exit = nil
        counts = Array(repeating: 0, count: width * height)
    }

    /// The moves of the recorded walk, from the start door through the exit.
    public var moves: [Direction] {
        guard let start else { return [] }
        var result: [Direction] = []
        var here = start.position(width: width, height: height)
        for p in path {
            if let d = here.direction(to: p) { result.append(d) }
            here = p
        }
        if let exit, let d = here.direction(to: exit.position(width: width, height: height)) { result.append(d) }
        return result
    }

    /// The finished level. Squares never stepped on become `unvisited` (a gap or a rock).
    public func makeLevel(id: String, name: String, unvisited: Cell = .gap) -> Level? {
        guard let start, let exit, !path.isEmpty else { return nil }
        let cells = counts.map { $0 > 0 ? Cell.ice($0) : unvisited }
        return Level(id: id, name: name, width: width, height: height, cells: cells, start: start, exit: exit)
    }
}
