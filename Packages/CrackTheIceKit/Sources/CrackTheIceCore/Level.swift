import Foundation

/// What occupies one grid square.
public enum Cell: Hashable, Codable, Sendable {
    /// Breakable ice that can be stepped on `count` more times.
    /// A count of 0 only exists under the player's feet: it crumbles when they step off.
    case ice(Int)
    /// A permanent obstacle. It never breaks and can never be entered.
    case rock
    /// Open water: a hole that cannot be entered.
    case gap

    public static let maxIceCount = 9

    public var iceCount: Int? {
        if case .ice(let n) = self { return n }
        return nil
    }

    /// Character used in the level file format.
    public var symbol: Character {
        switch self {
        case .ice(let n): Character(String(n))
        case .rock: "#"
        case .gap: "."
        }
    }

    public init?(symbol: Character) {
        switch symbol {
        case "#": self = .rock
        case ".": self = .gap
        default:
            guard let n = symbol.wholeNumberValue, (1...Cell.maxIceCount).contains(n) else { return nil }
            self = .ice(n)
        }
    }
}

/// An entry or exit point on the grid's perimeter.
/// `index` is the column for top/bottom doors and the row for left/right doors.
public struct Door: Hashable, Codable, Sendable, CustomStringConvertible {
    public var side: Side
    public var index: Int

    public init(side: Side, index: Int) {
        self.side = side
        self.index = index
    }

    /// The square just outside the grid where the door sits.
    public func position(width: Int, height: Int) -> GridPoint {
        switch side {
        case .top: GridPoint(x: index, y: -1)
        case .bottom: GridPoint(x: index, y: height)
        case .left: GridPoint(x: -1, y: index)
        case .right: GridPoint(x: width, y: index)
        }
    }

    /// The tile directly in front of the door.
    public func entryPoint(width: Int, height: Int) -> GridPoint {
        switch side {
        case .top: GridPoint(x: index, y: 0)
        case .bottom: GridPoint(x: index, y: height - 1)
        case .left: GridPoint(x: 0, y: index)
        case .right: GridPoint(x: width - 1, y: index)
        }
    }

    /// The direction you face when walking from the door onto the grid.
    public var inward: Direction {
        switch side {
        case .top: .down
        case .bottom: .up
        case .left: .right
        case .right: .left
        }
    }

    public func isValid(width: Int, height: Int) -> Bool {
        switch side {
        case .top, .bottom: (0..<width).contains(index)
        case .left, .right: (0..<height).contains(index)
        }
    }

    public var description: String { "\(side.rawValue)[\(index)]" }
}

public enum LevelError: Error, Equatable, CustomStringConvertible {
    case emptyGrid
    case raggedRows
    case tooLarge(maxSide: Int)
    case badSymbol(Character, row: Int, column: Int)
    case doorOutOfRange(String)
    case sameDoors
    case doorNotOnIce(String)
    case noIce

    public var description: String {
        switch self {
        case .emptyGrid: "The grid has no rows."
        case .raggedRows: "All rows must be the same length."
        case .tooLarge(let maxSide): "Grids can be at most \(maxSide)×\(maxSide)."
        case .badSymbol(let c, let row, let column):
            "Unknown symbol '\(c)' at row \(row + 1), column \(column + 1). Use 1–9 for ice, # for rock, . for gap."
        case .doorOutOfRange(let which): "The \(which) door is off the edge of the grid."
        case .sameDoors: "The start and exit doors must be in different places."
        case .doorNotOnIce(let which): "The tile in front of the \(which) door must be ice."
        case .noIce: "The grid needs at least one ice tile."
        }
    }
}

/// A puzzle as authored: a grid of cells plus a start door and an exit door.
///
/// On disk a level looks like this (rows run top to bottom):
///
///     {
///       "id": "lake-01",
///       "name": "First Steps",
///       "rows": ["111", "111", "111"],
///       "start": { "side": "bottom", "index": 0 },
///       "exit":  { "side": "top",    "index": 2 }
///     }
///
/// Row symbols: `1`–`9` ice with that many steps, `#` rock, `.` gap.
public struct Level: Hashable, Sendable, Identifiable {
    public static let maxSide = 12

    public var id: String
    public var name: String
    public private(set) var width: Int
    public private(set) var height: Int
    /// Row-major: index = y * width + x.
    public private(set) var cells: [Cell]
    public var start: Door
    public var exit: Door

    public init(id: String, name: String, width: Int, height: Int, cells: [Cell], start: Door, exit: Door) {
        precondition(cells.count == width * height, "cells must hold width × height entries")
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        self.cells = cells
        self.start = start
        self.exit = exit
    }

    public init(id: String, name: String, rows: [String], start: Door, exit: Door) throws {
        guard let first = rows.first, !first.isEmpty else { throw LevelError.emptyGrid }
        let width = first.count
        guard rows.allSatisfy({ $0.count == width }) else { throw LevelError.raggedRows }
        guard width <= Level.maxSide, rows.count <= Level.maxSide else {
            throw LevelError.tooLarge(maxSide: Level.maxSide)
        }
        var cells: [Cell] = []
        for (y, row) in rows.enumerated() {
            for (x, symbol) in row.enumerated() {
                guard let cell = Cell(symbol: symbol) else {
                    throw LevelError.badSymbol(symbol, row: y, column: x)
                }
                cells.append(cell)
            }
        }
        self.init(id: id, name: name, width: width, height: rows.count, cells: cells, start: start, exit: exit)
    }

    public var rows: [String] {
        (0..<height).map { y in
            String((0..<width).map { cells[y * width + $0].symbol })
        }
    }

    public func contains(_ p: GridPoint) -> Bool {
        p.x >= 0 && p.y >= 0 && p.x < width && p.y < height
    }

    public func index(of p: GridPoint) -> Int { p.y * width + p.x }

    public func point(at index: Int) -> GridPoint { GridPoint(x: index % width, y: index / width) }

    public subscript(p: GridPoint) -> Cell {
        get { cells[index(of: p)] }
        set { cells[index(of: p)] = newValue }
    }

    public var startPosition: GridPoint { start.position(width: width, height: height) }
    public var startEntry: GridPoint { start.entryPoint(width: width, height: height) }
    public var exitPosition: GridPoint { exit.position(width: width, height: height) }
    public var exitEntry: GridPoint { exit.entryPoint(width: width, height: height) }

    /// Total number of steps on ice needed to clear the level.
    public var totalSteps: Int { cells.reduce(0) { $0 + ($1.iceCount ?? 0) } }

    /// Checks the structural rules. It does not check solvability: use `Solver` for that.
    public func validate() throws {
        guard cells.contains(where: { $0.iceCount != nil }) else { throw LevelError.noIce }
        guard start.isValid(width: width, height: height) else { throw LevelError.doorOutOfRange("start") }
        guard exit.isValid(width: width, height: height) else { throw LevelError.doorOutOfRange("exit") }
        guard start != exit else { throw LevelError.sameDoors }
        guard self[startEntry].iceCount != nil else { throw LevelError.doorNotOnIce("start") }
        guard self[exitEntry].iceCount != nil else { throw LevelError.doorNotOnIce("exit") }
    }

    /// Returns a copy with a different size. Existing cells are kept where they fit,
    /// new cells are `fill`, and doors are pulled back inside the new bounds.
    public func resized(width newWidth: Int, height newHeight: Int, fill: Cell = .ice(1)) -> Level {
        var newCells: [Cell] = []
        for y in 0..<newHeight {
            for x in 0..<newWidth {
                newCells.append(x < width && y < height ? cells[y * width + x] : fill)
            }
        }
        func clamp(_ door: Door) -> Door {
            let limit = (door.side == .top || door.side == .bottom) ? newWidth : newHeight
            return Door(side: door.side, index: min(door.index, limit - 1))
        }
        return Level(id: id, name: name, width: newWidth, height: newHeight, cells: newCells,
                     start: clamp(start), exit: clamp(exit))
    }
}

extension Level: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, name, rows, start, exit
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: c.decode(String.self, forKey: .id),
            name: c.decode(String.self, forKey: .name),
            rows: c.decode([String].self, forKey: .rows),
            start: c.decode(Door.self, forKey: .start),
            exit: c.decode(Door.self, forKey: .exit)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(rows, forKey: .rows)
        try c.encode(start, forKey: .start)
        try c.encode(exit, forKey: .exit)
    }

    /// Pretty JSON for a single level, as used by the level builder's export.
    public func jsonString() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func fromJSON(_ text: String) throws -> Level {
        try JSONDecoder().decode(Level.self, from: Data(text.utf8))
    }
}
