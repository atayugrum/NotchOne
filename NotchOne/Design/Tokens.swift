import AppKit
import SwiftUI

/// Spacing scale. Use these instead of literal paddings.
enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
}

/// Corner radii, all drawn with continuous corners.
enum Radius {
    static let s: CGFloat = 8
    static let m: CGFloat = 14
    static let l: CGFloat = 22
    static let xl: CGFloat = 26
}

/// The text size chosen in Settings → Appearance. Observed: a view that uses `Typo` is drawn
/// again when it changes.
@MainActor
@Observable
final class TypeScale {
    static let shared = TypeScale()
    /// Tests measure at the regular size, whatever this Mac's user has chosen.
    var size = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil ? TextSize.stored() : .regular
    var factor: CGFloat { size.scale }
}

/// Type ramp. SF Pro for text, SF Pro Rounded for numbers (timers, levels, percentages).
/// Every text in the notch gets its font here, so all of it follows the chosen text size.
@MainActor
enum Typo {
    static var title: Font { text(13, weight: .semibold) }
    static var body: Font { text(12, weight: .medium) }
    static var caption: Font { text(11) }
    static var captionStrong: Font { text(11, weight: .medium) }
    static var micro: Font { text(10, weight: .medium) }

    static func text(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: scaled(size), weight: weight, design: design)
    }

    static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        text(size, weight: weight, design: .rounded).monospacedDigit()
    }

    static func icon(_ size: CGFloat) -> Font {
        text(size, weight: .semibold)
    }

    /// A length that has to grow with the text in it.
    static func scaled(_ length: CGFloat) -> CGFloat { length * TypeScale.shared.factor }
}

/// The only springs used in the notch, so everything moves alike.
/// The notch moves like the iPhone's Dynamic Island: one spring for the whole shape, with a
/// lively bounce (Apple: 0.3 is noticeable, above 0.4 can feel exaggerated). Tuned in a
/// prototype against the island; design/motion on this Mac.
///
/// With Reduce Motion on (System Settings → Accessibility) nothing bounces: shapes settle
/// quickly and quietly instead.
enum Motion {
    static var isReduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || isReducedForTesting }
    /// `-debugReduceMotion YES`, so it can be tried without changing the Mac's own setting.
    private static let isReducedForTesting: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "debugReduceMotion")
        #else
        false
        #endif
    }()

    static var open: Animation { spring(duration: 0.5, bounce: 0.4) }
    static var close: Animation { spring(duration: 0.38, bounce: 0.3) }
    static var peekIn: Animation { spring(duration: 0.4, bounce: 0.45) }
    static var peekOut: Animation { spring(duration: 0.32, bounce: 0.4) }
    /// The small swell when the pointer rests on the closed notch, before it opens.
    static var swell: Animation { spring(duration: 0.35, bounce: 0.5) }
    /// A press on the closed notch gives a little, like a button.
    static var press: Animation { spring(duration: 0.18, bounce: 0.2) }
    /// Content arriving in an opening shape, a moment after it starts to grow.
    static let contentIn = Animation.spring(duration: 0.3, bounce: 0).delay(0.05)
    /// Content leaving a closing shape: quick, so it's gone as the shape draws in.
    static let contentOut = Animation.easeOut(duration: 0.2)
    static var tab: Animation { isReduced ? still : .spring(response: 0.3, dampingFraction: 0.86) }
    static var hover: Animation { isReduced ? still : .spring(response: 0.25, dampingFraction: 0.7) }
    static let quick = Animation.easeOut(duration: 0.15)

    /// What takes a spring's place with Reduce Motion.
    static let still = Animation.easeOut(duration: 0.18)

    static func spring(response: Double, damping: Double) -> Animation {
        isReduced ? still : .spring(response: response, dampingFraction: damping)
    }

    static func spring(duration: Double, bounce: Double, reduced: Bool = isReduced) -> Animation {
        reduced ? still : .spring(duration: duration, bounce: bounce)
    }
}

/// Fixed colours of the notch surfaces.
enum Palette {
    /// Solid surface used for Classic and for Reduce Transparency.
    static let solid = Color(white: 0.07)
    /// The frosted surface laid over the glass when the Glass slider asks for less glass.
    static let frost = Color(white: 0.13)
    static let control = Color.white.opacity(0.1)
    /// Quieter text, and what's hidden or switched off: `.secondary` and `.tertiary` are made for a plain dark
    /// window and are hard to read on the coloured glass.
    static let dim = Color.white.opacity(AppearanceLogic.dimText)
    static let faint = Color.white.opacity(AppearanceLogic.faintText)
    static let prompt = Color.white.opacity(AppearanceLogic.promptText)
    static let track = Color.white.opacity(0.18)
}
