import XCTest
@testable import CrackTheIceCore

final class GameTests: XCTestCase {
    /// 2×2, start at bottom-left, exit at top-left.
    ///   1 1
    ///   1 2
    func makeLevel(_ rows: [String] = ["11", "12"],
                   start: Door = Door(side: .bottom, index: 0),
                   exit: Door = Door(side: .top, index: 0)) throws -> Level {
        try Level(id: "t", name: "Test", rows: rows, start: start, exit: exit)
    }

    func testStartsOnDoorFacingInward() throws {
        let game = GameState(level: try makeLevel())
        XCTAssertEqual(game.location, .startDoor)
        XCTAssertEqual(game.position, GridPoint(x: 0, y: 2))
        XCTAssertEqual(game.facing, .up)
        XCTAssertEqual(game.availableMoves, [.up])
    }

    func testFirstMoveMustEnterGrid() throws {
        var game = GameState(level: try makeLevel())
        XCTAssertEqual(game.move(.right), .blocked(.mustEnterGrid))
        XCTAssertEqual(game.facing, .right, "the player still turns")
        guard case .moved = game.move(.up) else { return XCTFail("should enter") }
        XCTAssertEqual(game.location, .tile(GridPoint(x: 0, y: 1)))
        XCTAssertEqual(game.cell(at: GridPoint(x: 0, y: 1)), .ice(0))
    }

    func testStartDoorLocksBehindPlayer() throws {
        var game = GameState(level: try makeLevel(["12", "12"]))
        game.move(.up)
        XCTAssertEqual(game.move(.down), .blocked(.startLocked))
    }

    func testTileCrumblesWhenSteppedOffAtZero() throws {
        var game = GameState(level: try makeLevel())
        game.move(.up)                 // onto (0,1): 1 -> 0
        let outcome = game.move(.right) // onto (1,1): 2 -> 1, (0,1) crumbles
        guard case .moved(let step) = outcome else { return XCTFail() }
        XCTAssertEqual(step.crumbled, GridPoint(x: 0, y: 1))
        XCTAssertEqual(game.cell(at: GridPoint(x: 0, y: 1)), .gap)
        XCTAssertEqual(game.cell(at: GridPoint(x: 1, y: 1)), .ice(1))
        XCTAssertEqual(game.move(.left), .blocked(.gap))
    }

    func testTileWithStepsLeftDoesNotCrumble() throws {
        var game = GameState(level: try makeLevel(["11", "21"], start: Door(side: .left, index: 1)))
        game.move(.right) // onto (0,1): 2 -> 1
        guard case .moved(let step) = game.move(.right) else { return XCTFail() }
        XCTAssertNil(step.crumbled)
        XCTAssertEqual(game.cell(at: GridPoint(x: 0, y: 1)), .ice(1))
    }

    func testRocksAndEdgesBlock() throws {
        var game = GameState(level: try makeLevel(["1#", "11"]))
        game.move(.up)
        game.move(.right)
        XCTAssertEqual(game.move(.up), .blocked(.rock))
        XCTAssertEqual(game.move(.right), .blocked(.edge))
    }

    func testExitIsSealedUntilEverythingCrumbles() throws {
        var game = GameState(level: try makeLevel())
        game.play([.up, .right, .up])     // (0,1) (1,1) (1,0)
        game.move(.down)                  // back to (1,1): now 0
        XCTAssertFalse(game.isExitOpen)
        // Can't go to (0,1), it crumbled. Go up again? (1,0) crumbled too. Stuck.
        XCTAssertTrue(game.isStuck)

        var winner = GameState(level: try makeLevel())
        XCTAssertTrue(winner.play([.up, .right, .up, .left]))
        XCTAssertEqual(winner.location, .tile(GridPoint(x: 0, y: 0)))
        XCTAssertFalse(winner.isExitOpen, "(1,1) still has a step left")
        XCTAssertFalse(winner.isWon)
    }

    func testWinningRun() throws {
        //   1 1
        //   1 1      start bottom:0, exit top:0
        var game = GameState(level: try makeLevel(["11", "11"]))
        XCTAssertTrue(game.play([.up, .right, .up, .left]))
        XCTAssertTrue(game.isExitOpen)
        XCTAssertEqual(game.availableMoves, [.up])
        guard case .moved(let step) = game.move(.up) else { return XCTFail() }
        XCTAssertTrue(step.won)
        XCTAssertEqual(step.crumbled, GridPoint(x: 0, y: 0))
        XCTAssertTrue(game.isWon)
        XCTAssertEqual(game.move(.down), .blocked(.finished))
        XCTAssertEqual(game.moveCount, 5)
    }

    func testExitSealedReason() throws {
        var game = GameState(level: try makeLevel(["11", "11"]))
        game.move(.up)
        game.move(.up) // onto (0,0), exit tile, but tiles remain
        XCTAssertEqual(game.move(.up), .blocked(.exitSealed))
    }

    func testMoveTowardAdjacentPoint() throws {
        var game = GameState(level: try makeLevel(["11", "11"]))
        XCTAssertNil(game.move(toward: GridPoint(x: 1, y: 0)), "not adjacent")
        XCTAssertEqual(game.availableTargets, [GridPoint(x: 0, y: 1)])
        guard case .moved = game.move(toward: GridPoint(x: 0, y: 1)) else { return XCTFail() }
    }
}

final class LevelFormatTests: XCTestCase {
    func testRoundTripsThroughJSON() throws {
        let level = try Level(id: "x", name: "X", rows: ["12#", ".31"],
                              start: Door(side: .left, index: 0), exit: Door(side: .right, index: 1))
        let decoded = try Level.fromJSON(level.jsonString())
        XCTAssertEqual(decoded, level)
        XCTAssertEqual(decoded.cells, [.ice(1), .ice(2), .rock, .gap, .ice(3), .ice(1)])
    }

    func testRejectsBadInput() {
        XCTAssertThrowsError(try Level(id: "x", name: "X", rows: ["11", "1"],
                                       start: Door(side: .top, index: 0), exit: Door(side: .bottom, index: 0)))
        XCTAssertThrowsError(try Level(id: "x", name: "X", rows: ["1x"],
                                       start: Door(side: .top, index: 0), exit: Door(side: .bottom, index: 0)))
    }

    func testValidation() throws {
        let sameDoors = try Level(id: "x", name: "X", rows: ["11"],
                                  start: Door(side: .top, index: 0), exit: Door(side: .top, index: 0))
        XCTAssertThrowsError(try sameDoors.validate()) { XCTAssertEqual($0 as? LevelError, .sameDoors) }

        let rockAtDoor = try Level(id: "x", name: "X", rows: ["#1"],
                                   start: Door(side: .top, index: 0), exit: Door(side: .bottom, index: 1))
        XCTAssertThrowsError(try rockAtDoor.validate()) { XCTAssertEqual($0 as? LevelError, .doorNotOnIce("start")) }

        let offGrid = try Level(id: "x", name: "X", rows: ["11"],
                                start: Door(side: .left, index: 3), exit: Door(side: .top, index: 1))
        XCTAssertThrowsError(try offGrid.validate()) { XCTAssertEqual($0 as? LevelError, .doorOutOfRange("start")) }
    }

    func testDoorGeometry() {
        let d = Door(side: .right, index: 2)
        XCTAssertEqual(d.position(width: 4, height: 3), GridPoint(x: 4, y: 2))
        XCTAssertEqual(d.entryPoint(width: 4, height: 3), GridPoint(x: 3, y: 2))
        XCTAssertEqual(d.inward, .left)
    }

    func testResize() throws {
        let level = try Level(id: "x", name: "X", rows: ["12", "34"],
                              start: Door(side: .bottom, index: 1), exit: Door(side: .right, index: 1))
        let bigger = level.resized(width: 3, height: 3)
        XCTAssertEqual(bigger.rows, ["121", "341", "111"])
        let smaller = level.resized(width: 1, height: 1)
        XCTAssertEqual(smaller.rows, ["1"])
        XCTAssertEqual(smaller.start, Door(side: .bottom, index: 0))
        XCTAssertEqual(smaller.exit, Door(side: .right, index: 0))
    }
}
