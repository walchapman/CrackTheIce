import CrackTheIceCore
import SwiftUI

/// Plays one level. Arrow keys / WASD move, R resets; click or tap an adjacent square to move there.
struct GameView: View {
    let level: Level
    let theme: Theme
    /// Level number within the catalog, shown in the header. Nil for playtests.
    var number: Int?
    /// Next level in the catalog, if any. Nil for playtests.
    var nextLevel: Level?
    var isPlaytest = false

    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @AppStorage(SettingKey.colorblindMode) private var colorblindMode = false
    @AppStorage(SettingKey.showMoveHints) private var showMoveHints = true

    @State private var model: GameViewModel
    @State private var showingOptions = false
    @State private var showingWin = false
    @FocusState private var boardFocused: Bool

    init(level: Level, theme: Theme, number: Int? = nil, nextLevel: Level? = nil, isPlaytest: Bool = false) {
        self.level = level
        self.theme = theme
        self.number = number
        self.nextLevel = nextLevel
        self.isPlaytest = isPlaytest
        _model = State(initialValue: GameViewModel(level: level))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            BoardView(model: model, theme: theme, colorblindMode: colorblindMode, showMoveHints: showMoveHints)
                .padding(.horizontal, 16)
            statusBar
        }
        .background(LinearGradient(colors: theme.background, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .overlay {
            if showingWin { winPanel }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($boardFocused)
        .onKeyPress(phases: [.down, .repeat]) { press in handleKey(press) }
        .onAppear {
            boardFocused = true
            model.onWin = { handleWin() }
        }
        .onChange(of: showingOptions) { _, showing in
            if !showing { boardFocused = true }
        }
        .sheet(isPresented: $showingOptions) {
            OptionsSheet(isPlaytest: isPlaytest)
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .navigationBarBackButtonHidden(true)
    }

    // MARK: Pieces

    private var header: some View {
        HStack {
            Button { showingOptions = true } label: {
                Image(systemName: "gearshape.fill")
            }
            .buttonStyle(RoundIconButtonStyle(theme: theme))
            .help("Options")
            .keyboardShortcut(",", modifiers: .command)

            Spacer()
            VStack(spacing: 2) {
                Text(title)
                    .font(.system(.headline, design: .rounded))
                Text(level.name)
                    .font(.system(.title3, design: .rounded).weight(.bold))
            }
            .foregroundStyle(.white)
            Spacer()

            Button { reset() } label: {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(RoundIconButtonStyle(theme: theme))
            .help("Reset (R)")
        }
        .padding(16)
    }

    private var title: String {
        if isPlaytest { return "Playtest" }
        if let number { return "Level \(number)" }
        return ""
    }

    private var statusBar: some View {
        Text(model.statusMessage ?? " ")
            .font(.system(.body, design: .rounded).weight(.medium))
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.bottom, 12)
            .animation(.easeInOut(duration: 0.2), value: model.statusMessage)
    }

    private var winPanel: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "star.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color(hex: 0xF2B705))
                Text(isPlaytest ? "Solved!" : "Level complete!")
                    .font(.system(.title, design: .rounded).weight(.heavy))
                if !isPlaytest && nextLevel == nil {
                    Text("You've cleared every level so far.")
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 10) {
                    if let nextLevel, !isPlaytest {
                        Button("Next Level") { router.play(nextLevel.id) }
                            .buttonStyle(PanelButtonStyle(prominent: true, theme: theme))
                            .keyboardShortcut(.defaultAction)
                    }
                    Button("Play Again") { reset() }
                        .buttonStyle(PanelButtonStyle(prominent: isPlaytest || nextLevel == nil, theme: theme))
                    if isPlaytest {
                        Button("Back to Builder") { router.path.removeLast() }
                            .buttonStyle(PanelButtonStyle(prominent: false, theme: theme))
                    } else {
                        Button("Level Select") { router.goToLevelSelect() }
                            .buttonStyle(PanelButtonStyle(prominent: false, theme: theme))
                    }
                }
                .frame(width: 220)
            }
            .padding(28)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
            .shadow(radius: 20)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    // MARK: Actions

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard !showingWin, !showingOptions else { return .ignored }
        switch press.key {
        case .upArrow: model.move(.up)
        case .downArrow: model.move(.down)
        case .leftArrow: model.move(.left)
        case .rightArrow: model.move(.right)
        default:
            switch press.characters.lowercased() {
            case "w": model.move(.up)
            case "s": model.move(.down)
            case "a": model.move(.left)
            case "d": model.move(.right)
            case "r": reset()
            default: return .ignored
            }
        }
        return .handled
    }

    private func handleWin() {
        if !isPlaytest { progress.markCompleted(level.id) }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.spring(duration: 0.35)) { showingWin = true }
        }
    }

    private func reset() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showingWin = false
            model.reset()
        }
        boardFocused = true
    }
}

/// Settings and navigation, opened from the gear button during play.
struct OptionsSheet: View {
    var isPlaytest = false
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Options").font(.system(.title2, design: .rounded).weight(.bold))
                Spacer()
                Button("Resume") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
            Form {
                SettingsSection()
                Section {
                    if isPlaytest {
                        Button("Back to Level Builder") {
                            dismiss()
                            router.path.removeLast()
                        }
                    } else {
                        Button("Level Select") {
                            dismiss()
                            router.goToLevelSelect()
                        }
                    }
                    Button("Home") {
                        dismiss()
                        router.goHome()
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(minWidth: 340, minHeight: 360)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
    }
}

/// The game's settings, shared by the in-game options and the home screen.
struct SettingsSection: View {
    @AppStorage(SettingKey.colorblindMode) private var colorblindMode = false
    @AppStorage(SettingKey.showMoveHints) private var showMoveHints = true

    var body: some View {
        Section("Settings") {
            Toggle(isOn: $colorblindMode) {
                Text("Colorblind mode")
                Text("Adds dots and stronger outlines so tiles don't rely on colour.")
            }
            Toggle(isOn: $showMoveHints) {
                Text("Highlight possible moves")
                Text("Squares you can step to glow softly.")
            }
        }
    }
}

struct RoundIconButtonStyle: ButtonStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.white.opacity(configuration.isPressed ? 0.3 : 0.15)))
            .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
            .contentShape(Circle())
    }
}

struct PanelButtonStyle: ButtonStyle {
    var prominent: Bool
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded).weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(prominent ? .white : .primary)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(prominent ? theme.tileColor(for: 4) : Color.primary.opacity(0.08))
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}
