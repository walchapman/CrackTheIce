import CrackTheIceCore
import SwiftUI

struct HomeView: View {
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @State private var showingSettings = false
    @State private var confirmingReset = false

    private let theme = Theme.water

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            PolarBearView()
                .frame(width: 120, height: 120)
            VStack(spacing: 6) {
                Text("Crack the Ice")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                Text("Clear every tile. Find the way out.")
                    .font(.system(.title3, design: .rounded))
                    .opacity(0.8)
            }
            .foregroundStyle(.white)

            VStack(spacing: 12) {
                Button("Play") { router.path.append(.levelSelect) }
                    .buttonStyle(PanelButtonStyle(prominent: true, theme: theme))
                    .keyboardShortcut(.defaultAction)
                Button("Level Builder") { router.path.append(.builder) }
                    .buttonStyle(HomeSecondaryButtonStyle())
                Button("Settings") { showingSettings = true }
                    .buttonStyle(HomeSecondaryButtonStyle())
            }
            .frame(width: 240)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: theme.background, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .sheet(isPresented: $showingSettings) {
            VStack(spacing: 0) {
                HStack {
                    Text("Settings").font(.system(.title2, design: .rounded).weight(.bold))
                    Spacer()
                    Button("Done") { showingSettings = false }
                        .keyboardShortcut(.cancelAction)
                }
                .padding()
                Form {
                    SettingsSection()
                    Section("Progress") {
                        Button("Reset Progress…", role: .destructive) { confirmingReset = true }
                    }
                }
                .formStyle(.grouped)
            }
            .frame(minWidth: 340, minHeight: 320)
            .confirmationDialog("Reset all progress?", isPresented: $confirmingReset) {
                Button("Reset Progress", role: .destructive) { progress.reset() }
            } message: {
                Text("Every level except the first will be locked again.")
            }
        }
    }
}

struct HomeSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded).weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(configuration.isPressed ? 0.25 : 0.12)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.25), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct LevelSelectView: View {
    let catalog: LevelCatalog
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress

    private let columns = [GridItem(.adaptive(minimum: 92, maximum: 120), spacing: 14)]

    var body: some View {
        let firstTheme = Theme.named(catalog.worlds.first?.theme ?? "water")
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(catalog.worlds) { world in
                    let theme = Theme.named(world.theme)
                    VStack(alignment: .leading, spacing: 14) {
                        Text(world.name)
                            .font(.system(.title, design: .rounded).weight(.heavy))
                            .foregroundStyle(.white)
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(world.levels) { level in
                                levelButton(level, theme: theme)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .background(LinearGradient(colors: firstTheme.background, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .navigationTitle("Levels")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    router.goHome()
                } label: {
                    Label("Home", systemImage: "house.fill")
                }
            }
        }
        .navigationBarBackButtonHidden(true)
    }

    private func levelButton(_ level: Level, theme: Theme) -> some View {
        let number = (catalog.allLevels.firstIndex(of: level) ?? 0) + 1
        let unlocked = progress.isUnlocked(level.id, in: catalog)
        let done = progress.isCompleted(level.id)
        return Button {
            router.play(level.id)
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(unlocked ? theme.tileColor(for: done ? 1 : 3) : theme.depthsHighlight.opacity(0.5))
                    if unlocked {
                        Text("\(number)")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .foregroundStyle(theme.numberColor(for: done ? 1 : 3))
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(height: 72)
                .overlay(alignment: .topTrailing) {
                    if done {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.white, Color(hex: 0x2BA84A))
                            .font(.system(size: 20))
                            .padding(5)
                    }
                }
                Text(unlocked ? level.name : "Locked")
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundStyle(.white.opacity(unlocked ? 0.9 : 0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
    }
}
