import AppKit
import SwiftUI

/// Equalizer bars driven by Core Animation, so the render server animates them and the
/// app itself stays idle. (A SwiftUI timeline cost ~10–20% CPU; a symbol effect ~7%.)
/// As many bars as fit the width, coloured left to right with the album's colours.
struct AudioBarsView: NSViewRepresentable {
    let isPlaying: Bool
    /// The album's colours, in the order they run across the bars; white without any.
    var palette: [NSColor] = []

    func makeNSView(context: Context) -> AudioBarsNSView {
        AudioBarsNSView()
    }

    func updateNSView(_ view: AudioBarsNSView, context: Context) {
        view.isPlaying = isPlaying
        view.palette = palette
    }
}

final class AudioBarsNSView: NSView {
    private static let barWidth: CGFloat = 3
    private static let spacing: CGFloat = 2.5
    /// Base loops of heights; each bar takes one, shifted and slowed a little by its place,
    /// so together they never visibly repeat.
    private static let loops: [(heights: [Double], duration: CFTimeInterval)] = [
        ([0.35, 0.8, 0.5, 0.95, 0.4, 0.7, 0.35], 1.9),
        ([0.6, 0.3, 1.0, 0.55, 0.85, 0.45, 0.6], 1.6),
        ([0.45, 1.0, 0.65, 0.3, 0.9, 0.55, 0.45], 1.4),
        ([0.7, 0.4, 0.85, 0.6, 0.35, 0.95, 0.7], 1.75),
        ([0.3, 0.65, 0.4, 0.8, 0.5, 0.3, 0.3], 2.1),
    ]
    private static let animationKey = "bounce"

    private var bars: [CAGradientLayer] = []

    /// The album's colours: spread across the bars from left to right, each bar running from
    /// its colour at the foot to a lighter shade at the top.
    var palette: [NSColor] = [] {
        didSet {
            guard oldValue != palette else { return }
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
    static let silence: Float = 0.04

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
        for (index, bar) in bars.enumerated() {
            let level = Self.level(forBar: index, of: bars.count, bands: levels)
            bar.transform = CATransform3DMakeScale(1, CGFloat(0.18 + 0.82 * level), 1)
        }
        CATransaction.commit()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        makeBars(Self.loops.count)
    }

    private func makeBars(_ count: Int) {
        bars.forEach { $0.removeFromSuperlayer() }
        bars = (0..<count).map { _ in
            let bar = CAGradientLayer()
            // Low, as when paused, until a loop or a level moves it: never a full-height flash.
            bar.transform = CATransform3DMakeScale(1, 0.22, 1)
            bar.cornerRadius = Self.barWidth / 2
            bar.anchorPoint = CGPoint(x: 0.5, y: 0)
            bar.startPoint = CGPoint(x: 0.5, y: 0)
            bar.endPoint = CGPoint(x: 0.5, y: 1)
            layer?.addSublayer(bar)
            return bar
        }
        applyColours()
    }

    /// How many bars fit `width`.
    static func barCount(for width: CGFloat) -> Int {
        guard width.isFinite, width > 0 else { return loops.count }
        return max(loops.count, Int((width + spacing) / (barWidth + spacing)))
    }

    /// The meter's few bands spread across the bars, bass on the left, with a little
    /// unevenness so neighbours don't move as one.
    static func level(forBar index: Int, of count: Int, bands: [Float]) -> Float {
        guard !bands.isEmpty else { return 0 }
        guard count > 1, bands.count > 1 else { return bands[0] }
        let position = Float(index) / Float(count - 1) * Float(bands.count - 1)
        let low = Int(position), high = min(low + 1, bands.count - 1)
        let blend = position - Float(low)
        let level = bands[low] * (1 - blend) + bands[high] * blend
        let unevenness = 0.85 + 0.15 * Float(sin(Double(index) * 1.7))
        return min(1, max(0, level * unevenness))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// No width of its own: it fills what it's given, so a narrower strip gets fewer bars.
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 14)
    }

    override func layout() {
        super.layout()
        let count = Self.barCount(for: bounds.width)
        if count != bars.count {
            bars.forEach { $0.removeAnimation(forKey: Self.animationKey) }
            makeBars(count)
        }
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            let place = bars.count > 1 ? CGFloat(index) / CGFloat(bars.count - 1) : 0
            let base = Self.colour(at: place, in: palette)
            let colours = [base.cgColor, Self.highlight(of: base).cgColor]
            // A new cover's colours fade in rather than snap.
            if let old = bar.colors {
                let fade = CABasicAnimation(keyPath: "colors")
                fade.fromValue = old
                fade.toValue = colours
                fade.duration = 0.35
                bar.add(fade, forKey: "colours")
            }
            bar.colors = colours
        }
        CATransaction.commit()
    }

    /// The colour at `place` (0 left, 1 right): the palette's colours blended in turn, round
    /// the colour wheel the short way, so two far-apart colours don't meet in grey.
    static func colour(at place: CGFloat, in palette: [NSColor]) -> NSColor {
        let colours = palette.compactMap { $0.usingColorSpace(.sRGB) }
        // sRGB white, not `.white`: that one is greyscale, and `highlight(of:)` reads its hue.
        guard let first = colours.first else { return NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) }
        guard colours.count > 1 else { return first }
        let position = min(1, max(0, place)) * CGFloat(colours.count - 1)
        let low = Int(position), high = min(low + 1, colours.count - 1)
        let blend = position - CGFloat(low)
        var h1: CGFloat = 0, s1: CGFloat = 0, b1: CGFloat = 0, h2: CGFloat = 0, s2: CGFloat = 0, b2: CGFloat = 0, a: CGFloat = 0
        colours[low].getHue(&h1, saturation: &s1, brightness: &b1, alpha: &a)
        colours[high].getHue(&h2, saturation: &s2, brightness: &b2, alpha: &a)
        var turn = h2 - h1
        if turn > 0.5 { turn -= 1 } else if turn < -0.5 { turn += 1 }
        let hue = (h1 + turn * blend + 1).truncatingRemainder(dividingBy: 1)
        let mixed = NSColor(hue: hue, saturation: s1 + (s2 - s1) * blend, brightness: b1 + (b2 - b1) * blend, alpha: 1)
        return mixed.usingColorSpace(.sRGB) ?? mixed
    }

    /// A lighter shade of the album colour, nudged a little round the colour wheel.
    static func highlight(of colour: NSColor) -> NSColor {
        // `getHue` raises on a colour outside an RGB space.
        guard let colour = colour.usingColorSpace(.sRGB) else { return NSColor(white: 1, alpha: 1) }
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
            } else if isPlaying, Motion.isReduced {
                // Standing at different heights rather than bobbing on their own.
                bar.removeAnimation(forKey: Self.animationKey)
                bar.transform = CATransform3DMakeScale(1, [0.45, 0.8, 0.6, 0.95, 0.5][index % 5], 1)
            } else if isPlaying {
                bar.transform = CATransform3DIdentity
                guard bar.animation(forKey: Self.animationKey) == nil else { continue }
                let loop = Self.loops[index % Self.loops.count]
                let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                animation.values = loop.heights
                // Bars sharing a loop run at slightly different speeds.
                animation.duration = loop.duration * (0.85 + 0.3 * Double(index / Self.loops.count % 3) / 2)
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
