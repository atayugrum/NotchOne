import AppKit
import SwiftUI

/// Pasha's pictures bundled with the app.
@MainActor
enum PetArt {
    private static var cache: [String: NSImage] = [:]

    static func image(_ name: String) -> NSImage? {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        cache[name] = image
        return image
    }
}

/// Pasha's garden behind his tab: day or night by the clock, darkened where the notch's
/// own controls sit so they stay readable. Nothing when the app has no garden picture.
struct PashaGarden: View {
    let activity: ActivityState

    var body: some View {
        TimelineView(.everyMinute) { context in
            let hour = Calendar.current.component(.hour, from: context.date)
            let night = hour >= 20 || hour < 7
            let sky = activity.pashaSky
            let name = switch sky {
            case .rain: "pet-garden-rain"
            case .snow: "pet-garden-snow"
            case .fair: night ? "pet-garden-night" : "pet-garden-day"
            }
            if let image = PetArt.image(name) ?? PetArt.image("pet-garden-day") {
                // Color.clear takes exactly the notch's size; the picture fills it from there and
                // never asks for room of its own (which would push the tab's content aside).
                Color.clear
                    .overlay(alignment: .bottom) {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black.opacity(0.15), location: 0.28),
                                .init(color: .black.opacity(0), location: 0.6),
                                .init(color: .black.opacity(0.45), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    // Snow is bright: darker, so the white buttons on it stay readable.
                    .overlay { if sky == .snow { Color.black.opacity(0.32) } }
                    .overlay {
                        if sky != .fair { Precipitation(snow: sky == .snow) }
                    }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Rain or snow falling over the garden, while his tab is open.
private struct Precipitation: View {
    let snow: Bool

    var body: some View {
        // With Reduce Motion it hangs in the air.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: Motion.isReduced)) { context in
            Canvas { canvas, size in
                let time = context.date.timeIntervalSinceReferenceDate
                let count = snow ? 55 : 80
                for index in 0..<count {
                    let seed = Double(index) * 12.9898
                    let r1 = fraction(sin(seed) * 43_758.5453)
                    let r2 = fraction(sin(seed * 2.17) * 24_634.6345)
                    let r3 = fraction(sin(seed * 3.31) * 12_345.6789)
                    let speed = snow ? 16 + r2 * 16 : 280 + r2 * 140
                    let span = Double(size.height) + 20
                    let y = (time * speed + r3 * span).truncatingRemainder(dividingBy: span) - 10
                    var x = r1 * Double(size.width)
                    if snow {
                        x += sin(time * 1.1 + seed) * 8
                        let radius = 1 + r3 * 1.6
                        canvas.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.85)))
                    } else {
                        var drop = Path()
                        drop.move(to: CGPoint(x: x, y: y))
                        drop.addLine(to: CGPoint(x: x - 2.5, y: y + 9))
                        canvas.stroke(drop, with: .color(.white.opacity(0.35)), lineWidth: 1)
                    }
                }
            }
        }
    }

    private func fraction(_ value: Double) -> Double {
        value - value.rounded(.down)
    }
}
