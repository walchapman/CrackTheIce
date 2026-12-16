import XCTest
@testable import CrackTheIceCore

final class PathRecorderTests: XCTestCase {
    func testRecordsAWalkIntoALevel() throws {
        var recorder = PathRecorder(width: 3, height: 2)
        XCTAssertFalse(recorder.step(.up), "no start yet")
        recorder.setStart(Door(side: .bottom, index: 0))
        XCTAssertFalse(recorder.step(.right), "first step must go onto the grid")
        XCTAssertTrue(recorder.step(.up))        // (0,1)
        XCTAssertFalse(recorder.step(.down), "can't walk back out through the start")
        XCTAssertTrue(recorder.step(.right))     // (1,1)
        XCTAssertTrue(recorder.step(.up))        // (1,0)
        XCTAssertTrue(recorder.step(.down))      // (1,1) again
        XCTAssertTrue(recorder.step(.right))     // (2,1)
        XCTAssertTrue(recorder.step(.right))     // out the right side: exit
        XCTAssertTrue(recorder.isFinished)
        XCTAssertFalse(recorder.step(.up))

        let level = try XCTUnwrap(recorder.makeLevel(id: "r", name: "R"))
        XCTAssertEqual(level.rows, [".1.", "121"])
        XCTAssertEqual(level.exit, Door(side: .right, index: 1))
        var game = GameState(level: level)
        XCTAssertTrue(game.play(recorder.moves))
        XCTAssertTrue(game.isWon)
    }

    func testUndo() {
        var recorder = PathRecorder(width: 2, height: 2)
        recorder.setStart(Door(side: .left, index: 0))
        recorder.step(.right)
        recorder.step(.right)
        recorder.step(.right) // exits on the right
        XCTAssertTrue(recorder.isFinished)
        recorder.undo()
        XCTAssertFalse(recorder.isFinished)
        XCTAssertEqual(recorder.position, GridPoint(x: 1, y: 0))
        recorder.undo()
        XCTAssertEqual(recorder.count(at: GridPoint(x: 1, y: 0)), 0)
        XCTAssertEqual(recorder.path, [GridPoint(x: 0, y: 0)])
    }

    func testRandomWalksAlwaysMakeSolvableLevels() throws {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let w = Int.random(in: 1...5, using: &rng), h = Int.random(in: 1...5, using: &rng)
            var recorder = PathRecorder(width: w, height: h)
            let side = Side.allCases.randomElement(using: &rng)!
            let limit = (side == .top || side == .bottom) ? w : h
            recorder.setStart(Door(side: side, index: Int.random(in: 0..<limit, using: &rng)))
            var steps = 0
            while !recorder.isFinished && steps < 40 {
                if let d = Direction.allCases.shuffled(using: &rng).first(where: { recorder.canStep($0) }) {
                    recorder.step(d)
                }
                steps += 1
            }
            guard let level = recorder.makeLevel(id: "r", name: "R") else { continue }
            XCTAssertNoThrow(try level.validate())
            XCTAssertTrue(LevelDiagnostics.issues(in: level).isEmpty, "\(level.rows)")
            var game = GameState(level: level)
            XCTAssertTrue(game.play(recorder.moves) && game.isWon)
        }
    }
}

final class DiagnosticsTests: XCTestCase {
    func testParity() throws {
        // Bottom-middle to top-middle on 3×3 ones: both ends are on the plain colour,
        // so plain needs one more step than shaded; plain has 5, shaded has 4 — fine?
        // No: the start tile (1,2) is plain, which makes the corners shaded.
        let level = try Level(id: "p", name: "P", rows: ["111", "111", "111"],
                              start: Door(side: .bottom, index: 1), exit: Door(side: .top, index: 1))
        let issues = LevelDiagnostics.issues(in: level)
        XCTAssertEqual(issues.map(\.kind), [.parity])
        XCTAssertTrue(issues[0].message.contains("plain tiles have 4 and shaded tiles have 5"), issues[0].message)
    }

    func testUnreachable() throws {
        let level = try Level(id: "u", name: "U", rows: ["1#1", "1#1"],
                              start: Door(side: .left, index: 0), exit: Door(side: .left, index: 1))
        let issue = try XCTUnwrap(LevelDiagnostics.issues(in: level).first { $0.kind == .unreachable })
        XCTAssertEqual(Set(issue.tiles), [GridPoint(x: 2, y: 0), GridPoint(x: 2, y: 1)])
    }

    func testDeadEnd() throws {
        // (0,0) only touches (1,0), which has 1 step but must be re-entered twice.
        let level = try Level(id: "d", name: "D", rows: ["211", "#11"],
                              start: Door(side: .bottom, index: 1), exit: Door(side: .bottom, index: 2))
        let issue = try XCTUnwrap(LevelDiagnostics.issues(in: level).first { $0.kind == .deadEnd })
        XCTAssertEqual(issue.tiles, [GridPoint(x: 1, y: 0), GridPoint(x: 0, y: 0)])
    }

    /// Every issue reported must really make the level unsolvable.
    func testIssuesOnlyReportedForUnsolvableLevels() throws {
        var rng = SystemRandomNumberGenerator()
        let symbols: [Character] = ["1", "1", "1", "2", "2", "3", "#", "."]
        var checked = 0
        while checked < 400 {
            let w = Int.random(in: 1...4, using: &rng), h = Int.random(in: 1...4, using: &rng)
            let rows = (0..<h).map { _ in String((0..<w).map { _ in symbols.randomElement(using: &rng)! }) }
            func randomDoor() -> Door {
                let side = Side.allCases.randomElement(using: &rng)!
                let limit = (side == .top || side == .bottom) ? w : h
                return Door(side: side, index: Int.random(in: 0..<limit, using: &rng))
            }
            let level = try Level(id: "r", name: "R", rows: rows, start: randomDoor(), exit: randomDoor())
            guard (try? level.validate()) != nil else { continue }
            checked += 1
            if !LevelDiagnostics.issues(in: level).isEmpty {
                XCTAssertEqual(Solver().solve(level).status, .unsolvable, "\(level.rows) \(level.start) \(level.exit)")
            }
        }
    }

    func testBundledLevelsHaveNoIssues() {
        for level in LevelCatalog.bundled.allLevels {
            XCTAssertEqual(LevelDiagnostics.issues(in: level), [], level.id)
        }
    }

    func testSuggestsTwoTileFixesWhenNeeded() throws {
        // Needs plain +1 and shaded -1 at once, or a ±2 change; either is fine.
        let level = try Level(id: "p", name: "P", rows: ["1111", "1111"],
                              start: Door(side: .left, index: 0), exit: Door(side: .left, index: 1))
        if Solver().solve(level).status != .solvable {
            XCTAssertFalse(Solver().suggestFixes(for: level).isEmpty)
        }
    }

    func testSuggestFixes() throws {
        let level = try Level(id: "p", name: "P", rows: ["111", "111", "111"],
                              start: Door(side: .bottom, index: 1), exit: Door(side: .top, index: 1))
        let fixes = Solver().suggestFixes(for: level)
        XCTAssertFalse(fixes.isEmpty)
        for fix in fixes {
            XCTAssertEqual(Solver().solve(fix.level).status, .solvable)
            for change in fix.changes { XCTAssertEqual(fix.level[change.point], change.to) }
        }
    }
}
