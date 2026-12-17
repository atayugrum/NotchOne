import Foundation

/// How the notch is coloured: each tab its own colour, or one colour for all of them.
enum TintMode: String, CaseIterable, Identifiable, Sendable {
    case byTab
    case single

    var id: String { rawValue }
    var title: String {
        self == .byTab ? String(localized: "Per tab") : String(localized: "One colour")
    }
}

/// The colour you pick for the notch (Settings → Appearance), saved as "#RRGGBB".
enum NotchTint {
    /// The swatches in Settings: bright enough to read on dark glass, from cool to warm,
    /// ending in graphite.
    static let presets = [
        "#6E6AF0", "#3B82F6", "#14B8A6", "#22C55E", "#EAB308",
        "#F97316", "#EF4444", "#EC4899", "#A855F7", "#6B7079",
    ]

    /// The colour washed over the glass.
    /// - One colour: that colour, or the album's while music plays (with album tint on).
    /// - Per tab: each tab's own; Now Playing takes the album's while music plays. In Settings
    ///   and the tour, the tab's colour too, so the choice shows; closed or compact, the album's
    ///   or graphite (with album tint on), else none.
    static func glassColour<C>(
        chosen: C?, album: C?, tab: C, showsTab: Bool, isNowPlaying: Bool,
        isPicking: Bool, albumTint: Bool, graphite: C
    ) -> C? {
        if let chosen { return album ?? chosen }
        if showsTab, !isPicking { return isNowPlaying ? album ?? tab : tab }
        if isPicking { return album ?? tab }
        guard albumTint else { return nil }
        return album ?? graphite
    }

    /// The colour for every tab, or nil when each tab keeps its own (or the saved value is broken).
    static func single(mode: TintMode, hex: String) -> AccentColor? {
        mode == .single ? parse(hex) : nil
    }

    static func parse(_ hex: String) -> AccentColor? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        return AccentColor(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    static func hex(_ colour: AccentColor) -> String {
        let byte = { (component: Double) in Int((min(1, max(0, component)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(colour.red), byte(colour.green), byte(colour.blue))
    }

    /// A colour of any hue for the custom slider, as saturated and bright as the presets.
    /// Plain HSB maths in sRGB, so the slider and the saved colour agree exactly.
    static func colour(hue: Double, saturation: Double = 0.72, brightness: Double = 0.92) -> AccentColor {
        let h = (hue - hue.rounded(.down)) * 6
        let chroma = brightness * saturation
        let x = chroma * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double) = switch Int(h) {
        case 0: (chroma, x, 0)
        case 1: (x, chroma, 0)
        case 2: (0, chroma, x)
        case 3: (0, x, chroma)
        case 4: (x, 0, chroma)
        default: (chroma, 0, x)
        }
        let m = brightness - chroma
        return AccentColor(red: r + m, green: g + m, blue: b + m)
    }

    static func hue(of colour: AccentColor) -> Double {
        let top = max(colour.red, colour.green, colour.blue)
        let delta = top - min(colour.red, colour.green, colour.blue)
        guard delta > 0 else { return 0 }
        let sector: Double
        if top == colour.red {
            sector = ((colour.green - colour.blue) / delta).truncatingRemainder(dividingBy: 6)
        } else if top == colour.green {
            sector = (colour.blue - colour.red) / delta + 2
        } else {
            sector = (colour.red - colour.green) / delta + 4
        }
        let hue = sector / 6
        return hue < 0 ? hue + 1 : hue
    }
}
