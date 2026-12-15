import SwiftUI

/// A world's colour scheme. Tiles get darker the more steps they have left,
/// fading to a cracked near-white at 1.
struct Theme: Equatable {
    var id: String
    /// Tile colours for counts 1, 2, 3, 4, 5+.
    var tileColors: [Color]
    /// Number colours for counts 1, 2, 3, 4, 5+.
    var numberColors: [Color]
    var crackColor: Color
    /// The "floor" under the ice (water, lava...), seen through holes and around the grid.
    var depths: Color
    var depthsHighlight: Color
    var background: [Color]
    var ledge: Color
    var accent: Color
    var rock: Color

    func tileColor(for count: Int) -> Color {
        tileColors[min(max(count, 1), tileColors.count) - 1]
    }

    func numberColor(for count: Int) -> Color {
        numberColors[min(max(count, 1), numberColors.count) - 1]
    }

    static func named(_ id: String) -> Theme {
        switch id {
        case "lava": .lava
        default: .water
        }
    }

    static let all: [Theme] = [.water, .lava]

    static let water = Theme(
        id: "water",
        tileColors: [
            Color(hex: 0xEAF6FB), Color(hex: 0xA9DAF0), Color(hex: 0x5FAED9),
            Color(hex: 0x2F78B5), Color(hex: 0x1A4683),
        ],
        numberColors: [
            Color(hex: 0x3E6C86), Color(hex: 0x1D4E6E), .white, .white, .white,
        ],
        crackColor: Color(hex: 0x7FA9C2),
        depths: Color(hex: 0x0B3050),
        depthsHighlight: Color(hex: 0x14507C),
        background: [Color(hex: 0x0E3A5C), Color(hex: 0x061A2D)],
        ledge: Color(hex: 0xD9E7EF),
        accent: Color(hex: 0x7FD4FF),
        rock: Color(hex: 0x6B7682)
    )

    static let lava = Theme(
        id: "lava",
        tileColors: [
            Color(hex: 0xFFE8CF), Color(hex: 0xFFB36B), Color(hex: 0xF27A32),
            Color(hex: 0xC9421D), Color(hex: 0x7F1F12),
        ],
        numberColors: [
            Color(hex: 0x8A4B22), Color(hex: 0x6B2A0C), .white, .white, .white,
        ],
        crackColor: Color(hex: 0xC48A5E),
        depths: Color(hex: 0x3A0C06),
        depthsHighlight: Color(hex: 0x8A2A0C),
        background: [Color(hex: 0x3B1208), Color(hex: 0x150503)],
        ledge: Color(hex: 0x5B4A44),
        accent: Color(hex: 0xFFB36B),
        rock: Color(hex: 0x3E3433)
    )
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
