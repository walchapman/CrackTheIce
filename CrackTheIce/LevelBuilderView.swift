import CrackTheIceCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Design levels in one of two ways:
///
/// * **Draw a Path:** walk the bear around an empty grid. Every step adds 1 to the tile,
///   and walking off the edge places the exit. The walk is the solution, so the level is
///   always solvable.
/// * **Edit Grid:** paint numbers, rocks and gaps directly. The level is checked as you
///   edit; if it can't be solved, the builder points at the tiles responsible and offers
///   small changes that would fix it.
struct LevelBuilderView: View {
    let catalog: LevelCatalog

    enum Mode: String, CaseIterable {
        case draw = "Draw a Path"
        case grid = "Edit Grid"
    }

    static let themeKey = "builderTheme"
    static var storedTheme: String { UserDefaults.standard.string(forKey: themeKey) ?? "water" }

    @Environment(Router.self) private var router
    @AppStorage(SettingKey.builderDraft) private var draft = ""
    @AppStorage(LevelBuilderView.themeKey) private var themeID = "water"
    @AppStorage("builderMode") private var mode: Mode = .draw

    @State private var level: Level = LevelBuilderView.blank(width: 4, height: 4)
    @State private var recorder = PathRecorder(width: 4, height: 4)
    @State private var notice: String?
    @State private var loaded = false

    private var theme: Theme { Theme.named(themeID) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                details

                switch mode {
                case .draw:
                    DrawPanel(recorder: $recorder, theme: theme, onUse: useDrawnLevel)
                case .grid:
                    GridPanel(level: $level, theme: theme)
                }

                fileActions
                if let notice {
                    Text(notice)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: theme.background, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .navigationTitle("Level Builder")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    router.goHome()
                } label: {
                    Label("Home", systemImage: "house.fill")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if let playable { router.path.append(.playtest(playable)) }
                } label: {
                    Label("Playtest", systemImage: "play.fill")
                }
                .disabled(playable == nil)
            }
        }
        .navigationBarBackButtonHidden(true)
        .onAppear(perform: loadDraft)
        .onChange(of: level) { _, newValue in draft = newValue.jsonString() }
    }

    /// The level the Playtest button would open.
    private var playable: Level? {
        switch mode {
        case .grid:
            return (try? level.validate()) != nil ? level : nil
        case .draw:
            return recorder.makeLevel(id: level.id, name: level.name)
        }
    }

    // MARK: Shared controls

    private var details: some View {
        VStack(spacing: 10) {
            HStack {
                TextField("Name", text: $level.name)
                TextField("ID", text: $level.id)
                    .frame(maxWidth: 140)
            }
            .textFieldStyle(.roundedBorder)
            HStack(spacing: 16) {
                Stepper("Width \(currentWidth)", value: widthBinding, in: 2...8)
                Stepper("Height \(currentHeight)", value: heightBinding, in: 2...8)
                Picker("Theme", selection: $themeID) {
                    ForEach(Theme.all, id: \.id) { Text($0.id.capitalized).tag($0.id) }
                }
                .frame(maxWidth: 160)
            }
            .foregroundStyle(.white)
        }
    }

    private var currentWidth: Int { mode == .draw ? recorder.width : level.width }
    private var currentHeight: Int { mode == .draw ? recorder.height : level.height }

    private var widthBinding: Binding<Int> {
        Binding(get: { currentWidth }, set: { resize(width: $0, height: currentHeight) })
    }

    private var heightBinding: Binding<Int> {
        Binding(get: { currentHeight }, set: { resize(width: currentWidth, height: $0) })
    }

    private func resize(width: Int, height: Int) {
        switch mode {
        case .draw:
            // A new size means a fresh walk; keep the start if it still fits.
            let start = recorder.start
            recorder = PathRecorder(width: width, height: height)
            if let start, start.isValid(width: width, height: height) { recorder.setStart(start) }
        case .grid:
            level = level.resized(width: width, height: height)
        }
    }

    private var fileActions: some View {
        HStack {
            Menu("New / Load") {
                Button("New 4×4") {
                    level = Self.blank(width: 4, height: 4)
                    recorder = PathRecorder(width: 4, height: 4)
                }
                Divider()
                ForEach(Array(catalog.allLevels.enumerated()), id: \.element.id) { index, bundled in
                    Button("\(index + 1). \(bundled.name)") {
                        level = bundled
                        mode = .grid
                    }
                }
            }
            .frame(maxWidth: 160)
            Spacer()
            Button {
                Clipboard.copy(level.jsonString())
                notice = "Copied the grid level. Paste it into the \"levels\" list in catalog.json."
            } label: {
                Label("Copy JSON", systemImage: "doc.on.doc")
            }
            .disabled(mode == .draw)
            Button {
                pasteLevel()
            } label: {
                Label("Paste JSON", systemImage: "doc.on.clipboard")
            }
        }
    }

    // MARK: Actions

    private func useDrawnLevel(unvisited: Cell) {
        guard let made = recorder.makeLevel(id: level.id, name: level.name, unvisited: unvisited) else { return }
        level = made
        mode = .grid
        notice = "Your walk is now the level, and it's the solution. Tweak it here if you like."
    }

    private func pasteLevel() {
        guard let text = Clipboard.read() else {
            notice = "The clipboard is empty."
            return
        }
        do {
            level = try Level.fromJSON(text)
            mode = .grid
            notice = "Level pasted."
        } catch {
            notice = "That isn't a level: \(error)"
        }
    }

    private func loadDraft() {
        guard !loaded else { return }
        loaded = true
        if let saved = try? Level.fromJSON(draft) { level = saved }
    }

    static func blank(width: Int, height: Int) -> Level {
        Level(id: "custom-01", name: "New Level", width: width, height: height,
              cells: Array(repeating: .ice(1), count: width * height),
              start: Door(side: .bottom, index: 0), exit: Door(side: .top, index: width - 1))
    }
}

// MARK: - Draw a Path

private struct DrawPanel: View {
    @Binding var recorder: PathRecorder
    let theme: Theme
    let onUse: (Cell) -> Void

    @State private var unvisitedRock = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 12) {
            Text(instructions)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)

            DrawBoard(recorder: recorder, theme: theme, unvisitedRock: unvisitedRock) { point in
                focused = true
                if recorder.start == nil || recorder.path.isEmpty, let door = recorder.door(at: point) {
                    recorder.setStart(door)
                } else {
                    withAnimation(.easeOut(duration: 0.12)) { _ = recorder.step(toward: point) }
                }
            }
            .frame(height: 400)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(phases: [.down, .repeat]) { press in handleKey(press) }
            .onAppear { focused = true }

            HStack(spacing: 12) {
                Button {
                    withAnimation(.easeOut(duration: 0.12)) { recorder.undo() }
                    focused = true
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(recorder.path.isEmpty)

                Button {
                    recorder.reset()
                    focused = true
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .disabled(recorder.path.isEmpty)

                Picker("Unused squares", selection: $unvisitedRock) {
                    Text("Gaps").tag(false)
                    Text("Rocks").tag(true)
                }
                .frame(maxWidth: 220)
                .foregroundStyle(.white)

                Spacer()
                Text("\(recorder.path.count) steps")
                    .foregroundStyle(.white.opacity(0.75))
            }

            Button {
                onUse(unvisitedRock ? .rock : .gap)
            } label: {
                Label("Use This Level", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!recorder.isFinished)
        }
    }

    private var instructions: String {
        if recorder.start == nil {
            return "Click a square around the edge to choose where the bear starts."
        }
        if recorder.isFinished {
            return "Done! Every tile's number is how many times you stepped on it, and squares you never "
                + "touched become \(unvisitedRock ? "rocks" : "gaps"). Undo to keep going, or use the level."
        }
        if recorder.path.isEmpty {
            return "Walk the solution with the arrow keys, WASD, or by clicking. Each step adds 1 to a tile. "
                + "(Click another edge square to move the start.)"
        }
        return "Keep walking. Walk off any edge to place the exit. Undo with ⌘Z or Delete."
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let direction: Direction?
        switch press.key {
        case .upArrow: direction = .up
        case .downArrow: direction = .down
        case .leftArrow: direction = .left
        case .rightArrow: direction = .right
        case .delete, .deleteForward:
            withAnimation(.easeOut(duration: 0.12)) { recorder.undo() }
            return .handled
        default:
            switch press.characters.lowercased() {
            case "w": direction = .up
            case "s": direction = .down
            case "a": direction = .left
            case "d": direction = .right
            default: return .ignored
            }
        }
        if let direction {
            withAnimation(.easeOut(duration: 0.12)) { _ = recorder.step(direction) }
        }
        return .handled
    }
}

private struct DrawBoard: View {
    let recorder: PathRecorder
    let theme: Theme
    let unvisitedRock: Bool
    let onTap: (GridPoint) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = recorder.width, h = recorder.height
            let side = floor(min(geo.size.width / CGFloat(w + 2), geo.size.height / CGFloat(h + 2)))
            let layout = BoardLayout(cell: side)
            let targets = Set(Direction.allCases.filter { recorder.canStep($0) }
                .compactMap { d in recorder.position.map { $0.moved(d) } })
            let choosingStart = recorder.path.isEmpty

            ZStack(alignment: .topLeading) {
                BoardWater(width: w, height: h, side: side, theme: theme)

                ForEach(0..<(w * h), id: \.self) { i in
                    let p = GridPoint(x: i % w, y: i / w)
                    let count = recorder.count(at: p)
                    Group {
                        if count > 0 {
                            TileView(cell: .ice(count), isOccupied: false, isTarget: targets.contains(p),
                                     theme: theme, colorblindMode: false, size: side)
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: side * 0.14)
                                    .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .padding(side * 0.05)
                                if targets.contains(p) {
                                    MoveHintGlow(cornerRadius: side * 0.14, color: theme.accent)
                                        .padding(side * 0.05)
                                }
                            }
                            .frame(width: side, height: side)
                            .contentShape(Rectangle())
                        }
                    }
                    .position(layout.center(of: p))
                    .onTapGesture { onTap(p) }
                }

                ForEach(perimeter(w, h), id: \.self) { door in
                    let p = door.position(width: w, height: h)
                    Group {
                        if door == recorder.start {
                            DoorView(kind: .start, theme: theme, size: side)
                        } else if door == recorder.exit {
                            DoorView(kind: .exit(open: true), theme: theme, size: side)
                        } else if targets.contains(p) {
                            MoveHintGlow(cornerRadius: side * 0.18, color: theme.accent)
                                .padding(side * 0.14)
                                .frame(width: side, height: side)
                        } else if choosingStart {
                            RoundedRectangle(cornerRadius: side * 0.18)
                                .strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .padding(side * 0.14)
                                .frame(width: side, height: side)
                        } else {
                            Color.clear.frame(width: side, height: side)
                        }
                    }
                    .contentShape(Rectangle())
                    .position(layout.center(of: p))
                    .onTapGesture { onTap(p) }
                }

                if let position = recorder.position, !recorder.isFinished {
                    PolarBearView()
                        .frame(width: side * 0.8, height: side * 0.8)
                        .rotationEffect(.degrees(recorder.facing?.degrees ?? 0))
                        .position(layout.center(of: position))
                        .allowsHitTesting(false)
                }
            }
            .frame(width: side * CGFloat(w + 2), height: side * CGFloat(h + 2))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func perimeter(_ w: Int, _ h: Int) -> [Door] {
        (0..<w).flatMap { [Door(side: .top, index: $0), Door(side: .bottom, index: $0)] }
            + (0..<h).flatMap { [Door(side: .left, index: $0), Door(side: .right, index: $0)] }
    }
}

// MARK: - Edit Grid

private struct GridPanel: View {
    @Binding var level: Level
    let theme: Theme

    enum Tool: Hashable, CaseIterable {
        case raise, lower, ice(Int), rock, gap, start, exit

        static var allCases: [Tool] {
            [.raise, .lower, .ice(1), .ice(2), .ice(3), .ice(4), .rock, .gap, .start, .exit]
        }

        var label: String {
            switch self {
            case .raise: "+1"
            case .lower: "−1"
            case .ice(let n): "\(n)"
            case .rock: "Rock"
            case .gap: "Gap"
            case .start: "Start"
            case .exit: "Exit"
            }
        }

        var isDoor: Bool { self == .start || self == .exit }
    }

    /// What the automatic check found.
    struct Analysis: Equatable {
        var issues: [LevelIssue] = []
        var result: Solver.Result?
        /// Nil while still searching.
        var fixes: [LevelFix]?
    }

    @AppStorage(SettingKey.colorblindMode) private var colorblindMode = false
    @State private var tool: Tool = .raise
    @State private var analysis: Analysis?
    @State private var showCheckerboard = false
    @State private var showSolution = false
    @State private var hoveredFix: LevelFix?

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Picker("Tool", selection: $tool) {
                    ForEach(Tool.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(toolHint)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            EditorBoard(level: level, tool: tool, theme: theme, colorblindMode: colorblindMode,
                        shading: shadingOn, highlights: highlights,
                        onCell: apply(at:), onDoorSlot: placeDoor(_:))
                .frame(height: 400)

            HStack {
                Toggle("Show checkerboard", isOn: $showCheckerboard)
                Spacer()
                Text("\(level.totalSteps) steps")
                    .foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white)

            statusPanel
        }
        .task(id: level) { await analyze(level) }
    }

    private var toolHint: String {
        switch tool {
        case .raise: "Click tiles to add a step. Clicking a gap turns it into a 1."
        case .lower: "Click tiles to remove a step. A 1 becomes a gap."
        case .start, .exit: "Click a square around the edge of the grid to place the \(tool == .start ? "start" : "exit")."
        default: "Click tiles to paint them."
        }
    }

    private var hasParityIssue: Bool { analysis?.issues.contains { $0.kind == .parity } ?? false }
    private var shadingOn: Bool { showCheckerboard || hasParityIssue }

    /// Tiles to outline: red for problems, yellow for the fix under the pointer.
    private var highlights: [GridPoint: Color] {
        var result: [GridPoint: Color] = [:]
        for issue in analysis?.issues ?? [] {
            for p in issue.tiles { result[p] = .red }
        }
        for p in hoveredFix?.points ?? [] { result[p] = .yellow }
        return result
    }

    // MARK: Status

    @ViewBuilder
    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let analysis {
                if let first = analysis.issues.first, first.kind == .invalid {
                    Label(first.message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                } else if let result = analysis.result {
                    resultView(result, analysis: analysis)
                } else {
                    checking
                }
            } else {
                checking
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.25)))
        .foregroundStyle(.white)
    }

    private var checking: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Checking…").foregroundStyle(.white.opacity(0.75))
        }
    }

    @ViewBuilder
    private func resultView(_ result: Solver.Result, analysis: Analysis) -> some View {
        switch result.status {
        case .solvable:
            let count = result.countIsCapped ? "\(result.solutionCount)+" : "\(result.solutionCount)"
            Label("Solvable: \(count) solution\(result.solutionCount == 1 ? "" : "s")",
                  systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.headline)
            Text("Fewer solutions usually means a trickier puzzle.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
            if let solution = result.solution {
                Toggle("Show a solution", isOn: $showSolution)
                if showSolution {
                    Text(solution.map(\.arrow).joined(separator: " "))
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
            }

        case .unsolvable:
            Label("Not solvable", systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .font(.headline)
            if analysis.issues.isEmpty {
                Text("""
                No single tile is to blame: the numbers balance, but there's no one walk that clears \
                everything. Try the suggestions below, or switch to Draw a Path to sketch a route first.
                """)
                .font(.callout)
            } else {
                ForEach(analysis.issues, id: \.self) { issue in
                    Label {
                        Text(issue.message).font(.callout)
                    } icon: {
                        Image(systemName: icon(for: issue.kind)).foregroundStyle(.red)
                    }
                }
                if !analysis.issues.allSatisfy({ $0.tiles.isEmpty }) {
                    Text("Problem tiles are outlined in red.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            fixesView(analysis.fixes)

        case .gaveUp:
            Label("Too big to check completely. Try a smaller grid or fewer high numbers.",
                  systemImage: "questionmark.circle.fill")
                .foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private func fixesView(_ fixes: [LevelFix]?) -> some View {
        Divider().overlay(.white.opacity(0.3))
        if let fixes {
            if fixes.isEmpty {
                Text("No one- or two-tile change fixes this. Try reshaping the route.")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.75))
            } else {
                Text("Quick fixes: click one to apply it.")
                    .font(.subheadline.weight(.semibold))
                ForEach(fixes, id: \.self) { fix in
                    Button {
                        hoveredFix = nil
                        level = fix.level
                    } label: {
                        Label(fix.summary, systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .onHover { inside in
                        if inside { hoveredFix = fix } else if hoveredFix == fix { hoveredFix = nil }
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Looking for quick fixes…").foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    private func icon(for kind: LevelIssue.Kind) -> String {
        switch kind {
        case .parity: "checkerboard.rectangle"
        case .unreachable: "point.3.connected.trianglepath.dotted"
        case .deadEnd: "arrow.uturn.backward.circle"
        case .invalid: "exclamationmark.triangle"
        }
    }

    // MARK: Checking

    /// Runs after each edit (after a short pause, so rapid clicks don't pile up work).
    private func analyze(_ snapshot: Level) async {
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        showSolution = false

        let issues = LevelDiagnostics.issues(in: snapshot)
        if issues.first?.kind == .invalid {
            analysis = Analysis(issues: issues)
            return
        }
        analysis = Analysis(issues: issues)

        let result = await runCancellable {
            Solver(solutionLimit: 100, stateLimit: 1_500_000).solve(snapshot)
        }
        guard !Task.isCancelled else { return }
        analysis = Analysis(issues: issues, result: result, fixes: result.status == .unsolvable ? nil : [])

        guard result.status == .unsolvable else { return }
        let fixes = await runCancellable {
            Solver(stateLimit: 200_000).suggestFixes(for: snapshot, isCancelled: { Task.isCancelled })
        }
        guard !Task.isCancelled else { return }
        analysis?.fixes = fixes
    }

    /// Runs heavy work off the main thread, cancelling it if this view's task is cancelled.
    private func runCancellable<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        let task = Task.detached(priority: .userInitiated) { work() }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    // MARK: Editing

    private func apply(at point: GridPoint) {
        switch tool {
        case .raise:
            switch level[point] {
            case .ice(let n): level[point] = .ice(min(n + 1, Cell.maxIceCount))
            case .gap, .rock: level[point] = .ice(1)
            }
        case .lower:
            if case .ice(let n) = level[point] { level[point] = n > 1 ? .ice(n - 1) : .gap }
        case .ice(let n): level[point] = .ice(n)
        case .rock: level[point] = .rock
        case .gap: level[point] = .gap
        case .start, .exit: break
        }
    }

    private func placeDoor(_ door: Door) {
        switch tool {
        case .start: level.start = door
        case .exit: level.exit = door
        default: break
        }
    }
}

/// The grid editor, with clickable door slots around the edge.
private struct EditorBoard: View {
    let level: Level
    let tool: GridPanel.Tool
    let theme: Theme
    let colorblindMode: Bool
    var shading: Bool
    var highlights: [GridPoint: Color]
    let onCell: (GridPoint) -> Void
    let onDoorSlot: (Door) -> Void

    var body: some View {
        GeometryReader { geo in
            let side = floor(min(geo.size.width / CGFloat(level.width + 2), geo.size.height / CGFloat(level.height + 2)))
            let layout = BoardLayout(cell: side)
            ZStack(alignment: .topLeading) {
                BoardWater(width: level.width, height: level.height, side: side, theme: theme)

                ForEach(0..<(level.width * level.height), id: \.self) { i in
                    let p = level.point(at: i)
                    TileView(cell: level.cells[i], isOccupied: false, isTarget: false, theme: theme,
                             colorblindMode: colorblindMode, size: side)
                        .overlay {
                            if level.cells[i] == .gap {
                                RoundedRectangle(cornerRadius: side * 0.14)
                                    .strokeBorder(.white.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .padding(side * 0.05)
                            }
                        }
                        .overlay {
                            if shading && LevelDiagnostics.isShaded(p, in: level) {
                                StripesShape(spacing: side * 0.12)
                                    .stroke(.black.opacity(0.28), lineWidth: side * 0.035)
                                    .clipShape(RoundedRectangle(cornerRadius: side * 0.14))
                                    .padding(side * 0.05)
                                    .allowsHitTesting(false)
                            }
                        }
                        .overlay {
                            if let color = highlights[p] {
                                RoundedRectangle(cornerRadius: side * 0.14)
                                    .strokeBorder(color, lineWidth: 3.5)
                                    .shadow(color: color, radius: 4)
                                    .padding(side * 0.03)
                                    .allowsHitTesting(false)
                            }
                        }
                        .position(layout.center(of: p))
                        .onTapGesture { onCell(p) }
                }

                ForEach(doorSlots, id: \.self) { door in
                    let p = door.position(width: level.width, height: level.height)
                    Group {
                        if door == level.start {
                            DoorView(kind: .start, theme: theme, size: side)
                        } else if door == level.exit {
                            DoorView(kind: .exit(open: true), theme: theme, size: side)
                        } else if tool.isDoor {
                            RoundedRectangle(cornerRadius: side * 0.18)
                                .strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .padding(side * 0.12)
                                .frame(width: side, height: side)
                        } else {
                            Color.clear.frame(width: side, height: side)
                        }
                    }
                    .contentShape(Rectangle())
                    .position(layout.center(of: p))
                    .onTapGesture { onDoorSlot(door) }
                }
            }
            .frame(width: side * CGFloat(level.width + 2), height: side * CGFloat(level.height + 2))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var doorSlots: [Door] {
        (0..<level.width).flatMap { [Door(side: .top, index: $0), Door(side: .bottom, index: $0)] }
            + (0..<level.height).flatMap { [Door(side: .left, index: $0), Door(side: .right, index: $0)] }
    }
}

/// The water (or lava) under an editor grid.
private struct BoardWater: View {
    let width: Int
    let height: Int
    let side: CGFloat
    let theme: Theme

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.22)
            .fill(theme.depths)
            .frame(width: side * CGFloat(width) + side * 0.2, height: side * CGFloat(height) + side * 0.2)
            .position(x: side * (CGFloat(width) / 2 + 1), y: side * (CGFloat(height) / 2 + 1))
    }
}

/// Diagonal hatching used to mark the shaded squares of the checkerboard.
private struct StripesShape: Shape {
    var spacing: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += max(spacing, 2)
        }
        return path
    }
}

extension Direction {
    var arrow: String {
        switch self {
        case .up: "↑"
        case .down: "↓"
        case .left: "←"
        case .right: "→"
        }
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    static func read() -> String? {
        #if os(macOS)
        NSPasteboard.general.string(forType: .string)
        #else
        UIPasteboard.general.string
        #endif
    }
}
