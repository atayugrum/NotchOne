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

/// Type ramp. SF Pro for text, SF Pro Rounded for numbers (timers, levels, percentages).
enum Typo {
    static let title = Font.system(size: 13, weight: .semibold)
    static let body = Font.system(size: 12, weight: .medium)
    static let caption = Font.system(size: 11)
    static let captionStrong = Font.system(size: 11, weight: .medium)
    static let micro = Font.system(size: 10, weight: .medium)


    static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    static func icon(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold)
    }
}

/// The only springs used in the notch, so everything moves alike.
/// The notch moves like the iPhone's Dynamic Island: one spring for the whole shape, with a
/// lively bounce (Apple: 0.3 is noticeable, above 0.4 can feel exaggerated). Tuned in a
/// prototype against the island; design/motion on this Mac.
enum Motion {
    static let open = Animation.spring(duration: 0.5, bounce: 0.4)
    static let close = Animation.spring(duration: 0.38, bounce: 0.3)
    static let peekIn = Animation.spring(duration: 0.4, bounce: 0.45)
    static let peekOut = Animation.spring(duration: 0.32, bounce: 0.4)
    /// The small swell when the pointer rests on the closed notch, before it opens.
    static let swell = Animation.spring(duration: 0.35, bounce: 0.5)
    /// A press on the closed notch gives a little, like a button.
    static let press = Animation.spring(duration: 0.18, bounce: 0.2)
    /// Content arriving in an opening shape, a moment after it starts to grow.
    static let contentIn = Animation.spring(duration: 0.3, bounce: 0).delay(0.05)
    /// Content leaving a closing shape: quick, so it's gone as the shape draws in.
    static let contentOut = Animation.easeOut(duration: 0.2)
    static let tab = Animation.spring(response: 0.3, dampingFraction: 0.86)
    static let hover = Animation.spring(response: 0.25, dampingFraction: 0.7)
    static let quick = Animation.easeOut(duration: 0.15)
}

/// Fixed colours of the notch surfaces.
enum Palette {
    /// Solid surface used for Classic and for Reduce Transparency.
    static let solid = Color(white: 0.07)
    /// The frosted surface laid over the glass when the Glass slider asks for less glass.
    static let frost = Color(white: 0.13)
    static let control = Color.white.opacity(0.1)
    static let track = Color.white.opacity(0.18)
}
