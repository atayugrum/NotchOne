import AppKit
import SwiftUI

/// Pasha's run, all over the open notch in place of his garden: the garden goes by, and he
/// runs. What's written over it is in `PashaRunPanel`.
struct PashaRunScene: View {
    let run: PashaRun
    let activity: ActivityState
    @AppStorage(SettingsKey.petAccessory) private var accessory = SettingsDefault.petAccessory

    var body: some View {
        // Read here, so what he's given to wear shows at once: `pashaOutfit` looks it up unseen.
        let _ = accessory
        let theme = run.theme
        // It stops with the run: then nothing has to be drawn any more.
        let isFalling = (theme == .rain || theme == .snow) && run.phase != .over && run.phase != .won
        Group {
            if let sheet = PetSheet.golden {
                PashaRunStage(run: run, sheet: sheet, theme: theme, outfit: outfit)
            }
        }
        .overlay {
            if isFalling {
                Precipitation(snow: theme == .snow)
                    .id(theme)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: PashaRunView.themeSeconds), value: theme)
        .animation(.easeInOut(duration: PashaRunView.themeSeconds), value: isFalling)
        .allowsHitTesting(false)
    }

    /// Dressed for the weather where he runs, not for the one outside; his own clothes where it's
    /// fair. The cape he just earned shows at once, wherever he is.
    private var outfit: PetOutfit? {
        if run.hasWonCape, accessory == .cape { return .cape }
        return switch run.theme {
        case .rain: .raincoat
        case .snow: .winter
        case .day, .night, .park, .beach, .forest, .city: activity.pashaOutfit(forTheWeather: false)
        }
    }
}

private struct PashaRunStage: NSViewRepresentable {
    let run: PashaRun
    let sheet: PetSheet
    let theme: PashaRunGame.Theme
    let outfit: PetOutfit?

    func makeNSView(context: Context) -> PashaRunView { PashaRunView(run: run, sheet: sheet) }

    func updateNSView(_ view: PashaRunView, context: Context) {
        view.dress(theme: theme, outfit: outfit)
    }
}

/// Draws a run on layers: every frame only moves them, which the window server does. Its clock
/// ticks with the display while something moves, and stands still otherwise.
final class PashaRunView: NSView {
    private typealias Game = PashaRunGame

    private let run: PashaRun
    private let sheet: PetSheet
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?

    /// The garden, side by side with its mirror image so it goes on without a seam.
    private let tiles = (0..<4).map { _ in CALayer() }
    private let shade = CAGradientLayer()
    private let brightShade = CALayer()
    private var tufts: [(layer: CAShapeLayer, tuft: Tuft)] = []
    /// Everything that's measured in the game's own points, from the ground up.
    private let world = CALayer()
    private let groundShadow = CAShapeLayer()
    private let pasha = CALayer()
    private var things: [Int: CALayer] = [:]
    /// Under what's in the air.
    private var shadows: [Int: CALayer] = [:]
    private let house = CALayer()

    private var theme: PashaRunGame.Theme?
    private var garden: NSImage?
    private var outfit: PetOutfit?
    private var films: [PetAnimation: PetSheet.Film] = [:]
    private var filmsFor: (pixels: Int, outfit: PetOutfit?)?
    /// The film and its picture on `pasha`, and whether the window server is playing it.
    private var shown: (animation: PetAnimation, frame: Int?)?

    /// A bit of grass. The nearer it is, the faster it goes by; at his paws exactly as fast as he runs.
    private struct Tuft {
        let x: CGFloat
        /// Below his paws, in the game's points.
        let drop: CGFloat
        let pace: CGFloat
        let size: CGFloat
    }

    /// One garden giving way to the next.
    static let themeSeconds = 0.6
    /// The fence is far behind him: it goes by slowly.
    private static let gardenPace: CGFloat = 0.3

    init(run: PashaRun, sheet: PetSheet) {
        self.run = run
        self.sheet = sheet
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        tiles.forEach { layer?.addSublayer($0) }
        shade.colors = PashaGarden.shade.map { NSColor.black.withAlphaComponent($0.opacity).cgColor }
        shade.locations = PashaGarden.shade.map { NSNumber(value: Double($0.location)) }
        shade.startPoint = CGPoint(x: 0.5, y: 1)
        shade.endPoint = CGPoint(x: 0.5, y: 0)
        layer?.addSublayer(shade)
        brightShade.backgroundColor = .black
        layer?.addSublayer(brightShade)
        world.anchorPoint = .zero
        layer?.addSublayer(world)
        var dice = PashaRunGame.Dice(state: 7)
        for index in 0..<18 {
            // Behind him up to the fence, at his paws, and in front of him.
            let drop = CGFloat(index % 6) * 17 - 72 + dice.unit() * 8
            let tuft = Tuft(x: (CGFloat(index) + dice.unit()) * 46, drop: drop, pace: 1 + drop / 130, size: 1 + drop / 160)
            let blades = CAShapeLayer()
            blades.fillColor = nil
            blades.lineCap = .round
            blades.lineWidth = 1.6
            blades.zPosition = drop > 3 ? 3 : 0
            world.addSublayer(blades)
            tufts.append((blades, tuft))
        }
        groundShadow.path = CGPath(ellipseIn: CGRect(x: -20, y: -2.8, width: 40, height: 5.6), transform: nil)
        groundShadow.fillColor = NSColor.black.withAlphaComponent(0.24).cgColor
        groundShadow.zPosition = 0.5
        world.addSublayer(groundShadow)
        house.contents = PetArt.image("pet-house")?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        house.bounds = CGRect(x: 0, y: 0, width: 119, height: 110)
        house.zPosition = 0.8
        world.addSublayer(house)
        pasha.contentsGravity = .resize
        pasha.zPosition = 2
        world.addSublayer(pasha)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private static let blades: CGPath = {
        let path = CGMutablePath()
        for (lean, height) in [(-5, 5), (0, 8), (5, 5)] as [(CGFloat, CGFloat)] {
            path.move(to: CGPoint(x: lean * 0.4, y: 0))
            path.addQuadCurve(to: CGPoint(x: lean, y: height), control: CGPoint(x: lean * 0.4, y: height * 0.6))
        }
        return path
    }()

    /// Ripples in the sand.
    private static let ripples: CGPath = {
        let path = CGMutablePath()
        for (x, y, width) in [(-9, 0, 14), (-1, -4, 11)] as [(CGFloat, CGFloat, CGFloat)] {
            path.move(to: CGPoint(x: x, y: y))
            path.addQuadCurve(to: CGPoint(x: x + width, y: y), control: CGPoint(x: x + width / 2, y: y + 4))
        }
        return path
    }()

    /// Where two paving stones meet.
    private static let joint: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -13, y: 0))
        path.addLine(to: CGPoint(x: 13, y: 0))
        path.move(to: CGPoint(x: 3, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -6))
        return path
    }()

    /// What's on the ground there, so it can be seen going by.
    private static func groundMark(_ theme: PashaRunGame.Theme) -> (CGPath, NSColor) {
        switch theme {
        case .day, .night, .rain, .park: (blades, NSColor(red: 0.13, green: 0.25, blue: 0.1, alpha: 0.75))
        case .forest: (blades, NSColor(red: 0.12, green: 0.36, blue: 0.17, alpha: 0.9))
        case .snow: (blades, NSColor(white: 0.55, alpha: 0.7))
        case .beach: (ripples, NSColor(red: 0.62, green: 0.38, blue: 0.12, alpha: 0.6))
        case .city: (joint, NSColor(red: 0.1, green: 0.13, blue: 0.24, alpha: 0.75))
        }
    }

    /// Clicks belong to `PashaRunKeys`.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func dress(theme: PashaRunGame.Theme, outfit: PetOutfit?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if theme != self.theme {
            let isFirst = self.theme == nil
            self.theme = theme
            garden = PashaGarden.picture(theme)
            let picture = garden?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            let mirrored = theme == .night ? picture.flatMap(Self.moonless) ?? picture : picture
            for (index, tile) in tiles.enumerated() {
                tile.contents = index.isMultiple(of: 2) ? picture : mirrored
                tile.edgeAntialiasingMask = []
                if !isFirst {
                    let fade = CATransition()
                    fade.duration = Self.themeSeconds
                    tile.add(fade, forKey: "fade")
                }
            }
        }
        brightShade.opacity = switch theme {
        case .snow: Float(PashaGarden.snowShade)
        case .beach: 0.2
        case .day, .night, .rain, .park, .forest, .city: 0
        }
        let (mark, color) = Self.groundMark(theme)
        for (layer, _) in tufts {
            layer.path = mark
            layer.strokeColor = color.cgColor
        }
        self.outfit = outfit
        prepareFilms()
        draw()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        prepareFilms()
        draw()
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else {
            run.onWake = nil
            run.pause()
            return
        }
        shown = nil
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
        run.onWake = { [weak self] in self?.wake() }
        wake()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    /// The night garden without its moon, for the mirrored side: there's only one moon. The sky
    /// beside it, as high up, covers it.
    private static func moonless(_ night: CGImage) -> CGImage? {
        let moon = CGRect(x: 320, y: 25, width: 125, height: 115)
        guard night.width == 1440, let sky = night.cropping(to: moon.offsetBy(dx: 128, dy: 0)),
              let context = CGContext(data: nil, width: night.width, height: night.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: night.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(night, in: CGRect(x: 0, y: 0, width: night.width, height: night.height))
        context.draw(sky, in: CGRect(x: moon.minX, y: CGFloat(night.height) - moon.maxY, width: moon.width, height: moon.height))
        return context.makeImage()
    }

    // MARK: - Clock

    private func wake() {
        guard let link, link.isPaused else { return }
        lastFrame = nil
        link.isPaused = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        // The time this frame will be seen, so an uneven tick doesn't show as a jerk. After a
        // stall he goes on from where he was instead of leaping ahead.
        let now = link.targetTimestamp
        let seconds = lastFrame.map { min(0.05, max(0, now - $0)) } ?? 0
        lastFrame = now
        show(after: seconds)
        if run.game.isStill { link.isPaused = true }
    }

    /// Lets `seconds` go by and draws what's there then.
    func show(after seconds: Double) {
        run.advance(by: seconds)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        draw()
        CATransaction.commit()
    }

    // MARK: - Films

    private static let animations: [PetAnimation] = [.idle, .run, .jump, .shake, .spin]

    private func prepareFilms() {
        guard let window, bounds.width > 0 else { return }
        let pixels = Int((Game.pashaHeight * scale * window.backingScaleFactor).rounded())
        if let filmsFor, filmsFor.pixels == pixels, filmsFor.outfit == outfit { return }
        filmsFor = (pixels, outfit)
        let sheet = sheet, outfit = outfit, dress = PetDress.shared
        Task { [weak self] in
            var ready: [PetAnimation: PetSheet.Film] = [:]
            for animation in Self.animations {
                ready[animation] = await Task.detached(priority: .userInitiated) {
                    sheet.film(animation, pixels: pixels, outfit: outfit, dress: dress)
                }.value
                guard let self, filmsFor?.pixels == pixels, filmsFor?.outfit == outfit else { return }
                // The first time each is shown as soon as it's there, sitting first. A change of
                // clothes waits until he has them on in every one.
                guard films.count < Self.animations.count || ready.count == Self.animations.count else { continue }
                films.merge(ready) { $1 }
                shown = nil
                show(after: 0)
            }
        }
    }

    // MARK: - Drawing

    private var scale: CGFloat { bounds.width / Game.worldWidth }
    /// The ground he runs on, just above the notch's bottom bar.
    private var ground: CGFloat { 54 }

    private func draw() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let game = run.game
        drawGarden(distance: Motion.isReduced ? 0 : game.distance)
        shade.frame = bounds
        brightShade.frame = bounds
        world.position = CGPoint(x: 0, y: ground)
        world.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        for (layer, tuft) in tufts {
            let span = Game.worldWidth + 60
            var x = (tuft.x - game.distance * tuft.pace).truncatingRemainder(dividingBy: span)
            if x < 0 { x += span }
            layer.position = CGPoint(x: x - 30, y: -tuft.drop)
            layer.setAffineTransform(CGAffineTransform(scaleX: tuft.size, y: tuft.size))
        }
        drawThings(game)
        drawPasha(game)
    }

    private func drawGarden(distance: CGFloat) {
        guard let size = garden?.size, size.width > 0, size.height > 0 else { return }
        // As `PashaGarden` shows it, so the garden stays where it was when the game opens.
        let fill = max(bounds.width / size.width, bounds.height / size.height)
        let width = size.width * fill, height = size.height * fill
        // A point over each other, so no line shows where they meet.
        let step = width - 1
        let moved = (distance * Self.gardenPace * scale).truncatingRemainder(dividingBy: step * 2)
        for (index, tile) in tiles.enumerated() {
            tile.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            tile.position = CGPoint(x: bounds.midX + CGFloat(index) * step - moved, y: height / 2)
            tile.setAffineTransform(CGAffineTransform(scaleX: index.isMultiple(of: 2) ? 1 : -1, y: 1))
        }
    }

    private func drawThings(_ game: PashaRunGame) {
        var gone = Set(things.keys)
        for hurdle in game.hurdles {
            gone.remove(hurdle.id)
            let size = hurdle.kind.size, place = hurdle.place(at: game.distance)
            let layer = thing(hurdle.id, art: hurdle.kind.art, size: size)
            let x = Game.pashaX + place.x - game.distance
            layer.position = CGPoint(x: x, y: place.y + size.height / 2 - 2)
            switch hurdle.motion {
            case .still: break
            case .rolling:
                // Turns as far as it rolls.
                layer.setAffineTransform(CGAffineTransform(rotationAngle: (hurdle.x - place.x) / (size.height / 2)))
            case .walking:
                // From one foot to the other.
                layer.setAffineTransform(CGAffineTransform(rotationAngle: 0.07 * sin(place.x / 7)))
            case .hopping, .flying:
                let shadow = shadow(hurdle.id, width: size.width)
                shadow.position = CGPoint(x: x, y: 0)
                let far = 1 - min(1, place.y / 130) * 0.5
                shadow.setAffineTransform(CGAffineTransform(scaleX: far, y: far))
                if case .flying = hurdle.motion {
                    layer.setAffineTransform(CGAffineTransform(rotationAngle: 0.12 * sin(place.x / 24)))
                }
            }
        }
        for treat in game.treats {
            gone.remove(treat.id)
            let layer = switch treat.kind {
            case .ball: thing(treat.id, art: PetPlaything.ball.art, size: CGSize(width: Game.ballSize, height: Game.ballSize))
            case .bone: thing(treat.id, art: "pet-bone", size: CGSize(width: 36, height: 17))
            }
            // Caught: it pops up and is gone.
            let caught = CGFloat(treat.caughtAt.map { min(1, (game.time + game.sinceEnd - $0) / Game.fadeSeconds) } ?? 0)
            layer.position = CGPoint(x: Game.pashaX + treat.x - game.distance, y: treat.y + caught * 22)
            layer.opacity = Float(1 - caught)
            layer.setAffineTransform(CGAffineTransform(scaleX: 1 + caught * 0.4, y: 1 + caught * 0.4))
        }
        for id in gone {
            things.removeValue(forKey: id)?.removeFromSuperlayer()
            shadows.removeValue(forKey: id)?.removeFromSuperlayer()
        }
        house.isHidden = game.finish == nil
        if let finish = game.finish {
            house.position = CGPoint(x: Game.pashaX + finish + Game.houseDistance - game.distance, y: house.bounds.height / 2 - 4)
        }
    }

    private func shadow(_ id: Int, width: CGFloat) -> CALayer {
        if let layer = shadows[id] { return layer }
        let layer = CAShapeLayer()
        layer.path = CGPath(ellipseIn: CGRect(x: -width * 0.4, y: -2.5, width: width * 0.8, height: 5), transform: nil)
        layer.fillColor = NSColor.black.withAlphaComponent(0.24).cgColor
        layer.zPosition = 0.5
        world.addSublayer(layer)
        shadows[id] = layer
        return layer
    }

    private func thing(_ id: Int, art: String, size: CGSize) -> CALayer {
        if let layer = things[id] { return layer }
        let layer = CALayer()
        layer.contents = PetArt.image(art)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        layer.contentsGravity = .resizeAspect
        layer.minificationFilter = .trilinear
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.zPosition = 1
        world.addSublayer(layer)
        things[id] = layer
        return layer
    }

    private func drawPasha(_ game: PashaRunGame) {
        let side = Game.pashaHeight
        let animation: PetAnimation
        // The picture that goes with where he is; nil lets the window server play the cycle.
        var frame: ((Int) -> Int)?
        var height = game.height
        switch game.phase {
        case .ready:
            animation = .idle
            if Motion.isReduced { frame = { _ in 0 } }
        case .won where game.isStill:
            animation = .spin
            if Motion.isReduced { frame = { _ in 0 } }
        case .over where !game.isJumping && game.sinceEnd > 0.12:
            // No harm done: he sits down and gives a paw.
            animation = .shake
            if Motion.isReduced { frame = { $0 / 2 } }
        case _ where game.isJumping:
            animation = .jump
            let phase = PashaRunGait.jumpFrame(phase: game.jumpPhase)
            // The pictures leap too: only the game says how high he is.
            height -= PashaRunGait.jumpLift(frame: phase) * side
            frame = { min($0 - 1, Int((phase * CGFloat($0 - 1) / PashaRunGait.lastJumpFrame).rounded())) }
        default:
            animation = .run
            // His paws stay put on the ground, however fast it goes by.
            let cycle = (game.distance - game.strideStart) / ((PetAnimation.run.stride ?? 1) * side)
            frame = { Int(cycle * CGFloat($0)) % $0 }
        }
        groundShadow.position = CGPoint(x: Game.pashaX, y: 0)
        let far = 1 - min(1, game.height / 130) * 0.5
        groundShadow.setAffineTransform(CGAffineTransform(scaleX: far, y: far))
        groundShadow.opacity = Float(far)

        let bump: CGFloat = game.phase == .over && !Motion.isReduced ? 8 * CGFloat(min(1, game.sinceEnd / 0.12)) : 0
        // Another film can be a moment late: he keeps the one he has.
        guard let film = films[animation] ?? films[.idle], !film.pictures.isEmpty else { return }
        let picture = frame?(film.pictures.count)
        if shown?.animation != animation || shown?.frame != picture {
            shown = (animation, picture)
            show(film, animation: animation, picture: picture)
            let part = film.part
            pasha.bounds = CGRect(x: 0, y: 0, width: part.width * side, height: part.height * side)
            // Placed by the middle of the bottom of his frame: where he stands.
            pasha.anchorPoint = CGPoint(x: (0.5 - part.minX) / part.width, y: -part.minY / part.height)
        }
        // The art stands a little above the bottom of its frame.
        pasha.position = CGPoint(x: Game.pashaX - bump, y: height - side * 0.03)
        pasha.setAffineTransform(CGAffineTransform(scaleX: 2 - squash(game), y: squash(game)))
    }

    private func show(_ film: PetSheet.Film, animation: PetAnimation, picture: Int?) {
        pasha.removeAnimation(forKey: "film")
        if let picture {
            pasha.contents = film.pictures[max(0, min(picture, film.pictures.count - 1))]
            return
        }
        // Sits until something happens; home, he turns around for joy a few times.
        let times: Float = animation == .idle ? .infinity : animation == .spin ? 3 : 1
        pasha.contents = times > 1 ? film.pictures[0] : film.pictures.last
        let play = CAKeyframeAnimation(keyPath: "contents")
        play.values = film.pictures
        play.keyTimes = (0...film.pictures.count).map { NSNumber(value: Double($0) / Double(film.pictures.count)) }
        play.calculationMode = .discrete
        play.duration = PetSheet.duration(of: animation)
        play.repeatCount = times
        pasha.add(play, forKey: "film")
    }

    /// He sinks a little as he lands.
    private func squash(_ game: PashaRunGame) -> CGFloat {
        guard game.phase == .running, !game.isJumping, !Motion.isReduced, let landed = game.landedAt else { return 1 }
        let since = (game.time - landed) / 0.14
        return since < 1 ? 1 - 0.07 * CGFloat(sin(since * .pi)) : 1
    }
}

/// How the jump's pictures go with the game's own jump.
enum PashaRunGait {
    /// `pet-jump` starts and ends sitting. In a run he goes from stride to leap and back: only
    /// the pictures in between.
    static let lastJumpFrame: CGFloat = 30
    private static let usedFrames: ClosedRange<CGFloat> = 3...27

    /// Which picture (of 0 to 30) shows `phase` (0 to 1) into a jump.
    static func jumpFrame(phase: Double) -> CGFloat {
        usedFrames.lowerBound + (usedFrames.upperBound - usedFrames.lowerBound) * CGFloat(min(1, max(0, phase)))
    }

    /// How high the picture itself has him, in parts of his height. Measured in the art: the
    /// middle of him, against the run's.
    static func jumpLift(frame: CGFloat) -> CGFloat {
        let points: [(CGFloat, CGFloat)] = [(0, 0), (3, 9), (6, 24), (9, 34), (12, 44), (15, 57), (18, 62), (21, 50), (24, 33), (27, 6), (30, 0)]
        guard let after = points.firstIndex(where: { $0.0 >= frame }), after > 0 else { return 0 }
        let (x0, y0) = points[after - 1], (x1, y1) = points[after]
        return (y0 + (y1 - y0) * (frame - x0) / (x1 - x0)) / 256
    }
}

extension PashaRunGame.Obstacle {
    var art: String {
        switch self {
        case .bowl: "pet-water-full"
        case .food: "pet-food-full"
        case .duck: "pet-duck"
        case .pumpkin: "pet-pumpkin"
        case .gift: "pet-gift"
        case .chicken: "pet-chicken"
        case .teddy: "pet-teddy"
        case .toyBox: "pet-toybox"
        case .cake: "pet-cake"
        case .bed: "pet-bed"
        case .snowman: "pet-snowman"
        case .tree: "pet-tree"
        case .frisbee: "pet-frisbee"
        case .hedgehog: "pet-hedgehog"
        case .log: "pet-log"
        case .flowerpot: "pet-flowerpot"
        case .gnome: "pet-gnome"
        case .leaves: "pet-leaves"
        case .crow: "pet-crow"
        case .sandcastle: "pet-sandcastle"
        case .crab: "pet-crab"
        case .beachBall: "pet-beach-ball"
        case .cone: "pet-cone"
        case .trashCan: "pet-trash-can"
        case .seagull: "pet-seagull"
        }
    }
}
