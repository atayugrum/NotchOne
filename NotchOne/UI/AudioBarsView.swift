import AppKit
import SwiftUI

/// Equalizer bars driven by Core Animation, so the render server animates them and the
/// app itself stays idle. (A SwiftUI timeline cost ~10–20% CPU; a symbol effect ~7%.)
struct AudioBarsView: NSViewRepresentable {
    let isPlaying: Bool
    /// The album colour; white without one.
    var tint: NSColor?

    func makeNSView(context: Context) -> AudioBarsNSView {
        AudioBarsNSView()
    }

    func updateNSView(_ view: AudioBarsNSView, context: Context) {
        view.isPlaying = isPlaying
        view.tint = tint
    }
}

final class AudioBarsNSView: NSView {
    private static let barWidth: CGFloat = 2.5
    private static let spacing: CGFloat = 1.75
    /// Each bar has its own loop of heights and length, so together they never visibly repeat.
    private static let loops: [(heights: [Double], duration: CFTimeInterval)] = [
        ([0.35, 0.8, 0.5, 0.95, 0.4, 0.7, 0.35], 1.9),
        ([0.6, 0.3, 1.0, 0.55, 0.85, 0.45, 0.6], 1.6),
        ([0.45, 1.0, 0.65, 0.3, 0.9, 0.55, 0.45], 1.4),
        ([0.7, 0.4, 0.85, 0.6, 0.35, 0.95, 0.7], 1.75),
        ([0.3, 0.65, 0.4, 0.8, 0.5, 0.3, 0.3], 2.1),
    ]
    private static let animationKey = "bounce"

    private let bars: [CAGradientLayer] = AudioBarsNSView.loops.map { _ in CAGradientLayer() }

    /// The album colour; the bars run from it at the foot to a lighter, warmer shade at
    /// the top, so they match the cover.
    var tint: NSColor? {
        didSet {
            guard oldValue != tint else { return }
            applyColours()
        }
    }

    var isPlaying = false {
        didSet {
            guard oldValue != isPlaying else { return }
            updateAnimations()
            updateListening()
        }
    }

    /// Real sound levels have come in recently; the bars follow them instead of their loops.
    private var followsSound = false
    private var lastSound: CFTimeInterval = 0
    /// Below this the music is too quiet to read (or there's no permission): use the loops.
    private static let silence: Float = 0.04

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateListening()
    }

    private func updateListening() {
        SystemAudioMeter.shared.update(self, active: isPlaying && window != nil)
        if !isPlaying, followsSound {
            followsSound = false
            updateAnimations()
        }
    }

    /// The levels stopped coming (the setting was turned off): back to the loops.
    func soundStopped() {
        guard followsSound else { return }
        followsSound = false
        updateAnimations()
    }

    /// Band levels from the system audio, bass on the left.
    func show(levels: [Float]) {
        guard isPlaying else { return }
        let now = CACurrentMediaTime()
        if (levels.max() ?? 0) > Self.silence {
            lastSound = now
        } else if followsSound, now - lastSound > 1.5 {
            // Gone quiet for a while: back to the loops until sound returns.
            followsSound = false
            updateAnimations()
            return
        }
        guard now - lastSound < 1.5 else { return }
        if !followsSound {
            followsSound = true
            bars.forEach { $0.removeAnimation(forKey: Self.animationKey) }
        }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.09)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        for (index, bar) in bars.enumerated() where index < levels.count {
            bar.transform = CATransform3DMakeScale(1, CGFloat(0.18 + 0.82 * levels[index]), 1)
        }
        CATransaction.commit()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        for bar in bars {
            bar.cornerRadius = Self.barWidth / 2
            bar.anchorPoint = CGPoint(x: 0.5, y: 0)
            bar.startPoint = CGPoint(x: 0.5, y: 0)
            bar.endPoint = CGPoint(x: 0.5, y: 1)
            layer?.addSublayer(bar)
        }
        applyColours()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.barWidth * CGFloat(bars.count) + Self.spacing * CGFloat(bars.count - 1), height: 14)
    }

    override func layout() {
        super.layout()
        let total = Self.barWidth * CGFloat(bars.count) + Self.spacing * CGFloat(bars.count - 1)
        let startX = (bounds.width - total) / 2 + Self.barWidth / 2

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: Self.barWidth, height: bounds.height)
            // Grow up from the baseline, like a level meter.
            bar.position = CGPoint(x: startX + CGFloat(index) * (Self.barWidth + Self.spacing), y: bounds.minY)
        }
        CATransaction.commit()
        updateAnimations()
    }

    private func applyColours() {
        let base = (tint ?? .white).usingColorSpace(.sRGB) ?? .white
        let top = AudioBarsNSView.highlight(of: base)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in bars {
            bar.colors = [base.cgColor, top.cgColor]
        }
        CATransaction.commit()
    }

    /// A lighter shade of the album colour, nudged a little round the colour wheel.
    static func highlight(of colour: NSColor) -> NSColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        colour.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        guard saturation > 0.08 else { return NSColor(white: 1, alpha: 1) }
        return NSColor(
            hue: (hue + 0.06).truncatingRemainder(dividingBy: 1),
            saturation: saturation * 0.55,
            brightness: min(1, brightness * 0.4 + 0.65),
            alpha: 1
        )
    }

    private func updateAnimations() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            if isPlaying, followsSound {
                continue
            } else if isPlaying {
                bar.transform = CATransform3DIdentity
                guard bar.animation(forKey: Self.animationKey) == nil else { continue }
                let loop = Self.loops[index]
                let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                animation.values = loop.heights
                animation.duration = loop.duration
                animation.calculationMode = .cubic
                animation.repeatCount = .infinity
                animation.timeOffset = Double(index) * 0.31
                bar.add(animation, forKey: Self.animationKey)
            } else {
                bar.removeAnimation(forKey: Self.animationKey)
                bar.transform = CATransform3DMakeScale(1, 0.22, 1)
            }
        }
        CATransaction.commit()
    }
}
