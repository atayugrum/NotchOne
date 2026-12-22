import SwiftUI

/// Background of the open notch: glass right up to the hardware notch, which sits on it as
/// it is. Black around the notch was tried as a fade and read as a blur, and the screen's
/// black never quite matches the notch's.
///
/// With Reduce Transparency or the Classic style it is a solid surface instead.
struct GlassPanel<S: Shape>: View {
    let shape: S
    let style: NotchStyle
    /// 0...1, see `AppearanceLogic.glass(strength:)`.
    let strength: Double
    /// Light colour wash over the glass (album colour), or nil.
    let accent: Color?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.self) private var environment

    var body: some View {
        ZStack {
            if style == .classic {
                shape.fill(.black)
            } else if reduceTransparency {
                shape.fill(Palette.solid)
                accentWash(1, isSolid: true)
            } else {
                let look = AppearanceLogic.glass(strength: strength)
                Color.clear
                    .notchGlass(darkness: look.darkness, in: shape)
                // Less glass: a frosted surface over it, so the slider goes from frosted to
                // clear rather than from dark to light.
                shape.fill(Palette.frost.opacity(look.frost))
                accentWash(look.wash)
            }
        }
    }

    /// `amount` scales the wash: 1 as designed, less for more glass.
    @ViewBuilder
    private func accentWash(_ amount: Double, isSolid: Bool = false) -> some View {
        if let accent {
            let top = 0.22 * amount, bottom = 0.44 * amount
            let colour = AccentColor(accent.resolve(in: environment))
            shape.fill(gradient(accent.opacity(top), accent.opacity(bottom)))
            // Keeps the text readable, on a light colour most of all.
            // The solid surface is dark already, whatever the desktop.
            shape.fill(gradient(
                .black.opacity(isSolid ? 0.14 : AppearanceLogic.shade(accent: colour, wash: top, strength: strength)),
                .black.opacity(isSolid ? 0.14 : AppearanceLogic.shade(accent: colour, wash: bottom, strength: strength))
            ))
        }
    }

    private func gradient(_ top: Color, _ bottom: Color) -> LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }
}

extension AccentColor {
    init(_ colour: Color.Resolved) {
        self.init(red: Double(colour.red), green: Double(colour.green), blue: Double(colour.blue))
    }
}

extension View {
    /// A blur of what's behind the window. Liquid Glass (macOS 26) was tried and dropped: its
    /// lensing draws a bright band along the inside of the edge, which read as a frame.
    func notchGlass<S: Shape>(darkness: Double, in shape: S) -> some View {
        background {
            BehindWindowBlur()
                .overlay(Color.black.opacity(darkness))
                .clipShape(shape)
        }
    }
}

private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
