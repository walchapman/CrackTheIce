import CrackTheIceCore
import Observation
import SwiftUI

/// Drives one play-through of a level: forwards input to the rules engine and
/// keeps the bits of presentation state the rules don't care about.
@Observable
final class GameViewModel {
    let level: Level
    private(set) var game: GameState

    /// The bear's rotation in degrees. Kept cumulative so turning from "left" to
    /// "up" rotates 90° rather than spinning 270° the other way.
    private(set) var bearAngle: Double
    /// Goes up each time a move is refused, to trigger a little bump animation.
    private(set) var bumpCount = 0
    private(set) var lastBlock: BlockReason?
    /// Goes up on every reset, so the board can drop in-flight animations.
    private(set) var resetCount = 0

    var onWin: (() -> Void)?

    init(level: Level) {
        self.level = level
        self.game = GameState(level: level)
        self.bearAngle = level.start.inward.degrees
    }

    var statusMessage: String? {
        if game.isWon { return nil }
        if game.isStuck { return "It seems you're stuck." }
        switch lastBlock {
        case .exitSealed: return "The exit opens once every tile has crumbled."
        case .startLocked: return "The way back is locked. Onward!"
        default: break
        }
        if game.location == .startDoor { return "Step onto the ice to begin." }
        return nil
    }

    func move(_ direction: Direction) {
        guard !game.isWon else { return }
        turn(to: direction)
        let outcome = withAnimation(.easeOut(duration: 0.16)) { game.move(direction) }
        switch outcome {
        case .moved(let step):
            lastBlock = nil
            if step.won { onWin?() }
        case .blocked(let reason):
            lastBlock = reason
            bumpCount += 1
        }
    }

    /// Click/tap on a square: move there if it's adjacent.
    func tap(_ point: GridPoint) {
        guard let direction = game.position.direction(to: point) else { return }
        move(direction)
    }

    func reset() {
        game = GameState(level: level)
        bearAngle = level.start.inward.degrees
        lastBlock = nil
        resetCount += 1
    }

    private func turn(to direction: Direction) {
        var delta = direction.degrees - bearAngle.truncatingRemainder(dividingBy: 360)
        delta = (delta + 540).truncatingRemainder(dividingBy: 360) - 180
        withAnimation(.easeOut(duration: 0.12)) { bearAngle += delta }
    }
}
