import CrackTheIceCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Design levels: paint tiles, place the doors, check solvability, playtest, and
/// copy the level as JSON to paste into Resources/catalog.json.
struct LevelBuilderView: View {
    let catalog: LevelCatalog

    enum Tool: Hashable, CaseIterable {
        case ice(Int), rock, gap, start, exit

        static var allCases: [Tool] { [.ice(1), .ice(2), .ice(3), .ice(4), .rock, .gap, .start, .exit] }

        var label: String {
            switch self {
            case .ice(let n): "\(n)"
            case .rock: "Rock"
            case .gap: "Gap"
            case .start: "Start"
            case .exit: "Exit"
            }
        }

        var isDoor: Bool { self == .start || self == .exit }
    }

    enum Check: Equatable {
        case idle
        case running
        case done(Solver.Result)
    }

    static let themeKey = "builderTheme"
    static var storedTheme: String { UserDefaults.standard.string(forKey: themeKey) ?? "water" }

    @Environment(Router.self) private var router
    @AppStorage(SettingKey.builderDraft) private var draft = ""
    @AppStorage(LevelBuilderView.themeKey) private var themeID = "water"
    @AppStorage(SettingKey.colorblindMode) private var colorblindMode = false

    @State private var level: Level = LevelBuilderView.blank(width: 4, height: 4)
    @State private var tool: Tool = .ice(1)
    @State private var check: Check = .idle
    @State private var checkTask: Task<Void, Never>?
    @State private var showSolution = false
    @State private var notice: String?
    @State private var loaded = false

    private var theme: Theme { Theme.named(themeID) }

    private var validationError: String? {
        do {
            try level.validate()
            return nil
        } catch {
            return "\(error)"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                details
                toolPicker
                EditorBoard(level: level, tool: tool, theme: theme, colorblindMode: colorblindMode,
                            onCell: apply(at:), onDoorSlot: placeDoor(_:))
                    .frame(height: 420)
                checkPanel
                fileActions
                if let notice {
                    Text(notice).font(.footnote).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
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
                    router.path.append(.playtest(level))
                } label: {
                    Label("Playtest", systemImage: "play.fill")
                }
                .disabled(validationError != nil)
            }
        }
        .navigationBarBackButtonHidden(true)
        .onAppear(perform: loadDraft)
        .onChange(of: level) { _, newValue in
            draft = newValue.jsonString()
            checkTask?.cancel()
            check = .idle
            showSolution = false
        }
    }

    // MARK: Sections

    private var details: some View {
        VStack(spacing: 10) {
            HStack {
                TextField("Name", text: $level.name)
                TextField("ID", text: $level.id)
                    .frame(maxWidth: 140)
            }
            .textFieldStyle(.roundedBorder)
            HStack(spacing: 16) {
                Stepper("Width \(level.width)", value: widthBinding, in: 2...8)
                Stepper("Height \(level.height)", value: heightBinding, in: 2...8)
                Picker("Theme", selection: $themeID) {
                    ForEach(Theme.all, id: \.id) { Text($0.id.capitalized).tag($0.id) }
                }
                .frame(maxWidth: 160)
            }
            .foregroundStyle(.white)
        }
    }

    private var toolPicker: some View {
        VStack(spacing: 6) {
            Picker("Tool", selection: $tool) {
                ForEach(Tool.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(tool.isDoor
                 ? "Click a square around the edge of the grid to place the \(tool == .start ? "start" : "exit")."
                 : "Click tiles to paint them.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private var checkPanel: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    runCheck()
                } label: {
                    Label("Check Solvable", systemImage: "checkmark.seal")
                }
                .disabled(validationError != nil || check == .running)
                Spacer()
                Text("\(level.totalSteps) steps")
                    .foregroundStyle(.white.opacity(0.75))
            }
            Group {
                if let validationError {
                    Label(validationError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                } else {
                    switch check {
                    case .idle:
                        Text("Not checked yet.").foregroundStyle(.white.opacity(0.75))
                    case .running:
                        ProgressView().controlSize(.small)
                    case .done(let result):
                        resultView(result)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.25)))
    }

    @ViewBuilder
    private func resultView(_ result: Solver.Result) -> some View {
        switch result.status {
        case .solvable:
            VStack(alignment: .leading, spacing: 6) {
                let count = result.countIsCapped ? "\(result.solutionCount)+" : "\(result.solutionCount)"
                Label("Solvable: \(count) solution\(result.solutionCount == 1 ? "" : "s")",
                      systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("\(result.statesExplored) positions searched. Fewer solutions usually means a trickier puzzle.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                if let solution = result.solution {
                    Toggle("Show a solution", isOn: $showSolution)
                        .foregroundStyle(.white)
                    if showSolution {
                        Text(solution.map(\.arrow).joined(separator: " "))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.white)
                            .textSelection(.enabled)
                    }
                }
            }
        case .unsolvable:
            Label("Not solvable.", systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        case .gaveUp:
            Label("Too big to check completely. Try a smaller grid or fewer high numbers.",
                  systemImage: "questionmark.circle.fill")
                .foregroundStyle(.orange)
        }
    }

    private var fileActions: some View {
        HStack {
            Menu("New / Load") {
                Button("New 4×4") { level = Self.blank(width: 4, height: 4) }
                Divider()
                ForEach(Array(catalog.allLevels.enumerated()), id: \.element.id) { index, bundled in
                    Button("\(index + 1). \(bundled.name)") { level = bundled }
                }
            }
            .frame(maxWidth: 160)
            Spacer()
            Button {
                Clipboard.copy(level.jsonString())
                notice = "Copied. Paste it into the \"levels\" list in catalog.json."
            } label: {
                Label("Copy JSON", systemImage: "doc.on.doc")
            }
            Button {
                pasteLevel()
            } label: {
                Label("Paste JSON", systemImage: "doc.on.clipboard")
            }
        }
    }

    // MARK: Editing

    private var widthBinding: Binding<Int> {
        Binding(get: { level.width }, set: { level = level.resized(width: $0, height: level.height) })
    }

    private var heightBinding: Binding<Int> {
        Binding(get: { level.height }, set: { level = level.resized(width: level.width, height: $0) })
    }

    private func apply(at point: GridPoint) {
        switch tool {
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

    private func runCheck() {
        let snapshot = level
        check = .running
        checkTask = Task {
            let result = await Task.detached(priority: .userInitiated) {
                Solver(solutionLimit: 100, stateLimit: 3_000_000).solve(snapshot)
            }.value
            guard !Task.isCancelled, snapshot == level else { return }
            check = .done(result)
        }
    }

    private func pasteLevel() {
        guard let text = Clipboard.read() else {
            notice = "The clipboard is empty."
            return
        }
        do {
            level = try Level.fromJSON(text)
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

/// The editable grid, with clickable door slots around the edge.
private struct EditorBoard: View {
    let level: Level
    let tool: LevelBuilderView.Tool
    let theme: Theme
    let colorblindMode: Bool
    let onCell: (GridPoint) -> Void
    let onDoorSlot: (Door) -> Void

    var body: some View {
        GeometryReader { geo in
            let side = floor(min(geo.size.width / CGFloat(level.width + 2), geo.size.height / CGFloat(level.height + 2)))
            let layout = BoardLayout(cell: side)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: side * 0.22)
                    .fill(theme.depths)
                    .frame(width: side * CGFloat(level.width) + side * 0.2,
                           height: side * CGFloat(level.height) + side * 0.2)
                    .position(x: side * (CGFloat(level.width) / 2 + 1), y: side * (CGFloat(level.height) / 2 + 1))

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
                        .position(layout.center(of: p))
                        .onTapGesture { onCell(p) }
                }

                ForEach(doorSlots, id: \.self) { door in
                    let p = door.position(width: level.width, height: level.height)
                    Group {
                        if door == level.start {
                            DoorView(kind: .start(locked: false), theme: theme, size: side)
                        } else if door == level.exit {
                            DoorView(kind: .exit(open: true), theme: theme, size: side)
                        } else if tool.isDoor {
                            RoundedRectangle(cornerRadius: side * 0.18)
                                .strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .padding(side * 0.12)
                                .frame(width: side, height: side)
                                .contentShape(Rectangle())
                        } else {
                            Color.clear.frame(width: side, height: side)
                        }
                    }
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
