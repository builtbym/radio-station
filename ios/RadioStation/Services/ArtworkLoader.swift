import SwiftUI
import UIKit

/// Loads station artwork and derives the background tint from it.
///
/// Two things matter here. First, a failed image must fall through to the
/// typographic layout rather than leaving an empty frame on screen, so the
/// phase distinguishes `failed` from `loading`. Second, the derived tint is
/// clamped in saturation and brightness: an unclamped dominant color from a
/// pale album cover would put white text on a light background.
@MainActor
final class ArtworkLoader: ObservableObject {

    enum Phase {
        case none
        case loading
        case loaded
        case failed

        var wantsArtworkLayout: Bool {
            self == .loading || self == .loaded
        }
    }

    @Published private(set) var phase: Phase = .none
    @Published private(set) var image: UIImage?
    @Published private(set) var tint: Color = Theme.defaultTint

    private var loadedKey: String?
    private var cache: [String: (UIImage, Color)] = [:]
    private let maxCache = 24

    /// Loads `url`, doing nothing if it is already the loaded artwork.
    func load(_ url: URL?) async {
        guard let url else {
            loadedKey = nil
            image = nil
            tint = Theme.defaultTint
            phase = .none
            return
        }

        let key = url.absoluteString
        if key == loadedKey, phase == .loaded { return }

        if let hit = cache[key] {
            loadedKey = key
            image = hit.0
            tint = hit.1
            phase = .loaded
            return
        }

        loadedKey = key
        image = nil
        phase = .loading

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)

            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }

            guard let decoded = UIImage(data: data) else {
                throw URLError(.cannotDecodeContentData)
            }

            // The key may have changed while this request was in flight.
            guard key == loadedKey else { return }

            let derived = await Self.tintColor(from: decoded)
            cache[key] = (decoded, derived)
            if cache.count > maxCache { cache.removeAll() }

            image = decoded
            tint = derived
            phase = .loaded
        } catch {
            guard key == loadedKey else { return }
            // Fall through to the typographic layout. Never show an empty frame.
            image = nil
            tint = Theme.defaultTint
            phase = .failed
        }
    }

    /// Averages the image down and then clamps the result so white text is
    /// always readable over it.
    private static func tintColor(from image: UIImage) async -> Color {
        await Task.detached(priority: .userInitiated) { () -> Color in
            guard let cg = image.cgImage else { return Theme.defaultTint }

            let side = 16
            var pixels = [UInt8](repeating: 0, count: side * side * 4)
            let space = CGColorSpaceCreateDeviceRGB()
            let info = CGImageAlphaInfo.premultipliedLast.rawValue

            guard let ctx = CGContext(
                data: &pixels,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: space,
                bitmapInfo: info
            ) else { return Theme.defaultTint }

            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))

            var rSum = 0.0, gSum = 0.0, bSum = 0.0
            let count = Double(side * side)
            for i in stride(from: 0, to: pixels.count, by: 4) {
                rSum += Double(pixels[i])
                gSum += Double(pixels[i + 1])
                bSum += Double(pixels[i + 2])
            }

            let base = UIColor(
                red:   CGFloat(rSum / count / 255.0),
                green: CGFloat(gSum / count / 255.0),
                blue:  CGFloat(bSum / count / 255.0),
                alpha: 1
            )

            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard base.getHue(&h, saturation: &s, brightness: &b, alpha: &a) else {
                return Theme.defaultTint
            }

            // Keep some color, but never enough brightness to threaten the
            // contrast of white text sitting on top of it.
            let clampedS = min(max(s, 0.18), 0.55)
            let clampedB = min(max(b, 0.10), 0.36)

            return Color(UIColor(hue: h, saturation: clampedS, brightness: clampedB, alpha: 1))
        }.value
    }
}
