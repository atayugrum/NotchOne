import SwiftUI

/// Background of the open notch: glass, black where the notch is, fading out to the sides
/// and just below it, so the panel looks like it pours out of the notch.
///
/// With Reduce Transparency or the Classic style it is a solid surface instead.
struct GlassPanel<S: Shape>: View {
    let shape: S
    let style: NotchStyle
    /// 0...1, see `AppearanceLogic.glass(strength:)`.
    let strength: Double
    /// Height of the hardware notch. 0 for none.
    let neckHeight: CGFloat
    /// Width of the hardware notch: the black is full there and fades out to each side.
    var neckWidth: CGFloat = 0
    /// Light colour wash over the glass (album colour), or nil.
    let accent: Color?

    /// How far the neck fades into the glass.
    static var neckFade: CGFloat { 18 }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { proxy in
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
                if style == .glass, neckHeight > 0 {
                    neck(in: proxy.size)
                }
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

    /// The black pouring out of the notch (see `NeckShade`); a plain fade down if the
    /// notch's width isn't known.
    @ViewBuilder
    private func neck(in size: CGSize) -> some View {
        if neckWidth > 0, let image = NeckShade.image(width: size.width, notchWidth: neckWidth, notchHeight: neckHeight) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: size.width, height: neckHeight + NeckShade.reachDown)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipShape(shape)
        } else {
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: min(1, neckHeight / max(size.height, 1))),
                    .init(color: .black.opacity(0), location: min(1, (neckHeight + Self.neckFade) / max(size.height, 1))),
                ],
                startPoint: .top,
                endPoint: .bottom
            ))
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
