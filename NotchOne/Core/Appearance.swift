import CoreGraphics
import Foundation

/// Look of the open notch.
enum NotchStyle: String, CaseIterable, Identifiable, Sendable {
    /// Black neck that fades into a Liquid Glass body.
    case glass
    /// Solid black, like v1.
    case classic

    var id: String { rawValue }
    var title: String { self == .glass ? String(localized: "Glass") : String(localized: "Classic black") }
}

/// Outline used on displays without a hardware notch. A real notch always uses `.notch`.
enum NotchOutline: String, CaseIterable, Identifiable, Sendable {
    case notch
    case pill

    var id: String { rawValue }
    var title: String { self == .notch ? String(localized: "Notch") : String(localized: "Pill") }
}

/// Size of the open notch.
enum PanelSize: String, CaseIterable, Identifiable, Sendable {
    case compact
    case regular
    case large

    var id: String { rawValue }
    var title: String {
        switch self {
        case .compact: String(localized: "Compact")
        case .regular: String(localized: "Regular")
        case .large: String(localized: "Large")
        }
    }

    var openSize: CGSize {
        switch self {
        case .compact: CGSize(width: 580, height: 190)
        case .regular: CGSize(width: 640, height: 204)
        case .large: CGSize(width: 720, height: 224)
        }
    }
}

/// How large the notch's text is. The open notch grows by as much, so it holds what it did.
enum TextSize: String, CaseIterable, Identifiable, Sendable {
    case regular
    case large

    var id: String { rawValue }
    var title: String {
        switch self {
        case .regular: String(localized: "Regular")
        case .large: String(localized: "Large")
        }
    }

    var scale: CGFloat {
        switch self {
        case .regular: 1
        case .large: 1.15
        }
    }

    static func stored(in defaults: UserDefaults = .standard) -> TextSize {
        defaults.value(forKey: SettingsKey.textSize, default: SettingsDefault.textSize)
    }
}

/// The open notch's glass at one point of the Glass slider.
struct GlassLook: Equatable, Sendable {
    /// Opacity of the black tint over the glass.
    var darkness: Double
    /// Opacity of the frosted surface over the glass: 0 is plain glass.
    var frost: Double
    /// How strongly the tab or album colour is washed over the glass: 1 as always, less
    /// for more glass, so what's behind shows through.
    var wash: Double = 1
}

/// Pure rules behind the appearance settings, kept out of views so they can be tested.
enum AppearanceLogic {
    /// How much glass the open notch is (Settings → Appearance → Glass): 0 is a frosted,
    /// almost solid surface, 1 the clearest glass that still keeps white text readable.
    /// The default (0.6) looks as it always has: plain glass with about 40% dark tint.
    static func glass(strength: Double) -> GlassLook {
        let s = min(1, max(0, strength))
        let pivot = 0.6
        let base = 0.42
        if s <= pivot {
            // Less glass: a frosted layer comes in over the glass; the tint stays put.
            let frost = 0.9 * pow((pivot - s) / pivot, 0.8)
            return GlassLook(darkness: base, frost: frost)
        }
        // More glass: the tint lightens so more of what's behind shows through. (Liquid
        // Glass's clear variant looked darker over a bright desktop, so it isn't used.)
        let t = (s - pivot) / (1 - pivot)
        // The colour fades only a little: at 1 - 0.6t a chosen colour all but vanished.
        return GlassLook(darkness: base - 0.22 * t, frost: 0, wash: 1 - 0.3 * t)
    }

    /// How opaque the notch's quieter text is (readable on the glass and its cards), and
    /// what's hidden or switched off.
    static let dimText = 0.84, faintText = 0.5
    /// The hint in an empty text field, as macOS 26 draws it.
    static let promptText = 0.58
    /// What the blur makes of a white desktop, the hardest one to read on (measured).
    static let brightestBlur = 0.645

    /// The glass over a white desktop, `accent` washed over it at `wash` and a card on top.
    static func brightest(_ look: GlassLook, accent: AccentColor, wash: Double, shade: Double) -> AccentColor {
        AccentColor.white(brightestBlur)
            .under(.white(0), opacity: look.darkness)
            .under(.white(0.13), opacity: look.frost)
            .under(accent, opacity: wash)
            .under(.white(0), opacity: shade)
            .under(.white(1), opacity: 0.055)
    }

    /// The quieter text on `background`.
    static func dimContrast(on background: AccentColor) -> Double {
        AccentColor.contrast(background.under(.white(1), opacity: dimText), background)
    }

    /// How much black goes over the wash of `accent` so that small text stays readable whatever
    /// the desktop: a light colour (yellow, green) needs more than a dark one. Clearer glass
    /// than the default is asked for, so it settles for less contrast.
    static func shade(accent: AccentColor, wash: Double, strength: Double) -> Double {
        let look = glass(strength: strength)
        let clearer = min(1, max(0, (strength - 0.6) / 0.4))
        let wanted = 4.5 - 1.5 * clearer
        return stride(from: 0.14 * look.wash, through: 0.6, by: 0.02).first {
            dimContrast(on: brightest(look, accent: accent, wash: wash, shade: $0)) >= wanted
        } ?? 0.6
    }

    /// Black rather than white text on a light `colour` (the yellow tab's own button).
    static func wantsDarkText(on colour: AccentColor) -> Bool {
        AccentColor.contrast(.white(1), colour) < 2.6
    }

    /// Real notches can't be drawn as a pill: the camera cutout would show.
    static func outline(setting: NotchOutline, hasHardwareNotch: Bool) -> NotchOutline {
        hasHardwareNotch ? .notch : setting
    }

    /// Visible tabs in the saved order. Unknown names are dropped, tabs missing from the
    /// saved order are appended (so new tabs show up; Home goes first), and at least one
    /// tab stays visible.
    static func tabs(order: String, hidden: String, unavailable: Set<NotchTab> = unavailableTabs) -> [NotchTab] {
        var result: [NotchTab] = []
        for name in order.split(separator: ",") {
            if let tab = NotchTab(rawValue: String(name)), !result.contains(tab) {
                result.append(tab)
            }
        }
        let firstSaved = result.first
        if !result.isEmpty, !result.contains(.home) { result.insert(.home, at: 0) }
        result += NotchTab.allCases.filter { !result.contains($0) }
        result.removeAll(where: unavailable.contains)

        // Search is a button now, not a tab you can hide; ⌃⌥K must always find it.
        let hiddenSet = Set(hidden.split(separator: ",").compactMap { NotchTab(rawValue: String($0)) }).subtracting([.search])
        let visible = result.filter { !hiddenSet.contains($0) }
        // At least one tab stays in the tab bar.
        guard !visible.contains(where: \.inTabBar) else { return visible }
        let keep = [firstSaved, result.first(where: \.inTabBar)].compactMap { $0 }.first { $0.inTabBar } ?? .home
        return result.filter { $0 == keep || $0 == .search }
    }

    /// Tabs this Mac can't use: Translate before macOS 15, Displays with no monitor to
    /// control, Pasha's while he's turned off.
    static var unavailableTabs: Set<NotchTab> {
        var tabs: Set<NotchTab> = Translator.isSupported ? [] : [.translate]
        if !showsPasha(.standard) { tabs.insert(.pasha) }
        if !showsDisplays(controlEnabled: DisplayControl.isEnabled, hasExternalDisplay: DisplayControl.hasExternalDisplay) {
            tabs.insert(.displays)
        }
        return tabs
    }

    /// Pasha's tab shows while Pasha is turned on.
    static func showsPasha(_ defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: SettingsKey.petEnabled, default: SettingsDefault.petEnabled)
    }

    /// The Displays tab shows once monitor control is on, or while a monitor is plugged in
    /// (then it offers to turn control on), so nobody has to find it in Settings.
    static func showsDisplays(controlEnabled: Bool, hasExternalDisplay: Bool) -> Bool {
        controlEnabled || hasExternalDisplay
    }

    /// All tabs in the saved order, hidden ones included (for the Settings list).
    static func allTabs(order: String) -> [NotchTab] {
        tabs(order: order, hidden: "")
    }

    /// The hidden list without `tab`, so it shows in the tab bar.
    static func showing(_ tab: NotchTab, hidden: String) -> String {
        hidden.split(separator: ",").filter { $0 != Substring(tab.rawValue) }.joined(separator: ",")
    }

    /// The saved order after the tabs on screen were rearranged into `visible`: a tab that
    /// isn't available now (Pasha while he's off, Displays without a monitor) keeps its place
    /// instead of dropping to the end.
    static func order(saved: String, rearranged visible: [NotchTab]) -> String {
        let full = tabs(order: saved, hidden: "", unavailable: [])
        var next = visible.makeIterator()
        let shown = Set(visible)
        return encode(full.map { shown.contains($0) ? next.next() ?? $0 : $0 })
    }

    static func encode(_ tabs: [NotchTab]) -> String {
        tabs.map(\.rawValue).joined(separator: ",")
    }

    /// Moves `tab` one place up (-1) or down (+1) in `order`.
    static func move(_ tab: NotchTab, by offset: Int, in order: [NotchTab]) -> [NotchTab] {
        guard let index = order.firstIndex(of: tab) else { return order }
        let target = index + offset
        guard order.indices.contains(target) else { return order }
        var copy = order
        copy.swapAt(index, target)
        return copy
    }
}
