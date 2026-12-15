import XCTest
@testable import CrackTheIceCore

final class SolverTests: XCTestCase {
    func testSolvesAndReplays() throws {
        let level = try Level(id: "s", name: "S", rows: ["111", "111", "111"],
                              start: Door(side: .bottom, index: 0), exit: Door(side: .top, index: 2))
        let result = Solver().solve(level)
        XCTAssertEqual(result.status, .solvable)
        var game = GameState(level: level)
        XCTAssertTrue(game.play(try XCTUnwrap(result.solution)))
        XCTAssertTrue(game.isWon)
    }

    func testParityMakesSomeLevelsImpossible() throws {
        // 3×3 of ones from bottom-middle to top-middle: both ends are on the minority colour.
        let level = try Level(id: "s", name: "S", rows: ["111", "111", "111"],
                              start: Door(side: .bottom, index: 1), exit: Door(side: .top, index: 1))
        XCTAssertEqual(Solver().solve(level).status, .unsolvable)
    }

    func testSolvesFromMidGame() throws {
        let level = try Level(id: "s", name: "S", rows: ["11", "11"],
                              start: Door(side: .bottom, index: 0), exit: Door(side: .top, index: 0))
        var game = GameState(level: level)
        game.play([.up, .right])
        XCTAssertEqual(Solver().solve(game).solution, [.up, .left, .up])

        game.move(.right) // blocked by the edge; still solvable
        game.play([.up])
        game.move(.left)
        XCTAssertEqual(Solver().solve(game).solution, [.up])
    }

    /// The pruning must never throw away a real solution: compare against brute force.
    func testMatchesBruteForceOnRandomLevels() throws {
        var rng = SystemRandomNumberGenerator()
        let symbols: [Character] = ["1", "1", "1", "2", "2", "3", "#", "."]
        var checked = 0
        while checked < 300 {
            let w = Int.random(in: 1...4, using: &rng)
            let h = Int.random(in: 1...4, using: &rng)
            let rows = (0..<h).map { _ in String((0..<w).map { _ in symbols.randomElement(using: &rng)! }) }
            let sides = Side.allCases
            func randomDoor() -> Door {
                let side = sides.randomElement(using: &rng)!
                let limit = (side == .top || side == .bottom) ? w : h
                return Door(side: side, index: Int.random(in: 0..<limit, using: &rng))
            }
            let level = try Level(id: "r", name: "R", rows: rows, start: randomDoor(), exit: randomDoor())
            guard (try? level.validate()) != nil, level.totalSteps <= 14 else { continue }
            checked += 1

            let expected = bruteForceCount(GameState(level: level))
            let result = Solver(solutionLimit: 10_000).solve(level)
            XCTAssertEqual(result.solutionCount, expected, "\(level.rows) \(level.start) -> \(level.exit)")
            if let solution = result.solution {
                var game = GameState(level: level)
                XCTAssertTrue(game.play(solution) && game.isWon)
            }
        }
    }

    private func bruteForceCount(_ state: GameState) -> Int {
        if state.isWon { return 1 }
        var total = 0
        for d in state.availableMoves {
            var next = state
            next.move(d)
            total += bruteForceCount(next)
        }
        return total
    }
}

final class CatalogTests: XCTestCase {
    func testBundledLevelsAreValidAndSolvable() {
        let catalog = LevelCatalog.bundled
        XCTAssertFalse(catalog.allLevels.isEmpty)
        let ids = catalog.allLevels.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "level ids must be unique")
        for level in catalog.allLevels {
            XCTAssertNoThrow(try level.validate(), level.id)
            let result = Solver(solutionLimit: 1).solve(level)
            XCTAssertEqual(result.status, .solvable, "\(level.id) must be solvable")
        }
    }

    func testOrdering() {
        let catalog = LevelCatalog.bundled
        let all = catalog.allLevels
        XCTAssertNil(catalog.level(before: all[0].id))
        XCTAssertNil(catalog.level(after: all[all.count - 1].id))
        if all.count > 1 {
            XCTAssertEqual(catalog.level(after: all[0].id)?.id, all[1].id)
        }
    }
}
