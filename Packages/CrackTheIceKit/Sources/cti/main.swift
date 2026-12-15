// cti: level-authoring helper for Crack the Ice.
//
//   cti validate [catalog.json]        check every level in a catalog (default: the bundled one)
//   cti solve <level.json>             solve one level and print a solution
//   cti generate [options]             search for new puzzles (see `cti help`)

import CrackTheIceCore
import Foundation

let usage = """
usage:
  cti validate [catalog.json]
  cti solve <level.json>
  cti generate --size WxH --start side:index --exit side:index [options]

generate options:
  --mask ROW,ROW,...   obstacle layout: o = ice, # = rock, . = gap (default: all ice)
  --max-count N        highest number allowed on a tile (default 2)
  --extra N            extra random wandering steps to add (default 0)
  --tries N            walks to try (default 2000)
  --seed N             random seed (default 1)
  --show N             how many of the best puzzles to print (default 3)
  --max-solutions N    only keep puzzles with at most N solutions (default: no limit)
  --max-repeats N      at most N steps beyond one per tile (default: no limit)
  --need N             require at least one tile numbered N or higher (default 1)
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func readFile(_ path: String) -> Data {
    guard let data = FileManager.default.contents(atPath: path) else { fail("cannot read \(path)") }
    return data
}

func describe(_ moves: [Direction]) -> String { String(moves.map(\.symbol)) }

func printGrid(_ level: Level) {
    let w = level.width, h = level.height
    for y in -1...h {
        var line = ""
        for x in -1...w {
            let p = GridPoint(x: x, y: y)
            if p == level.startPosition { line += "S" }
            else if p == level.exitPosition { line += "E" }
            else if level.contains(p) { line += String(level[p].symbol) }
            else { line += " " }
        }
        print("    " + line)
    }
}

// MARK: validate

func validate(_ args: [String]) {
    let catalog: LevelCatalog
    if let path = args.first {
        do { catalog = try LevelCatalog.load(from: readFile(path)) } catch { fail("\(path): \(error)") }
    } else {
        catalog = .bundled
    }
    let solver = Solver(solutionLimit: 1000, stateLimit: 20_000_000)
    var problems = 0
    var seen = Set<String>()
    for world in catalog.worlds {
        print("\(world.name) [\(world.theme)]")
        for (n, level) in world.levels.enumerated() {
            if !seen.insert(level.id).inserted {
                print("  !! duplicate id \(level.id)")
                problems += 1
            }
            do { try level.validate() } catch {
                print("  !! \(level.id): \(error)")
                problems += 1
                continue
            }
            let start = Date()
            let r = solver.solve(level)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let solutions = r.countIsCapped ? "\(r.solutionCount)+" : "\(r.solutionCount)"
            let status: String
            switch r.status {
            case .solvable: status = "ok"
            case .unsolvable: status = "UNSOLVABLE"; problems += 1
            case .gaveUp: status = "GAVE UP"; problems += 1
            }
            let line = String(format: "  %2d %@ %2dx%-2d steps %3d  solutions %@ states %8d  %5dms  %@",
                              n + 1, level.name as NSString, level.width, level.height, level.totalSteps,
                              solutions as NSString, r.statesExplored, ms, status as NSString)
            print(line)
        }
    }
    if problems > 0 { fail("\(problems) problem(s) found") }
    print("All levels valid and solvable.")
}

// MARK: solve

func solve(_ args: [String]) {
    guard let path = args.first else { fail(usage) }
    let level: Level
    do { level = try Level.fromJSON(String(decoding: readFile(path), as: UTF8.self)) } catch { fail("\(error)") }
    do { try level.validate() } catch { fail("\(error)") }
    let r = Solver(solutionLimit: 1000, stateLimit: 50_000_000).solve(level)
    printGrid(level)
    print("status: \(r.status), solutions: \(r.solutionCount)\(r.countIsCapped ? "+" : ""), states: \(r.statesExplored)")
    if let s = r.solution { print("solution: \(describe(s))") }
}

// MARK: generate

struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> UInt64 {
        // xorshift64*
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 2_685_821_657_736_338_717
    }
}

func parseDoor(_ text: String) -> Door {
    let parts = text.split(separator: ":")
    guard parts.count == 2, let side = Side(rawValue: String(parts[0])), let index = Int(parts[1]) else {
        fail("doors look like top:1, bottom:0, left:2, right:3")
    }
    return Door(side: side, index: index)
}

/// Makes a puzzle by taking a random walk from the start to the exit that touches
/// every ice tile. Each tile's number is how many times the walk stepped on it,
/// so the result is always solvable.
func randomWalkLevel(template: Level, maxCount: Int, extra: Int, rng: inout SeededRandom) -> Level? {
    let w = template.width, h = template.height
    let isIce = template.cells.map { $0.iceCount != nil }
    let iceTotal = isIce.filter { $0 }.count
    var visits = [Int](repeating: 0, count: w * h)
    var pos = template.startEntry
    visits[template.index(of: pos)] = 1
    var covered = 1
    var wander = extra

    func neighbors(_ p: GridPoint) -> [GridPoint] {
        Direction.allCases.map { p.moved($0) }.filter { template.contains($0) && isIce[template.index(of: $0)] }
    }

    /// Distance from every tile to the nearest tile in `goals`, moving over ice.
    func distances(to goals: [GridPoint]) -> [Int] {
        var dist = [Int](repeating: -1, count: w * h)
        var queue = goals
        for g in goals { dist[template.index(of: g)] = 0 }
        var head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            for n in neighbors(p) where dist[template.index(of: n)] < 0 {
                dist[template.index(of: n)] = dist[template.index(of: p)] + 1
                queue.append(n)
            }
        }
        return dist
    }

    var steps = 0
    while covered < iceTotal || wander > 0 {
        steps += 1
        if steps > 4000 { return nil }
        let options = neighbors(pos).filter { visits[template.index(of: $0)] < maxCount }
        guard !options.isEmpty else { return nil }
        let fresh = options.filter { visits[template.index(of: $0)] == 0 }
        var next: GridPoint
        if covered == iceTotal {
            next = options.randomElement(using: &rng)!
            wander -= 1
        } else if !fresh.isEmpty {
            next = fresh.randomElement(using: &rng)!
        } else if wander > 0, Int.random(in: 0..<4, using: &rng) == 0 {
            next = options.randomElement(using: &rng)!
            wander -= 1
        } else {
            // Head for the nearest untouched tile.
            let unvisited = (0..<(w * h)).filter { isIce[$0] && visits[$0] == 0 }.map { template.point(at: $0) }
            let dist = distances(to: unvisited)
            let here = dist[template.index(of: pos)]
            guard here > 0 else { return nil }
            let closer = options.filter { dist[template.index(of: $0)] == here - 1 }
            guard let pick = closer.randomElement(using: &rng) else { return nil }
            next = pick
        }
        let i = template.index(of: next)
        if visits[i] == 0 { covered += 1 }
        visits[i] += 1
        pos = next
    }

    // Walk to the exit tile along a random shortest path.
    let target = template.exitEntry
    let toExit = distances(to: [target])
    while pos != target {
        let dist = toExit
        let here = dist[template.index(of: pos)]
        guard here > 0 else { return nil }
        let closer = neighbors(pos).filter { dist[template.index(of: $0)] == here - 1 }
        pos = closer.randomElement(using: &rng)!
        visits[template.index(of: pos)] += 1
        if visits[template.index(of: pos)] > maxCount { return nil }
    }

    var cells = template.cells
    for i in cells.indices where isIce[i] { cells[i] = .ice(visits[i]) }
    return Level(id: template.id, name: template.name, width: w, height: h, cells: cells,
                 start: template.start, exit: template.exit)
}

func generate(_ args: [String]) {
    var options: [String: String] = [:]
    var i = 0
    while i < args.count {
        guard args[i].hasPrefix("--"), i + 1 < args.count else { fail(usage) }
        options[String(args[i].dropFirst(2))] = args[i + 1]
        i += 2
    }
    guard let size = options["size"], let start = options["start"], let exitDoor = options["exit"] else { fail(usage) }
    let dims = size.split(separator: "x").compactMap { Int($0) }
    guard dims.count == 2 else { fail("--size looks like 4x3") }
    let (w, h) = (dims[0], dims[1])
    let mask = options["mask"].map { $0.split(separator: ",").map(String.init) }
        ?? Array(repeating: String(repeating: "o", count: w), count: h)
    let rows = mask.map { $0.replacingOccurrences(of: "o", with: "1") }
    let template: Level
    do {
        template = try Level(id: "generated", name: "Generated", rows: rows,
                             start: parseDoor(start), exit: parseDoor(exitDoor))
        try template.validate()
    } catch { fail("\(error)") }
    guard template.width == w, template.height == h else { fail("--mask does not match --size") }

    let maxCount = Int(options["max-count"] ?? "2") ?? 2
    let extra = Int(options["extra"] ?? "0") ?? 0
    let tries = Int(options["tries"] ?? "2000") ?? 2000
    let show = Int(options["show"] ?? "3") ?? 3
    let maxSolutions = Int(options["max-solutions"] ?? "") ?? Int.max
    let maxRepeats = Int(options["max-repeats"] ?? "") ?? Int.max
    let need = Int(options["need"] ?? "1") ?? 1
    var rng = SeededRandom(seed: UInt64(options["seed"] ?? "1") ?? 1)

    let solver = Solver(solutionLimit: 50, stateLimit: 400_000)
    let iceCells = template.cells.filter { $0.iceCount != nil }.count
    var seen = Set<[Cell]>()
    var found: [(level: Level, result: Solver.Result)] = []
    for _ in 0..<tries {
        guard let level = randomWalkLevel(template: template, maxCount: maxCount, extra: extra, rng: &rng),
              level.totalSteps - iceCells <= maxRepeats,
              level.cells.contains(where: { ($0.iceCount ?? 0) >= need }),
              seen.insert(level.cells).inserted else { continue }
        let r = solver.solve(level)
        guard r.status == .solvable, r.solutionCount <= maxSolutions else { continue }
        found.append((level, r))
    }
    // Fewest solutions first, then the most search effort (a rough "trickiness" measure).
    found.sort {
        ($0.result.solutionCount, -$0.result.statesExplored) < ($1.result.solutionCount, -$1.result.statesExplored)
    }
    print("\(found.count) distinct solvable puzzles found")
    for (level, r) in found.prefix(show) {
        print("")
        printGrid(level)
        print("    solutions \(r.solutionCount)\(r.countIsCapped ? "+" : ""), states \(r.statesExplored), steps \(level.totalSteps)")
        print("    rows: \(level.rows.map { "\"\($0)\"" }.joined(separator: ", "))")
        if let s = r.solution { print("    solution: \(describe(s))") }
    }
}

// MARK: main

var arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.isEmpty ? "help" : arguments.removeFirst()
switch command {
case "validate": validate(arguments)
case "solve": solve(arguments)
case "generate": generate(arguments)
default: print(usage)
}
