/// A cell coordinate. `x` is the column (0 = left), `y` is the row (0 = top).
/// Door positions lie one step outside the grid, so coordinates may be -1 or
/// equal to the grid's width/height.
public struct GridPoint: Hashable, Codable, Sendable, CustomStringConvertible {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    public func moved(_ direction: Direction, by distance: Int = 1) -> GridPoint {
        GridPoint(x: x + direction.dx * distance, y: y + direction.dy * distance)
    }

    /// The direction of a one-step move from `self` to `other`, if they are orthogonally adjacent.
    public func direction(to other: GridPoint) -> Direction? {
        Direction.allCases.first { moved($0) == other }
    }

    public var description: String { "(\(x),\(y))" }
}

public enum Direction: String, CaseIterable, Codable, Sendable {
    case up, down, left, right

    public var dx: Int {
        switch self {
        case .left: -1
        case .right: 1
        case .up, .down: 0
        }
    }

    public var dy: Int {
        switch self {
        case .up: -1
        case .down: 1
        case .left, .right: 0
        }
    }

    public var opposite: Direction {
        switch self {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }

    /// Clockwise rotation from "up", in degrees. Handy for pointing sprites.
    public var degrees: Double {
        switch self {
        case .up: 0
        case .right: 90
        case .down: 180
        case .left: 270
        }
    }

    /// Single-character notation used in solutions: U, D, L, R.
    public var symbol: Character {
        switch self {
        case .up: "U"
        case .down: "D"
        case .left: "L"
        case .right: "R"
        }
    }

    public init?(symbol: Character) {
        guard let match = Direction.allCases.first(where: { $0.symbol == Character(symbol.uppercased()) }) else {
            return nil
        }
        self = match
    }
}

/// A side of the grid, used to place doors on the perimeter.
public enum Side: String, CaseIterable, Codable, Sendable {
    case top, bottom, left, right
}
