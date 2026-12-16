import CrackTheIceCore
import SwiftUI

/// The playing field: the grid of tiles with a ring of perimeter squares around
/// it (where the doors sit) and the bear on top.
struct BoardView: View {
    let model: GameViewModel
    let theme: Theme
    var colorblindMode: Bool
    var showMoveHints: Bool

    private var level: Level { model.level }
    private var game: GameState { model.game }

    var body: some View {
        GeometryReader { geo in
            let columns = CGFloat(level.width + 2)
            let rows = CGFloat(level.height + 2)
            let side = floor(min(geo.size.width / columns, geo.size.height / rows))
            let layout = BoardLayout(cell: side)
            let targets = showMoveHints ? Set(game.availableTargets) : []

            ZStack(alignment: .topLeading) {
                // The water (or lava) under the ice.
                RoundedRectangle(cornerRadius: side * 0.22)
                    .fill(theme.depths)
                    .overlay(
                        RoundedRectangle(cornerRadius: side * 0.22)
                            .strokeBorder(theme.depthsHighlight.opacity(0.6), lineWidth: max(1, side * 0.03))
                    )
                    .frame(width: side * CGFloat(level.width) + side * 0.2,
                           height: side * CGFloat(level.height) + side * 0.2)
                    .position(x: side * (CGFloat(level.width) / 2 + 1), y: side * (CGFloat(level.height) / 2 + 1))

                ForEach(0..<(level.width * level.height), id: \.self) { i in
                    let p = level.point(at: i)
                    TileView(
                        cell: game.cells[i],
                        isOccupied: game.position == p,
                        isTarget: targets.contains(p),
                        theme: theme,
                        colorblindMode: colorblindMode,
                        size: side
                    )
                    .position(layout.center(of: p))
                    .onTapGesture { model.tap(p) }
                }

                // The start ledge vanishes once the bear steps off it.
                if game.location == .startDoor {
                    DoorView(kind: .start, theme: theme, size: side)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                        .position(layout.center(of: level.startPosition))
                }

                DoorView(kind: .exit(open: game.isExitOpen), theme: theme, size: side)
                    .overlay {
                        if targets.contains(level.exitPosition) {
                            MoveHintGlow(cornerRadius: side * 0.18, color: theme.accent)
                                .padding(side * 0.06)
                        }
                    }
                    .position(layout.center(of: level.exitPosition))
                    .onTapGesture { model.tap(level.exitPosition) }

                PolarBearView()
                    .frame(width: side * 0.8, height: side * 0.8)
                    .rotationEffect(.degrees(model.bearAngle))
                    .keyframeAnimator(initialValue: 0.0, trigger: model.bumpCount) { content, value in
                        let facing = game.facing
                        content.offset(x: CGFloat(facing.dx) * value * side, y: CGFloat(facing.dy) * value * side)
                    } keyframes: { _ in
                        KeyframeTrack {
                            CubicKeyframe(0.12, duration: 0.06)
                            CubicKeyframe(0, duration: 0.12)
                        }
                    }
                    .opacity(game.isWon ? 0 : 1)
                    .position(layout.center(of: game.position))
                    .allowsHitTesting(false)
            }
            .frame(width: side * columns, height: side * rows)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Maps grid coordinates (where doors may be at -1 or width/height) to points.
struct BoardLayout {
    var cell: CGFloat

    func center(of p: GridPoint) -> CGPoint {
        CGPoint(x: (CGFloat(p.x) + 1.5) * cell, y: (CGFloat(p.y) + 1.5) * cell)
    }
}

/// One grid square.
struct TileView: View {
    let cell: Cell
    var isOccupied: Bool
    var isTarget: Bool
    let theme: Theme
    var colorblindMode: Bool
    let size: CGFloat

    var body: some View {
        let inset = size * 0.05
        let radius = size * 0.14
        ZStack {
            switch cell {
            case .ice(let count):
                IceTile(count: count, theme: theme, colorblindMode: colorblindMode, size: size, radius: radius)
                    .padding(inset)
                    .transition(.asymmetric(
                        insertion: .opacity,
                        removal: .scale(scale: 0.4).combined(with: .opacity)
                    ))
            case .rock:
                RockView(color: theme.rock)
                    .padding(size * 0.1)
            case .gap:
                Color.clear
            }
            if isTarget {
                MoveHintGlow(cornerRadius: radius, color: theme.accent)
                    .padding(inset)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
    }
}

private struct IceTile: View {
    let count: Int
    let theme: Theme
    var colorblindMode: Bool
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        let fill = count == 0 ? theme.tileColor(for: 1).opacity(0.75) : theme.tileColor(for: count)
        RoundedRectangle(cornerRadius: radius)
            .fill(fill)
            .overlay(
                // A soft sheen along the top edge.
                RoundedRectangle(cornerRadius: radius)
                    .fill(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                         startPoint: .top, endPoint: .center))
            )
            .overlay {
                if count <= 1 {
                    CrackShape(heavy: count == 0)
                        .stroke(theme.crackColor, style: StrokeStyle(lineWidth: max(1, size * 0.025),
                                                                     lineCap: .round, lineJoin: .round))
                        .padding(size * 0.08)
                }
            }
            .overlay {
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: size * 0.38, weight: .heavy, design: .rounded))
                        .foregroundStyle(theme.numberColor(for: count))
                        .shadow(color: .black.opacity(count >= 3 ? 0.25 : 0), radius: 1, y: 1)
                }
            }
            .overlay(alignment: .bottom) {
                if colorblindMode && count > 0 {
                    // Pips repeat the number as a shape, so colour is never the only cue.
                    HStack(spacing: size * 0.04) {
                        ForEach(0..<min(count, 5), id: \.self) { _ in
                            Circle().frame(width: size * 0.08, height: size * 0.08)
                        }
                    }
                    .foregroundStyle(theme.numberColor(for: count))
                    .padding(.bottom, size * 0.07)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(colorblindMode ? Color.black.opacity(0.55) : Color.white.opacity(0.5),
                                  lineWidth: colorblindMode ? max(1.5, size * 0.03) : 1)
            )
            .shadow(color: .black.opacity(0.25), radius: size * 0.04, y: size * 0.03)
    }
}

/// Hairline cracks drawn on tiles that are about to break.
private struct CrackShape: Shape {
    var heavy: Bool

    func path(in rect: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: pt(0.05, 0.22))
        path.addLine(to: pt(0.28, 0.3))
        path.addLine(to: pt(0.36, 0.12))
        path.move(to: pt(0.28, 0.3))
        path.addLine(to: pt(0.2, 0.52))
        path.move(to: pt(0.95, 0.72))
        path.addLine(to: pt(0.74, 0.68))
        path.addLine(to: pt(0.66, 0.9))
        if heavy {
            path.move(to: pt(0.74, 0.68))
            path.addLine(to: pt(0.55, 0.5))
            path.addLine(to: pt(0.28, 0.3))
            path.move(to: pt(0.55, 0.5))
            path.addLine(to: pt(0.78, 0.18))
            path.move(to: pt(0.55, 0.5))
            path.addLine(to: pt(0.4, 0.88))
        }
        return path
    }
}

private struct RockView: View {
    let color: Color

    var body: some View {
        ZStack {
            Ellipse()
                .fill(color)
                .overlay(
                    Ellipse()
                        .fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.3)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .scaleEffect(x: 1, y: 0.85)
            Ellipse()
                .fill(.white.opacity(0.18))
                .frame(width: 18, height: 8)
                .offset(x: -6, y: -8)
                .blur(radius: 2)
        }
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
    }
}

/// A pulsing glow that marks the squares the player can move to.
struct MoveHintGlow: View {
    let cornerRadius: CGFloat
    let color: Color
    @State private var bright = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(color.opacity(bright ? 0.32 : 0.16))
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(color, lineWidth: 4)
                .shadow(color: color, radius: bright ? 10 : 5)
                .shadow(color: color.opacity(0.8), radius: bright ? 4 : 2)
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(.white.opacity(bright ? 0.95 : 0.6), lineWidth: 1.5)
                .padding(1.5)
        }
        .opacity(bright ? 1 : 0.75)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { bright = true }
        }
    }
}

/// The start and exit points on the perimeter.
struct DoorView: View {
    enum Kind: Equatable {
        case start
        case exit(open: Bool)
    }

    let kind: Kind
    let theme: Theme
    let size: CGFloat

    var body: some View {
        let radius = size * 0.18
        ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(theme.ledge)
                .overlay(
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(.black.opacity(0.15), lineWidth: 1)
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.34, weight: .bold))
                .foregroundStyle(symbolColor)
        }
        .padding(size * 0.08)
        .opacity(dimmed ? 0.55 : 1)
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .animation(.easeInOut(duration: 0.3), value: kind)
    }

    private var symbol: String {
        switch kind {
        case .start: "flag.fill"
        case .exit(let open): open ? "star.fill" : "lock.fill"
        }
    }

    private var symbolColor: Color {
        switch kind {
        case .start: .gray
        case .exit(let open): open ? Color(hex: 0xF2B705) : .gray
        }
    }

    private var dimmed: Bool {
        switch kind {
        case .start: false
        case .exit(let open): !open
        }
    }
}
