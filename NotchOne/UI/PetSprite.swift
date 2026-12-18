import AppKit
import SwiftUI

/// Pasha's animations. The first six are rows of the first sheet, the rest rows of the
/// second; one missing from the art plays its `fallback`.
enum PetAnimation: Int, CaseIterable, Sendable {
    case idle, sleep, music, alert
    /// Side view, facing right; mirrored to walk left.
    case walk
    /// Picked up and dangling.
    case held
    /// Running, side view facing right.
    case run
    /// Leaping up.
    case jump
    /// Head down, chewing a treat.
    case eat
    /// Eyes closed, wagging: being petted.
    case happy
    /// Walking with the ball in its mouth, side view facing right.
    case carry
    /// Front down, tail up: let's play.
    case playBow
    // Tricks, the third sheet.
    case shake, rollOver, spin, beg, lieDown, speak
    // Little moments of his own, the fourth sheet.
    /// Front legs out, bottom up: after a nap.
    case stretch
    /// A big yawn: before a nap, or waking up.
    case yawn
    /// A hind leg scratching behind an ear.
    case scratch
    /// Nose to the ground, side view facing right.
    case sniff
    /// Turning round after his own tail.
    case chaseTail
    /// Head tilted, ears up: puzzled by something.
    case headTilt

    /// His own little moments, for the idle routines (only those the art has).
    static let moments: [PetAnimation] = [.scratch, .sniff, .headTilt, .yawn]

    static let perSheet = 6

    var sheet: Int { rawValue / Self.perSheet }
    var row: Int { rawValue % Self.perSheet }

    var fallback: PetAnimation? {
        switch self {
        case .run, .carry: .walk
        case .jump: .held
        case .eat, .happy: .idle
        case .playBow: .alert
        case .shake, .speak: .alert
        case .rollOver, .spin: .happy
        case .beg: .playBow
        case .lieDown: .sleep
        case .stretch: .playBow
        case .yawn, .scratch: .idle
        case .sniff: .walk
        case .chaseTail: .spin
        case .headTilt: .alert
        default: nil
        }
    }

    /// The tricks you can ask him for, in menu order.
    static let tricks: [PetAnimation] = [.shake, .rollOver, .spin, .beg, .lieDown, .speak]

    /// What a trick is called in menus.
    var trickTitle: String {
        switch self {
        case .shake: String(localized: "Shake paw")
        case .rollOver: String(localized: "Roll over")
        case .spin: String(localized: "Spin")
        case .beg: String(localized: "Beg")
        case .lieDown: String(localized: "Lie down")
        case .speak: String(localized: "Speak")
        default: ""
        }
    }

    /// How many times a trick's cycle plays.
    var trickCycles: Int {
        switch self {
        case .spin: 2
        case .beg, .speak: 2
        default: 1
        }
    }

    /// One cycle, in seconds, whatever the frame count. Set for the smoother art: calm
    /// where he's still (a blink, a breath), quick where he's busy, and the walk and run
    /// matched to how fast he moves so his paws don't slide (a trot cycle carries him about
    /// half his length: 52 pt at 70 pt a second).
    var cycleSeconds: Double {
        switch self {
        case .idle: 2.6
        case .sleep: 3.2
        case .music: 1.0
        case .alert: 0.9
        case .walk, .carry: 0.72
        case .run: 0.34
        case .held: 1.3
        case .jump: 0.9
        case .eat: 1.3
        case .happy: 0.9
        case .playBow: 1.2
        case .shake, .rollOver: 1.4
        case .spin, .speak, .chaseTail: 1.0
        case .beg: 1.2
        case .lieDown: 1.6
        case .stretch: 2.0
        case .yawn: 1.8
        case .scratch: 0.7
        case .sniff: 1.4
        case .headTilt: 1.6
        }
    }

    /// The rate for four frames (the first drawings); kept for whoever counts in fours.
    var framesPerSecond: Double { Double(PetSheet.columns) / cycleSeconds }
}

/// Pasha drawn as sprite sheets: each sheet six rows of square frames, as many to a row as
/// the art has (4 in the first drawings, 8 in smoother ones). A cycle lasts as long whatever
/// the count, so more frames only make it smoother.
struct PetSheet {
    /// The frame count the timings were made for.
    static let columns = 4
    static let rows = PetAnimation.perSheet

    private let frames: [PetAnimation: [CGImage]]

    /// Frames to a row: the frames are square, so it's the width over a row's height.
    static func columns(in image: CGImage, rows: Int = rows) -> Int {
        let cell = image.height / max(1, rows)
        return cell > 0 ? max(1, image.width / cell) : columns
    }

    /// `sheets` in order; a missing later sheet leaves its animations to their fallbacks.
    init?(sheets: [CGImage]) {
        var frames: [PetAnimation: [CGImage]] = [:]
        for (index, image) in sheets.enumerated() {
            guard let rows = Self.cut(image, columns: Self.columns(in: image), rows: Self.rows) else { continue }
            for animation in PetAnimation.allCases where animation.sheet == index {
                frames[animation] = rows[animation.row]
            }
        }
        guard frames[.idle] != nil else { return nil }
        self.frames = frames
    }

    /// The smoother art: landscape sheets, four animations a sheet in this order, as many
    /// frames to a row as fit (6 at 1536×1024). Any that are there replace the first drawings.
    static let smoothLayouts: [(file: String, rows: [PetAnimation])] = [
        ("pet-smooth-1", [.idle, .sleep, .music, .alert]),
        ("pet-smooth-2", [.walk, .run, .carry, .held]),
        ("pet-smooth-3", [.jump, .eat, .happy, .playBow]),
        ("pet-smooth-4", [.shake, .rollOver, .spin, .beg]),
        ("pet-smooth-5", [.lieDown, .speak, .stretch, .yawn]),
        ("pet-smooth-6", [.scratch, .sniff, .chaseTail, .headTilt]),
    ]

    private init(frames: [PetAnimation: [CGImage]]) {
        self.frames = frames
    }

    /// The same Pasha with whatever smoother rows `sheets` hold (`smoothLayouts` order).
    func adding(smooth sheets: [(image: CGImage, rows: [PetAnimation])]) -> PetSheet {
        var frames = self.frames
        for sheet in sheets {
            guard let rows = Self.cut(sheet.image, columns: Self.columns(in: sheet.image, rows: sheet.rows.count), rows: sheet.rows.count)
            else { continue }
            for (animation, row) in zip(sheet.rows, rows) { frames[animation] = row }
        }
        return PetSheet(frames: frames)
    }

    /// Pasha, bundled with the app.
    @MainActor static let golden: PetSheet? = {
        let load = { (name: String) -> CGImage? in
            // The smoother sheets ship as WebP (a fifth of the PNG's size).
            guard let url = Bundle.main.url(forResource: name, withExtension: "webp")
                ?? Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
            return NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        let first = ["pet-golden", "pet-golden-2", "pet-golden-3", "pet-golden-4"].compactMap(load)
        let smooth = smoothLayouts.compactMap { layout in load(layout.file).map { ($0, layout.rows) } }
        return PetSheet(sheets: first)?.adding(smooth: smooth)
    }()

    /// True when the art has this animation itself rather than a stand-in.
    func has(_ animation: PetAnimation) -> Bool { frames[animation] != nil }

    /// How many frames `animation` has in this art.
    func count(_ animation: PetAnimation) -> Int {
        max(1, frames[resolved(animation)]?.count ?? Self.columns)
    }

    /// What actually plays for `animation`.
    func resolved(_ animation: PetAnimation) -> PetAnimation {
        var current = animation
        while frames[current] == nil, let next = current.fallback { current = next }
        return frames[current] == nil ? .idle : current
    }

    /// The cycle's length in seconds (`framesPerSecond` is for four frames).
    static func duration(of animation: PetAnimation) -> Double {
        Double(columns) / animation.framesPerSecond
    }

    /// Which of `count` frames shows `elapsed` seconds into the animation; the last one once
    /// a single cycle has run out.
    static func frameIndex(elapsed: Double, animation: PetAnimation, loops: Bool, count: Int = columns) -> Int {
        let index = Int(max(0, elapsed) / duration(of: animation) * Double(count))
        return loops ? index % count : min(index, count - 1)
    }

    func frame(_ animation: PetAnimation, _ index: Int) -> CGImage {
        let row = frames[resolved(animation)] ?? frames[.idle] ?? []
        return row[max(0, min(index, row.count - 1))]
    }

    /// Cuts a sheet into equal cells, nil when it's too small to hold them.
    static func cut(_ image: CGImage, columns: Int, rows: Int) -> [[CGImage]]? {
        let width = image.width / columns
        let height = image.height / rows
        guard width > 0, height > 0 else { return nil }
        var result: [[CGImage]] = []
        for row in 0..<rows {
            var cells: [CGImage] = []
            for column in 0..<columns {
                let rect = CGRect(x: column * width, y: row * height, width: width, height: height)
                guard let cell = image.cropping(to: rect) else { return nil }
                cells.append(cell)
            }
            result.append(cells)
        }
        return result
    }
}

/// Plays one row of the sheet while `isPlaying`, and holds its first frame (or its last,
/// for a cycle that played once) otherwise, so a still pet costs nothing to draw.
struct PetSprite: View {
    let sheet: PetSheet
    let animation: PetAnimation
    let started: Date
    var isPlaying: Bool
    var loops = true
    /// Mirrored, to face left.
    var flipped = false
    /// One frame chosen by whoever moves him (a jump's frames follow the jump itself).
    var frame: Int?
    /// Something he's wearing, in every pose.
    var outfit: PetOutfit?
    let height: CGFloat

    var body: some View {
        // Turning round: the two sides cross-fade while his body narrows a little and
        // widens again, as if he swung round, never squeezed down to a line.
        ZStack(alignment: .bottom) {
            frames
                .scaleEffect(x: flipped ? -1 : 1)
                .id(flipped)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.12), value: flipped)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: flipped) { content, width in
            content.scaleEffect(x: width, y: 1 + (1 - width) * 0.25, anchor: .bottom)
        } keyframes: { _ in
            CubicKeyframe(0.8, duration: 0.08)
            CubicKeyframe(1.04, duration: 0.09)
            CubicKeyframe(1, duration: 0.08)
        }
        .accessibilityHidden(true)
    }

    private var frames: some View {
        let count = sheet.count(animation)
        return TimelineView(.animation(minimumInterval: PetSheet.duration(of: animation) / Double(count), paused: !isPlaying || frame != nil)) { context in
            // A frame picked by the mover counts in fours, whatever the art has.
            let index = frame.map { $0 * count / PetSheet.columns } ?? (isPlaying || !loops
                ? PetSheet.frameIndex(elapsed: context.date.timeIntervalSince(started), animation: animation, loops: loops, count: count)
                : 0)
            ZStack(alignment: .bottom) {
                Image(decorative: outfitFrame(index, count: count) ?? sheet.frame(animation, index), scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: height, height: height)
                // His clothes, put on in this very frame: every pose, not only sitting.
                if let outfit, let dress = PetDress.shared, dress.covers(sheet.resolved(animation), count: count) {
                    PetDressView(dress: dress, outfit: outfit, animation: sheet.resolved(animation), index: index, height: height)
                }
            }
        }
        // The art itself breathes and bobs in step; nothing is added on top of it.
    }

    /// The older dressed-up sitting pictures, only when the clothes can't be put on frame by frame.
    private func outfitFrame(_ index: Int, count: Int) -> CGImage? {
        guard let outfit, animation == .idle, let wardrobe = PetWardrobe.shared else { return nil }
        if let dress = PetDress.shared, dress.covers(sheet.resolved(animation), count: count) { return nil }
        return wardrobe.frame(outfit, index)
    }
}

/// The pet beside the closed notch when nothing else is going on: it fidgets now and then
/// and naps when the Mac is left alone.
struct PetEar: View {
    let brain: PetBrain
    let height: CGFloat
    var outfit: PetOutfit?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            if let sheet = PetSheet.golden {
                PetSprite(sheet: sheet, animation: brain.animation, started: brain.started,
                          isPlaying: brain.isPlaying, outfit: outfit, height: height)
            }
        }
        .onAppear { brain.appeared() }
        .onDisappear { brain.disappeared() }
    }
}

/// The pet for a moment: plays `animation` from the start, once or over and over.
struct PetMoment: View {
    let animation: PetAnimation
    var loops = true
    let height: CGFloat
    @State private var started = Date()
    @State private var isPlaying = true

    var body: some View {
        if let sheet = PetSheet.golden {
            PetSprite(sheet: sheet, animation: animation, started: started, isPlaying: isPlaying, loops: loops, height: height)
                .task {
                    guard !loops else { return }
                    try? await Task.sleep(for: .seconds(PetSheet.duration(of: animation)))
                    isPlaying = false
                }
        }
    }
}

/// Pasha's clothes: the wardrobe sheet, one row of sitting pictures per outfit.
enum PetOutfit: Int, CaseIterable, Sendable {
    case raincoat, sunglasses, winter, partyHat, bandana, bowTie
}

struct PetWardrobe {
    private let rows: [[CGImage]]

    @MainActor static let shared: PetWardrobe? = {
        guard let url = Bundle.main.url(forResource: "pet-wardrobe", withExtension: "png"),
              let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let rows = PetSheet.cut(image, columns: PetSheet.columns(in: image, rows: PetOutfit.allCases.count), rows: PetOutfit.allCases.count)
        else { return nil }
        return PetWardrobe(rows: rows)
    }()

    func frame(_ outfit: PetOutfit, _ index: Int) -> CGImage? {
        guard outfit.rawValue < rows.count else { return nil }
        let row = rows[outfit.rawValue]
        return row[max(0, min(index, row.count - 1))]
    }
}

/// Toys from the toy box.
enum PetPlaything: String, CaseIterable, Identifiable, Sendable {
    case ball, rope, frisbee, duck, teddy, chicken

    var id: String { rawValue }
    var art: String { "pet-\(rawValue)" }

    var title: String {
        switch self {
        case .ball: String(localized: "Tennis ball")
        case .rope: String(localized: "Rope")
        case .frisbee: String(localized: "Frisbee")
        case .duck: String(localized: "Rubber duck")
        case .teddy: String(localized: "Teddy bear")
        case .chicken: String(localized: "Squeaky chicken")
        }
    }

    /// How wide it shows beside Pasha, for a Pasha `size` tall.
    func width(for size: CGFloat) -> CGFloat {
        switch self {
        case .ball: size * 0.24
        case .rope, .frisbee: size * 0.4
        case .duck, .teddy, .chicken: size * 0.3
        }
    }
}

/// A toy's picture: ChatGPT's drawing, or an emoji while there's none.
struct PlaythingView: View {
    let toy: PetPlaything

    var body: some View {
        if let image = PetArt.image(toy.art) {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
        } else {
            Text(verbatim: "🎾").font(.system(size: 16))
        }
    }
}
