import SwiftUI

/// Colors and metrics for the whole app. Change these to restyle it.
enum Theme {

    /// The ground the whole app sits on.
    static let ground = Color(hex: 0x0C0C0E)

    /// The single primary accent. Used for the play button, the LIVE dot,
    /// the progress meter and the Try again button.
    static let accent = Color(hex: 0xE8833A)

    /// Fallback background tint when there is no artwork to derive one from.
    static let defaultTint = Color(hex: 0x2B3F47)

    /// Playlist name tints. HEAVY is deliberately not the accent hex, so a
    /// playlist tag never reads as an interactive accent.
    static func playlistTint(_ name: String?) -> Color {
        switch (name ?? "").lowercased() {
        case "heavy":  return Color(hex: 0xF0A06A)
        case "medium": return Color(hex: 0x8FB4DE)
        case "light":  return Color(hex: 0xC9C7C2)
        case "fringe": return Color(hex: 0xB98AD9)
        default:       return Color(hex: 0xC9C7C2)
        }
    }

    /// Gradient stops per screen, as alpha and location pairs. The tint is
    /// composited over `ground`, so the top of the screen is the artwork color
    /// and the bottom is the ground.
    static let playerStops:  [(Double, Double)] = [(0.95, 0), (0.58, 0.26), (0.17, 0.46), (0, 0.64), (0, 1)]
    static let historyStops: [(Double, Double)] = [(0.62, 0), (0.20, 0.16), (0, 0.34), (0, 1)]
    static let offlineStops: [(Double, Double)] = [(0.60, 0), (0.18, 0.18), (0, 0.38), (0, 1)]

    /// The mockup gutter.
    static let gutter: CGFloat = 24
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red:   Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue:  Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// The station background: ground with the artwork tint faded over it.
struct StationBackground: View {
    let tint: Color
    let stops: [(Double, Double)]

    var body: some View {
        Theme.ground
            .overlay(
                LinearGradient(
                    stops: stops.map { Gradient.Stop(color: tint.opacity($0.0), location: $0.1) },
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .ignoresSafeArea()
    }
}

/// The vinyl mark used as the artwork and thumbnail placeholder throughout
/// the mockup.
struct VinylMark: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(color, lineWidth: size * (1.3 / 24))
                .frame(width: size * (18.4 / 24), height: size * (18.4 / 24))
            Circle()
                .fill(color)
                .frame(width: size * (5.2 / 24), height: size * (5.2 / 24))
        }
        .frame(width: size, height: size)
    }
}
