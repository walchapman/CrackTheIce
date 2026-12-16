# Crack the Ice

A puzzle game about crossing breakable ice. Every tile shows how many more times
it can be stepped on. Step onto the grid from the start, wear every tile down
to nothing, and leave through the exit.

Built with SwiftUI for macOS 14+ and iOS 17+ from one codebase.

## Rules

- The bear starts on the **start** square outside the grid. The first move is
  onto the tile directly in front of it. After that the start locks.
- Stepping onto a tile lowers its number by one. A tile at 0 **crumbles** as
  soon as you step off it, leaving a hole.
- Holes and **rocks** block movement. Moves are up, down, left and right only.
- The **exit** only opens once every tile is at 0. Then you step off the
  grid through it.
- If no move is left, the game says so. **Reset** is always in the top-right
  corner.

### Controls

| | macOS | iPhone / iPad |
|---|---|---|
| Move | Arrow keys or WASD, or click an adjacent tile | Tap an adjacent tile |
| Reset | R, or the ↺ button | ↺ button |
| Options | ⌘, or the ⚙ button | ⚙ button |

## Running it

1. Open `CrackTheIce.xcodeproj` in Xcode 16 or later.
2. Pick the **CrackTheIce** scheme and **My Mac** as the destination.
3. Press ⌘R.

To run it on an iPhone or the iOS Simulator, pick that destination instead.
On a physical device you need to set your team under
*Signing & Capabilities*.

## Project layout

```
CrackTheIce.xcodeproj         Xcode project (one multiplatform app target)
CrackTheIce/                  SwiftUI app: screens, board drawing, themes
Packages/CrackTheIceKit/      Swift package, no UI code
  Sources/CrackTheIceCore/    Rules engine, level format, solver, level catalog
    Resources/catalog.json    The shipped levels
  Sources/cti/                Command-line level tool (validate / solve / generate)
  Tests/                      Unit tests, incl. "every shipped level is solvable"
```

The rules live in `CrackTheIceCore` with no SwiftUI dependency. That keeps them
fully testable, lets the iPhone version reuse them unchanged, and lets the
level tools and CI run on Linux.

## Levels

Levels live in `Packages/CrackTheIceKit/Sources/CrackTheIceCore/Resources/catalog.json`,
grouped into worlds. Each world has a colour theme (`water` and `lava` exist so far):

```json
{
  "id": "lake-02",
  "name": "Twice Over",
  "start": {"side": "bottom", "index": 1},
  "exit": {"side": "right", "index": 0},
  "rows": [
    "111",
    "211",
    "111"
  ]
}
```

- `rows` run top to bottom. `1`–`9` is ice with that many steps, `#` is a rock
  and `.` is a gap.
- A door's `side` is `top`, `bottom`, `left` or `right`. Its `index` counts
  columns (top/bottom) or rows (left/right) from 0.

### Level builder (in the app)

Open **Level Builder** from the home screen. It has two modes:

- **Draw a Path:** pick a start on the edge of an empty grid and walk the
  solution with the arrow keys, WASD or clicks. Every step adds 1 to a tile,
  and walking off an edge places the exit. Undo with ⌘Z or Delete. Squares
  you never touch become gaps or rocks. The result is always solvable,
  because your walk is the solution.
- **Edit Grid:** paint tiles (+1 / −1, a number, rock or gap) and place the
  doors. The level is re-checked after every edit. If it can't be solved, the
  builder explains why:
  - **Checkerboard:** steps alternate between plain and shaded squares, so the
    numbers on each colour must balance. The board shades the checkerboard and
    tells you how much to add or remove.
  - **Walled off:** tiles that rocks or gaps cut off from the start.
  - **Dead ends:** a tile with only one neighbour that needs more steps than
    that neighbour has.

  It also suggests one- or two-tile changes that would make the level
  solvable. Point at one to see the tiles; click it to apply.

**Playtest** plays the current level. **Copy JSON** puts the level on the
clipboard, ready to paste into `catalog.json`. Your work in progress is
saved automatically.

### Level tool (command line)

```bash
cd Packages/CrackTheIceKit
swift run cti validate                       # check every shipped level
swift run cti solve my-level.json            # solve a single level
swift run cti generate --size 5x5 --start left:2 --exit right:2 \
    --mask ooooo,o#ooo,ooooo,ooo#o,ooooo --max-count 2 --max-repeats 6
```

`generate` builds puzzles that are guaranteed to be solvable. It takes random
walks from start to exit, and each tile's number is how many times the walk
stepped on it. It then ranks the results by how few solutions they have.
Run `swift run cti help` to see all options.

## Tests

```bash
cd Packages/CrackTheIceKit && swift test
```

CI runs these tests on Linux and builds the app for macOS and the iOS
Simulator on every push.

## Ideas for later

- Powers: vault over a one-tile gap, knight-style jumps, a limited undo.
- More worlds (lava is already themed), with 10–20 levels each.
- Swipe controls on iPhone, sound and music, nicer art.
- Custom levels shared between players.
