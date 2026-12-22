import AppKit
import SwiftUI

/// Colour taken from album artwork, tuned so it reads clearly on dark glass.
struct AccentColor: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// WCAG relative luminance: 0 black, 1 white.
    var luminance: Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? max(0, v) / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// `other` laid over this one at `opacity`.
    func under(_ other: AccentColor, opacity: Double) -> AccentColor {
        AccentColor(
            red: red + (other.red - red) * opacity,
            green: green + (other.green - green) * opacity,
            blue: blue + (other.blue - blue) * opacity
        )
    }

    /// WCAG contrast between two colours, 1 to 21.
    static func contrast(_ a: AccentColor, _ b: AccentColor) -> Double {
        let (x, y) = (a.luminance + 0.05, b.luminance + 0.05)
        return max(x, y) / min(x, y)
    }

    static func white(_ amount: Double) -> AccentColor { AccentColor(red: amount, green: amount, blue: amount) }

    /// Neutral graphite, used when there's no artwork or it has no real colour.
    static let graphite = AccentColor(red: 0.42, green: 0.44, blue: 0.48)

    /// Artwork colour → tint. Greys become graphite; everything else gets enough saturation
    /// to read as the album's colour and a brightness that's strong without hurting the text.
    static func tint(fromAverage average: AccentColor) -> AccentColor {
        let ns = NSColor(srgbRed: average.red, green: average.green, blue: average.blue, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        ns.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        guard saturation >= 0.12, brightness >= 0.08 else { return .graphite }

        let tuned = NSColor(
            hue: hue,
            saturation: min(0.95, max(0.6, saturation)),
            brightness: min(0.9, max(0.7, brightness)),
            alpha: 1
        ).usingColorSpace(.sRGB) ?? ns
        return AccentColor(red: tuned.redComponent, green: tuned.greenComponent, blue: tuned.blueComponent)
    }
}

/// Finds the colour an album cover is known for: the most vivid hue that covers a good part of
/// it, rather than the average, which turns most covers into brown or grey.
enum DominantColor {
    private static let hueBuckets = 24
    /// Below this share of vivid pixels the cover counts as having no real colour.
    private static let minimumVividShare = 0.03

    /// `pixels` are sRGB colours from a small copy of the cover.
    static func dominant(in pixels: [AccentColor]) -> AccentColor? {
        palette(in: pixels, limit: 1).first
    }

    /// The cover's vivid colours, the biggest first: up to `limit` hues at least 30° apart,
    /// each covering a fair part of the cover, so a two-tone cover gives two colours and not
    /// two shades of one.
    static func palette(in pixels: [AccentColor], limit: Int) -> [AccentColor] {
        guard !pixels.isEmpty, limit > 0 else { return [] }
        let (weights, sums) = buckets(pixels)
        let total = Double(pixels.count)
        guard let first = weights.indices.max(by: { weights[$0] < weights[$1] }),
              weights[first] / total >= minimumVividShare
        else { return [] }
        var chosen: [Int] = []
        // The others need a small share of the cover and of the biggest colour.
        let extraShare = max(minimumExtraShare, weights[first] / total * extraShareOfFirst)
        for bucket in weights.indices.sorted(by: { weights[$0] > weights[$1] }) {
            guard chosen.count < limit else { break }
            guard weights[bucket] / total >= (chosen.isEmpty ? minimumVividShare : extraShare) else { break }
            let apart = chosen.allSatisfy { other in
                let distance = abs(bucket - other)
                return min(distance, hueBuckets - distance) >= minimumBucketsApart
            }
            if apart { chosen.append(bucket) }
        }
        return chosen.map { bucket in
            let sum = sums[bucket], weight = weights[bucket]
            return AccentColor(red: sum.red / weight, green: sum.green / weight, blue: sum.blue / weight)
        }
    }

    /// Below this share a second colour is a speck, not part of the cover.
    private static let minimumExtraShare = 0.004
    private static let extraShareOfFirst = 0.02
    /// 2 buckets of 15° each: 30°.
    private static let minimumBucketsApart = 2

    /// `colours` in hue order, starting after the widest gap between them, so running
    /// across them goes smoothly round the colour wheel instead of jumping back.
    static func inHueOrder(_ colours: [AccentColor]) -> [AccentColor] {
        guard colours.count > 2 else { return colours }
        let hues = colours.map { colour in
            hue(of: colour, top: max(colour.red, colour.green, colour.blue), low: min(colour.red, colour.green, colour.blue))
        }
        let order = colours.indices.sorted { hues[$0] < hues[$1] }
        let gaps = order.indices.map { index -> Double in
            let next = hues[order[(index + 1) % order.count]]
            let gap = next - hues[order[index]]
            return gap < 0 ? gap + 1 : gap
        }
        guard let widest = gaps.indices.max(by: { gaps[$0] < gaps[$1] }) else { return colours }
        return (1...order.count).map { colours[order[(widest + $0) % order.count]] }
    }

    private static func buckets(_ pixels: [AccentColor]) -> ([Double], [AccentColor]) {
        var weights = [Double](repeating: 0, count: hueBuckets)
        var sums = [AccentColor](repeating: AccentColor(red: 0, green: 0, blue: 0), count: hueBuckets)
        for pixel in pixels {
            let top = max(pixel.red, pixel.green, pixel.blue)
            let low = min(pixel.red, pixel.green, pixel.blue)
            let saturation = top > 0 ? (top - low) / top : 0
            guard saturation > 0.2, top > 0.15 else { continue }
            let weight = saturation * saturation * top
            let bucket = min(Int(hue(of: pixel, top: top, low: low) * Double(hueBuckets)), hueBuckets - 1)
            weights[bucket] += weight
            sums[bucket].red += pixel.red * weight
            sums[bucket].green += pixel.green * weight
            sums[bucket].blue += pixel.blue * weight
        }
        return (weights, sums)
    }

    private static func hue(of pixel: AccentColor, top: Double, low: Double) -> Double {
        let range = top - low
        guard range > 0 else { return 0 }
        let sixth: Double = if top == pixel.red {
            (pixel.green - pixel.blue) / range
        } else if top == pixel.green {
            (pixel.blue - pixel.red) / range + 2
        } else {
            (pixel.red - pixel.green) / range + 4
        }
        return (sixth / 6 + 1).truncatingRemainder(dividingBy: 1)
    }
}

/// The album colour of an image. Runs once per track change.
enum ArtworkColor {
    private static let sampleSize = 32

    static func accent(for image: NSImage?) -> AccentColor? {
        guard let pixels = pixels(of: image) else { return nil }
        guard let dominant = DominantColor.dominant(in: pixels) else { return .graphite }
        return AccentColor.tint(fromAverage: dominant)
    }

    /// The cover's colours for the sound bars, tuned like the accent and in hue order;
    /// empty without colour.
    static func palette(for image: NSImage?, limit: Int = 4) -> [AccentColor] {
        guard let pixels = pixels(of: image) else { return [] }
        return DominantColor.inHueOrder(DominantColor.palette(in: pixels, limit: limit).map(AccentColor.tint(fromAverage:)))
    }

    private static func pixels(of image: NSImage?) -> [AccentColor]? {
        guard let image,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: sampleSize, height: sampleSize, bitsPerComponent: 8, bytesPerRow: sampleSize * 4,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))
        guard let data = context.data else { return nil }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        return (0..<sampleSize * sampleSize).map { index in
            AccentColor(
                red: Double(bytes[index * 4]) / 255,
                green: Double(bytes[index * 4 + 1]) / 255,
                blue: Double(bytes[index * 4 + 2]) / 255
            )
        }
    }
}
