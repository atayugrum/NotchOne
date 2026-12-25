import AppKit
import SwiftUI

/// Pasha's animations, each a strip of its own (`pet-<name>.webp`); one missing from the art
/// plays its `fallback`.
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
    // Tricks.
    case shake, rollOver, spin, beg, lieDown, speak
    // Little moments of his own.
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

    /// How he holds himself: going from one to another, he sinks and springs for a moment.
    enum Stance { case sitting, lying, standing, inTheAir }

    var stance: Stance {
        switch self {
        case .idle, .music, .alert, .happy, .shake, .beg, .speak, .yawn, .scratch, .headTilt: .sitting
        case .sleep, .lieDown, .rollOver: .lying
        case .walk, .run, .carry, .eat, .playBow, .spin, .stretch, .sniff, .chaseTail: .standing
        case .held, .jump: .inTheAir
        }
    }

    /// Drawn from the side, facing right; mirrored when he faces left.
    var isSideView: Bool {
        switch self {
        case .walk, .run, .carry, .jump, .eat, .stretch, .sniff: true
        default: false
        }
    }

    /// How far one cycle carries him over the ground, in parts of his height; nil when he
    /// stays where he is. Measured in the art: how far a paw goes back while it's down.
    var stride: CGFloat? {
        switch self {
        case .walk, .carry: 0.56
        case .run: 0.94
        default: nil
        }
    }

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

    /// One cycle, in seconds, whatever the frame count: calm where he's still (a blink, a
    /// breath), quick where he's busy. A walk or run plays faster or slower than this to keep
    /// up with the ground (`PetLogic.gaitRate`).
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
}

/// Pasha's art: a strip of square frames for each animation, as many as it needs. A cycle
/// lasts as long whatever the count, so more frames only make it smoother.
struct PetSheet: Sendable {
    private let strips: Strips
    private let counts: [PetAnimation: Int]

    /// The strips, and the films of the few animations that played last. All of them unpacked
    /// would take some 180 MB, so one is unpacked when it first plays and let go when others took
    /// its place.
    private final class Strips: @unchecked Sendable {
        /// The last strip asked for picture by picture, whole (only the tests look at the art so).
        static let kept = 1
        /// He mostly sits, walks and runs, with a moment or two in between.
        static let keptFilms = 4

        private let load: [PetAnimation: () -> CGImage?]
        private var recent: [(animation: PetAnimation, frames: [CGImage])] = []
        private var films: [(look: Look, film: Film)] = []
        private let lock = NSLock()

        init(load: [PetAnimation: () -> CGImage?]) { self.load = load }

        func frames(_ animation: PetAnimation, count: Int) -> [CGImage] {
            lock.lock()
            defer { lock.unlock() }
            return unlockedFrames(animation, count: count)
        }

        private func unlockedFrames(_ animation: PetAnimation, count: Int) -> [CGImage] {
            if let index = recent.firstIndex(where: { $0.animation == animation }) {
                if index > 0 { recent.insert(recent.remove(at: index), at: 0) }
                return recent[0].frames
            }
            // One that can't be read is remembered too, not tried again with every picture.
            let frames = load[animation]?().flatMap { PetSheet.cut($0, columns: count, rows: 1)?.first } ?? []
            recent.insert((animation, frames), at: 0)
            if recent.count > Self.kept { recent.removeLast() }
            return frames
        }

        func kept(_ look: Look) -> Film? {
            lock.lock()
            defer { lock.unlock() }
            guard let index = films.firstIndex(where: { $0.look == look }) else { return nil }
            if index > 0 { films.insert(films.remove(at: index), at: 0) }
            return films[0].film
        }

        /// Not under the lock: it takes a few frames' time, and the main thread asks for `kept`.
        func film(_ look: Look, count: Int, make: ([CGImage]) -> Film) -> Film {
            if let film = kept(look) { return film }
            let film = make(load[look.animation]?().flatMap { PetSheet.cut($0, columns: count, rows: 1)?.first } ?? [])
            lock.lock()
            defer { lock.unlock() }
            films.removeAll { $0.look == look }
            films.insert((look, film), at: 0)
            if films.count > Self.keptFilms { films.removeLast() }
            return film
        }
    }

    /// An animation ready to play: its pictures, all cut to the part he takes up in any of them.
    struct Film: @unchecked Sendable {
        var pictures: [CGImage] = []
        /// That part, in sides of his square frame counted from its bottom left; a hat reaches
        /// over the top.
        var part = CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    /// One animation as it's shown: how big, and what he wears.
    private struct Look: Equatable, Sendable {
        let animation: PetAnimation
        let pixels: Int
        let outfit: PetOutfit?
    }

    /// Frames in a strip: they're square, so it's the width over the height.
    static func frameCount(width: Int, height: Int) -> Int {
        height > 0 ? max(1, width / height) : 1
    }

    /// Strips already in memory; an animation left out plays its fallback.
    init?(strips: [PetAnimation: CGImage]) {
        self.init(load: strips.mapValues { strip in { strip } },
                  counts: strips.mapValues { Self.frameCount(width: $0.width, height: $0.height) })
    }

    private init?(load: [PetAnimation: () -> CGImage?], counts: [PetAnimation: Int]) {
        guard counts[.idle] != nil else { return nil }
        self.strips = Strips(load: load)
        self.counts = counts
    }

    /// Pasha, bundled with the app. Only each strip's size is read here.
    @MainActor static let golden: PetSheet? = {
        var load: [PetAnimation: () -> CGImage?] = [:]
        var counts: [PetAnimation: Int] = [:]
        for animation in PetAnimation.allCases {
            guard let url = Bundle.main.url(forResource: "pet-\(animation)", withExtension: "webp"),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = size[kCGImagePropertyPixelWidth] as? Int,
                  let height = size[kCGImagePropertyPixelHeight] as? Int else { continue }
            counts[animation] = frameCount(width: width, height: height)
            load[animation] = {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let packed = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
                else { return nil }
                return unpacked(packed)
            }
        }
        return PetSheet(load: load, counts: counts)
    }()

    /// The strip as plain pixels. Frames cut from it then share them; cut from the file's own
    /// image, each would unpack the whole strip again and keep it (300 MB after a short run).
    private static func unpacked(_ image: CGImage) -> CGImage? {
        guard let context = bitmap(width: image.width, height: image.height, like: image) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    /// True when the art has this animation itself rather than a stand-in.
    func has(_ animation: PetAnimation) -> Bool { counts[animation] != nil }

    /// How many frames `animation` has in this art.
    func count(_ animation: PetAnimation) -> Int {
        counts[resolved(animation)] ?? 1
    }

    /// What actually plays for `animation`.
    func resolved(_ animation: PetAnimation) -> PetAnimation {
        var current = animation
        while counts[current] == nil, let next = current.fallback { current = next }
        return counts[current] == nil ? .idle : current
    }

    /// The cycle's length in seconds.
    static func duration(of animation: PetAnimation) -> Double { animation.cycleSeconds }

    /// Which of `count` frames shows `elapsed` seconds into the animation; the last one once
    /// a single cycle has run out.
    static func frameIndex(elapsed: Double, animation: PetAnimation, loops: Bool, count: Int) -> Int {
        let index = Int(max(0, elapsed) / duration(of: animation) * Double(count))
        return loops ? index % count : min(index, count - 1)
    }

    /// The frame a movement picked: `phase` runs from 0 to 1 over the cycle, ends included.
    static func frameIndex(phase: Double, count: Int) -> Int {
        Int((min(1, max(0, phase)) * Double(count - 1)).rounded())
    }

    /// He sits when the strip can't be read; nil only when that one can't be either.
    func frame(_ animation: PetAnimation, _ index: Int) -> CGImage? {
        let shown = resolved(animation)
        let frames = strips.frames(shown, count: count(shown))
        guard !frames.isEmpty else { return shown == .idle ? nil : frame(.idle, 0) }
        return frames[max(0, min(index, frames.count - 1))]
    }

    /// `animation` as it's shown, `pixels` tall and wearing `outfit`: every picture is drawn
    /// once, so playing them takes nothing but swapping one for the next. Takes a few frames'
    /// time unless it's still kept, so not on the main thread.
    func film(_ animation: PetAnimation, pixels: Int, outfit: PetOutfit?, dress: PetDress?) -> Film {
        let look = look(animation, pixels: pixels, outfit: outfit, dress: dress)
        let film = strips.film(look, count: count(look.animation)) { Self.film(of: $0, look: look, dress: dress) }
        // He sits when the strip can't be read.
        guard film.pictures.isEmpty, look.animation != .idle else { return film }
        return self.film(.idle, pixels: pixels, outfit: outfit, dress: dress)
    }

    /// The same, only if it's there already.
    func keptFilm(_ animation: PetAnimation, pixels: Int, outfit: PetOutfit?, dress: PetDress?) -> Film? {
        let look = look(animation, pixels: pixels, outfit: outfit, dress: dress)
        guard let film = strips.kept(look) else { return nil }
        guard film.pictures.isEmpty, look.animation != .idle else { return film }
        return keptFilm(.idle, pixels: pixels, outfit: outfit, dress: dress)
    }

    private func look(_ animation: PetAnimation, pixels: Int, outfit: PetOutfit?, dress: PetDress?) -> Look {
        let shown = resolved(animation)
        let fits = dress?.covers(shown, count: count(shown)) == true
        return Look(animation: shown, pixels: max(1, pixels), outfit: fits ? outfit : nil)
    }

    private static func film(of frames: [CGImage], look: Look, dress: PetDress?) -> Film {
        // Room round the frame while drawing: a hat reaches 45 of 256 over the top.
        let side = look.pixels, room = Int((Double(side) * 0.1875).rounded(.up)), whole = side + 2 * room
        guard let first = frames.first, let context = bitmap(width: whole, height: whole, like: first),
              let data = context.data else { return Film() }
        context.interpolationQuality = .high
        let everything = CGRect(x: 0, y: 0, width: whole, height: whole)
        // Columns and rows (from the top) with anything on them, in any picture.
        var minX = whole, maxX = -1, minY = whole, maxY = -1
        let pictures = frames.enumerated().compactMap { index, frame -> CGImage? in
            context.clear(everything)
            context.saveGState()
            context.translateBy(x: CGFloat(room), y: CGFloat(room))
            context.draw(frame, in: CGRect(x: 0, y: 0, width: side, height: side))
            if let outfit = look.outfit {
                dress?.draw(outfit, over: frame, animation: look.animation, index: index, side: CGFloat(side), in: context)
            }
            context.restoreGState()
            for y in 0..<whole {
                let row = data.advanced(by: y * context.bytesPerRow).assumingMemoryBound(to: UInt32.self)
                // Plain loops, and only over what's outside the part found so far: this runs
                // over every pixel of every picture.
                var left = 0
                while left < whole, row[left] == 0 { left += 1 }
                guard left < whole else { continue }
                var right = whole - 1
                while right > maxX, row[right] == 0 { right -= 1 }
                minX = min(minX, left); maxX = max(maxX, right)
                minY = min(minY, y); maxY = max(maxY, y)
            }
            return context.makeImage()
        }
        guard pictures.count == frames.count, maxX >= minX, maxY >= minY else { return Film() }

        let width = maxX - minX + 1, height = maxY - minY + 1
        let cut = pictures.compactMap { picture -> CGImage? in
            // Drawn into a bitmap of its own: a cropped picture would keep the whole one alive.
            guard let context = bitmap(width: width, height: height, like: first) else { return nil }
            context.draw(picture, in: CGRect(x: -minX, y: maxY + 1 - whole, width: whole, height: whole))
            return context.makeImage()
        }
        guard cut.count == frames.count else { return Film() }
        let unit = CGFloat(side)
        return Film(pictures: cut, part: CGRect(
            x: CGFloat(minX - room) / unit, y: CGFloat(whole - 1 - maxY - room) / unit,
            width: CGFloat(width) / unit, height: CGFloat(height) / unit
        ))
    }

    private static func bitmap(width: Int, height: Int, like image: CGImage) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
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

/// Plays one strip of the art while `isPlaying`, and holds its first frame (or its last,
/// for a cycle that played once) otherwise. The window server swaps the pictures, so the app
/// itself does nothing while he moves.
struct PetSprite: View {
    let sheet: PetSheet
    let animation: PetAnimation
    let started: Date
    var isPlaying: Bool
    var loops = true
    /// Mirrored, to face left.
    var flipped = false
    /// How far into the cycle he is, 0 to 1, when whoever moves him says so (a jump's frames
    /// follow the jump itself).
    var phase: Double?
    /// How fast the cycle plays; a walk keeps up with the ground.
    var rate = 1.0
    /// Something he's wearing, in every pose.
    var outfit: PetOutfit?
    let height: CGFloat

    /// Goes up each time he sits down, stands up or lies down.
    @State private var stanceChanges = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Turning round: he's narrow for a moment and widens again, as if he swung round. The
        // sides don't cross-fade: that showed two of him.
        PetFilm(sheet: sheet, reel: PetReel(
            animation: animation, started: started, isPlaying: isPlaying, loops: loops,
            phase: phase, rate: rate, flipped: flipped, outfit: outfit
        ))
        .frame(width: height, height: height)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: reduceMotion ? false : flipped) { content, width in
            content.scaleEffect(x: width, y: 1 + (1 - width) * 0.25, anchor: .bottom)
        } keyframes: { _ in
            MoveKeyframe(0.6)
            CubicKeyframe(1.04, duration: 0.13)
            CubicKeyframe(1, duration: 0.08)
        }
        // Sitting down, getting up: he sinks a little and springs back, so one pose gives
        // way to the other instead of just being swapped for it.
        .keyframeAnimator(initialValue: CGFloat(1), trigger: stanceChanges) { content, squash in
            content.scaleEffect(x: 1 + (1 - squash) * 0.7, y: squash, anchor: .bottom)
        } keyframes: { _ in
            CubicKeyframe(0.88, duration: 0.05)
            CubicKeyframe(1.03, duration: 0.12)
            CubicKeyframe(1, duration: 0.11)
        }
        .onChange(of: animation) { before, now in
            // Leaving the ground and landing have their own.
            guard !reduceMotion, before.stance != now.stance, before.stance != .inTheAir, now.stance != .inTheAir else { return }
            stanceChanges += 1
        }
        .accessibilityHidden(true)
    }
}

/// What a `PetFilmView` plays.
struct PetReel: Equatable {
    var animation: PetAnimation
    var started: Date
    var isPlaying: Bool
    var loops: Bool
    var phase: Double?
    var rate: Double
    var flipped: Bool
    var outfit: PetOutfit?

    /// The frame to hold at `date`, nil while it plays by itself.
    func stillFrame(count: Int, at date: Date) -> Int? {
        if let phase { return PetSheet.frameIndex(phase: phase, count: count) }
        let elapsed = date.timeIntervalSince(started) * rate
        let isOver = !loops && elapsed >= PetSheet.duration(of: animation)
        if isPlaying, !isOver { return nil }
        // Stopped: a single cycle stays where it got to, anything else goes back to its start.
        return loops ? 0 : PetSheet.frameIndex(elapsed: elapsed, animation: animation, loops: false, count: count)
    }
}

private struct PetFilm: NSViewRepresentable {
    let sheet: PetSheet
    let reel: PetReel

    func makeNSView(context: Context) -> PetFilmView { PetFilmView(sheet: sheet) }
    func updateNSView(_ view: PetFilmView, context: Context) { view.show(reel) }
}

/// Pasha's pictures on a layer, played by Core Animation.
final class PetFilmView: NSView {
    private static let key = "film"

    private let sheet: PetSheet
    private let film = CALayer()
    private var reel: PetReel?
    /// What's on the layer: the same again needs no work.
    private var shown: (reel: PetReel, pixels: Int, bounds: CGRect)?

    private struct Wanted: Equatable {
        let animation: PetAnimation, pixels: Int, outfit: PetOutfit?
    }
    /// What's being drawn for him in the background.
    private var preparing: Wanted?
    /// The film on the layer, his own while he shows it: another Pasha's can push it out of the sheet's.
    private var current: (wanted: Wanted, film: PetSheet.Film)?

    init(sheet: PetSheet) {
        self.sheet = sheet
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        film.contentsGravity = .resize
        layer?.addSublayer(film)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Clicks and drags belong to whatever he's part of.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ reel: PetReel) {
        self.reel = reel
        refresh()
    }

    override func layout() {
        super.layout()
        refresh()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A layer drops its animations when it leaves a window.
        shown = nil
        refresh()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refresh()
    }

    private func film(for wanted: Wanted) -> PetSheet.Film? {
        if let current, current.wanted == wanted { return current.film }
        let dress = PetDress.shared
        if let kept = sheet.keptFilm(wanted.animation, pixels: wanted.pixels, outfit: wanted.outfit, dress: dress) { return kept }
        // With nothing on the layer yet he'd be missing until it's ready, so it's made right here.
        guard film.contents == nil else { return nil }
        return sheet.film(wanted.animation, pixels: wanted.pixels, outfit: wanted.outfit, dress: dress)
    }

    private func prepare(_ wanted: Wanted) {
        guard preparing != wanted else { return }
        preparing = wanted
        let sheet = sheet, dress = PetDress.shared
        Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                _ = sheet.film(wanted.animation, pixels: wanted.pixels, outfit: wanted.outfit, dress: dress)
            }.value
            guard let self, preparing == wanted else { return }
            preparing = nil
            refresh()
        }
    }

    private func refresh() {
        guard let reel, let window, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let pixels = Int((bounds.height * window.backingScaleFactor).rounded())
        if let shown, shown.reel == reel, shown.pixels == pixels, shown.bounds == bounds { return }
        let wanted = Wanted(animation: reel.animation, pixels: pixels, outfit: reel.outfit)
        guard let reelFilm = film(for: wanted) else {
            // He holds his pose for the moment it takes to get the next one ready.
            prepare(wanted)
            return
        }
        current = (wanted, reelFilm)
        shown = (reel, pixels, bounds)
        let pictures = reelFilm.pictures, part = reelFilm.part
        guard let last = pictures.last else { return }
        let side = bounds.height
        // Placed by the middle of his frame, so turning him round mirrors him about it.
        film.bounds = CGRect(x: 0, y: 0, width: part.width * side, height: part.height * side)
        film.anchorPoint = CGPoint(x: (0.5 - part.minX) / part.width, y: (0.5 - part.minY) / part.height)
        film.position = CGPoint(x: bounds.midX, y: bounds.midY)
        film.transform = CATransform3DMakeScale(reel.flipped ? -1 : 1, 1, 1)
        film.removeAnimation(forKey: Self.key)
        if let still = reel.stillFrame(count: pictures.count, at: Date()) {
            film.contents = pictures[min(still, pictures.count - 1)]
            return
        }
        // Under the animation: where a single cycle ends.
        film.contents = reel.loops ? pictures[0] : last
        let play = CAKeyframeAnimation(keyPath: "contents")
        play.values = pictures
        // Discrete: each picture until the next one's time, the last until the end.
        play.keyTimes = (0...pictures.count).map { NSNumber(value: Double($0) / Double(pictures.count)) }
        play.calculationMode = .discrete
        play.duration = PetSheet.duration(of: reel.animation) / max(0.01, reel.rate)
        play.repeatCount = reel.loops ? .infinity : 1
        play.beginTime = film.convertTime(CACurrentMediaTime(), from: nil) - Date().timeIntervalSince(reel.started)
        film.add(play, forKey: Self.key)
    }
}

/// Pasha peeking out under the closed notch: he fidgets and naps like the one on the screen.
struct PetEar: View {
    let brain: PetBrain
    let height: CGFloat
    var outfit: PetOutfit?

    var body: some View {
        ZStack(alignment: .bottom) {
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

/// What Pasha can wear; `PetDress` puts it on him.
enum PetOutfit: Int, CaseIterable, Sendable {
    case raincoat, sunglasses, winter, partyHat, bandana, bowTie, cape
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
