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

    var body: some View {
        ZStack {
            if style == .classic {
                shape.fill(.black)
            } else if reduceTransparency {
                shape.fill(Palette.solid)
                accentWash(1)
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
    private func accentWash(_ amount: Double) -> some View {
        if let accent {
            shape.fill(
                LinearGradient(
                    colors: [accent.opacity(0.22 * amount), accent.opacity(0.44 * amount)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            // Keeps white text readable on a light album colour.
            shape.fill(.black.opacity(0.14 * amount))
        }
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
