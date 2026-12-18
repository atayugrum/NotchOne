import CoreGraphics
import Foundation

/// The black that pours out of the hardware notch over the glass: fully black around the
/// notch, then easing out to the left and right (far) and downward (short), with no edge
/// anywhere, so the notch melts into the panel.
enum NeckShade {
    /// How far down below the notch the black reaches.
    static let reachDown: CGFloat = 36
    /// How much of each side, beside the notch, the black reaches across.
    static let reachAcross: CGFloat = 0.95

    /// 0...1 darkness at `(x, y)` (points from the top-left of a panel `width` wide).
    static func alpha(x: CGFloat, y: CGFloat, width: CGFloat, notchWidth: CGFloat, notchHeight: CGFloat) -> CGFloat {
        let notch = min(max(notchWidth, 0), width)
        let left = (width - notch) / 2
        let right = left + notch
        let across = max(left * reachAcross, 1)
        let dx = max(0, left - x, x - right) / across
        let dy = max(0, y - notchHeight) / reachDown
        let u = min(1, (dx * dx + dy * dy).squareRoot())
        // Smoothstep down to nothing: no visible start or end of the fade.
        return (1 - u) * (1 - u) * (1 + 2 * u)
    }

    nonisolated(unsafe) private static var cache: [String: CGImage] = [:]

    /// Black with the darkness above as its alpha, one pixel per point (it's all gradient),
    /// slightly dithered so the dark fade doesn't band.
    static func image(width: CGFloat, notchWidth: CGFloat, notchHeight: CGFloat) -> CGImage? {
        let w = Int(width.rounded()), h = Int((notchHeight + reachDown).rounded())
        guard w > 0, h > 0, notchWidth > 0 else { return nil }
        let key = "\(w)-\(h)-\(Int(notchWidth.rounded()))"
        if let cached = cache[key] { return cached }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        var seed: UInt32 = 0x9E37_79B9
        for row in 0..<h {
            for col in 0..<w {
                let a = alpha(x: CGFloat(col) + 0.5, y: CGFloat(row) + 0.5, width: width,
                              notchWidth: notchWidth, notchHeight: notchHeight)
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = (CGFloat(seed >> 8) / CGFloat(1 << 24)) - 0.5
                pixels[(row * w + col) * 4 + 3] = UInt8(min(255, max(0, (a * 255 + noise).rounded())))
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        if cache.count > 8 { cache.removeAll() }
        cache[key] = image
        return image
    }
}
