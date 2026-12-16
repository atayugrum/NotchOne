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

    var framesPerSecond: Double {
        switch self {
        case .idle: 6
        case .sleep: 3
        case .music, .alert, .held, .eat, .happy, .playBow: 8
        case .walk, .carry: 9
        case .run: 14
        case .jump: 10
        case .shake, .rollOver, .lieDown, .beg: 5
        case .spin, .speak: 8
        }
    }
}

/// Pasha drawn as sprite sheets: each sheet a grid of `columns` frames by six rows.
struct PetSheet {
    static let columns = 4
    static let rows = PetAnimation.perSheet

    private let frames: [PetAnimation: [CGImage]]

    /// `sheets` in order; a missing later sheet leaves its animations to their fallbacks.
    init?(sheets: [CGImage]) {
        var frames: [PetAnimation: [CGImage]] = [:]
        for (index, image) in sheets.enumerated() {
            guard let rows = Self.cut(image, columns: Self.columns, rows: Self.rows) else { continue }
            for animation in PetAnimation.allCases where animation.sheet == index {
                frames[animation] = rows[animation.row]
            }
        }
        guard frames[.idle] != nil else { return nil }
        self.frames = frames
    }

    /// Pasha, bundled with the app.
    @MainActor static let golden: PetSheet? = {
        let images = ["pet-golden", "pet-golden-2", "pet-golden-3"].compactMap { name -> CGImage? in
            guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
            return NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        return PetSheet(sheets: images)
    }()

    /// True when the art has this animation itself rather than a stand-in.
    func has(_ animation: PetAnimation) -> Bool { frames[animation] != nil }

    /// What actually plays for `animation`.
    func resolved(_ animation: PetAnimation) -> PetAnimation {
        var current = animation
        while frames[current] == nil, let next = current.fallback { current = next }
        return frames[current] == nil ? .idle : current
    }

    /// The cycle's length in seconds.
    static func duration(of animation: PetAnimation) -> Double {
        Double(columns) / animation.framesPerSecond
    }

    /// Which frame shows `elapsed` seconds into the animation; the last one once a single
    /// cycle has run out.
    static func frameIndex(elapsed: Double, animation: PetAnimation, loops: Bool) -> Int {
        let index = Int(max(0, elapsed) * animation.framesPerSecond)
        return loops ? index % columns : min(index, columns - 1)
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
    /// Something he's wearing; it shows while he sits (the idle pictures).
    var outfit: PetOutfit?
    let height: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / animation.framesPerSecond, paused: !isPlaying || frame != nil)) { context in
            let index = frame ?? (isPlaying || !loops
                ? PetSheet.frameIndex(elapsed: context.date.timeIntervalSince(started), animation: animation, loops: loops)
                : 0)
            Image(decorative: outfitFrame(index) ?? sheet.frame(animation, index), scale: 1)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: height, height: height)
                .scaleEffect(x: flipped ? -1 : 1)
        }
        .accessibilityHidden(true)
    }

    private func outfitFrame(_ index: Int) -> CGImage? {
        guard let outfit, animation == .idle, let wardrobe = PetWardrobe.shared else { return nil }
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
              let rows = PetSheet.cut(image, columns: PetSheet.columns, rows: PetOutfit.allCases.count)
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
