import AVKit
import SwiftUI

/// The real `AVRoutePickerView`, not a drawing of one. Only the system view
/// shows the active route state and opens the system route picker, and a
/// lookalike button cannot do either.
struct AirPlayRouteButton: UIViewRepresentable {

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor(white: 1.0, alpha: 0.72)
        view.activeTintColor = UIColor(Theme.accent)
        view.prioritizesVideoDevices = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

/// The spinning arc shown inside the play button while the stream connects.
struct ConnectingArc: View {
    var size: CGFloat
    @State private var spinning = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.ground.opacity(0.3), lineWidth: size * (2.4 / 28))
            Circle()
                .trim(from: 0, to: 0.26)
                .stroke(
                    Theme.ground,
                    style: StrokeStyle(lineWidth: size * (2.4 / 28), lineCap: .round)
                )
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(
                    .linear(duration: 0.9).repeatForever(autoreverses: false),
                    value: spinning
                )
        }
        .frame(width: size * (16.8 / 28), height: size * (16.8 / 28))
        .onAppear { spinning = true }
        .accessibilityHidden(true)
    }
}

/// A square artwork thumbnail that falls back to the vinyl mark, used by the
/// history rows and the up next strip.
struct ArtworkThumbnail: View {
    let url: URL?
    let side: CGFloat
    let corner: CGFloat
    let glyph: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(Color.white.opacity(0.09))
            .frame(width: side, height: side)
            .overlay {
                if let url {
                    AsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                        } else {
                            VinylMark(size: glyph, color: Color.white.opacity(0.34))
                        }
                    }
                } else {
                    VinylMark(size: glyph, color: Color.white.opacity(0.34))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}
