import CoreGraphics

/// The rules of Pasha's run: he runs by himself, jumps over what's in his way and catches
/// balls. No drawing and no clock in here: whoever shows it says how much time went by.
///
/// Lengths are in points of a world `worldWidth` wide, whatever the size of the notch, so a run
/// is as hard in a small notch as in a large one. Heights count up from the ground.
struct PashaRunGame: Sendable {
    /// `won`: he got to his house, the end of a level.
    enum Phase: Equatable, Sendable { case ready, running, paused, over, won }

    struct Treat: Equatable, Sendable {
        enum Kind: Sendable { case ball, bone }

        let id: Int
        let kind: Kind
        let x: CGFloat
        /// Its middle.
        let y: CGFloat
        /// When he caught it (`time`); it's drawn a moment longer.
        var caughtAt: Double?
    }

    // MARK: - Measures

    static let worldWidth: CGFloat = 640
    /// Pasha's square frame.
    static let pashaHeight: CGFloat = 76
    /// His middle, from the left edge.
    static let pashaX: CGFloat = 112
    /// Things appear this far ahead of him, just past the right edge.
    static let horizon = worldWidth - pashaX + 40

    static let jumpSpeed: CGFloat = 460
    /// Pulls him down; while he goes up with the jump held, only `heldGravity` does.
    static let gravity: CGFloat = 1750
    static let heldGravity: CGFloat = 1020
    /// A jump asked for this short a while before he lands still counts.
    static let jumpMemory = 0.12
    /// After the end, presses are the jump that came too late, not a wish to play again. The end
    /// is drawn for as long.
    static let restartDelay = 0.5
    /// From the finish line to where he stands still, and on to the middle of his house.
    static let stoppingDistance: CGFloat = 150
    static let houseDistance: CGFloat = stoppingDistance + 88

    static let pointsPerBall = 10
    static let pointsPerBone = 30
    static let distancePerPoint: CGFloat = 40
    static let ballSize: CGFloat = 20
    static let fadeSeconds = 0.25

    static func score(distance: CGFloat, balls: Int, bones: Int) -> Int {
        Int(max(0, distance) / distancePerPoint) + balls * pointsPerBall + bones * pointsPerBone
    }

    /// The part of him that bumps into things: not his tail, his nose or his ears.
    static func body(x: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: x - pashaHeight * 0.2, y: height + 3, width: pashaHeight * 0.5, height: pashaHeight * 0.52)
    }

    // MARK: - State

    let course: Course
    private(set) var phase: Phase = .ready
    /// Seconds played, pauses left out.
    private(set) var time: Double = 0
    private(set) var distance: CGFloat = 0
    /// His paws, above the ground.
    private(set) var height: CGFloat = 0
    /// Upwards.
    private(set) var velocity: CGFloat = 0
    private(set) var isJumping = false
    private(set) var hurdles: [Hurdle] = []
    private(set) var treats: [Treat] = []
    private(set) var ballsCaught = 0
    private(set) var bonesCaught = 0
    /// Every ball laid out so far; at a level's end, all it had.
    private(set) var ballsLaid = 0
    private(set) var bonesLaid = 0
    /// Where a level ends, once it's in sight.
    private(set) var finish: CGFloat?
    /// When he last came down, and where: his stride starts over there.
    private(set) var landedAt: Double?
    private(set) var strideStart: CGFloat = 0
    /// Seconds since he bumped into something or crossed the finish line.
    private(set) var sinceEnd: Double = 0
    /// How fast he still is, slowing down in front of his house.
    private var coasting: CGFloat = 0
    private var finishSpeed: CGFloat = 0

    private var isHolding = false
    /// The highest point of this jump, for how far down he is.
    private var peak: CGFloat = 0
    private var jumpAskedAt: Double?
    private var nextBeatX: CGFloat
    private var beatsLaid = 0
    /// Beats still to come before any comes again.
    private var bag: [Beat] = []
    private var bagTheme: Theme?
    private var lastBeat: Beat?
    private var nextID = 0
    private var dice: Dice

    /// A level is laid out the same every time; an endless run by `seed`.
    init(course: Course = .endless, seed: UInt64 = .random(in: .min ... .max)) {
        self.course = course
        if case .level(let index) = course { dice = Dice(state: UInt64(index) + 1) } else { dice = Dice(state: seed) }
        // Time to find the key first.
        nextBeatX = Self.horizon + 120
    }

    var score: Int { Self.score(distance: distance, balls: ballsCaught, bones: bonesCaught) }
    var theme: Theme { Self.theme(of: course, after: time) }

    var speed: CGFloat {
        switch phase {
        case .over: 0
        case .won: coasting
        case .ready, .running, .paused: Self.speed(of: course, after: time)
        }
    }

    /// How far through a level he is, 0 to 1.
    var progress: Double {
        guard case .level(let index) = course else { return 0 }
        if let finish { return finish > 0 ? Double(min(1, distance / finish)) : 1 }
        // Its end isn't laid out yet: by the beats, up to there.
        let laid = Double(beatsLaid) / Double(Self.levels[index].length)
        return laid * Double(distance / max(1, nextBeatX))
    }

    var stars: Int { phase == .won ? Self.stars(balls: ballsCaught, of: ballsLaid, bones: bonesCaught) : 0 }

    /// Nothing moves any more, so nothing has to be drawn again.
    var isStill: Bool {
        switch phase {
        case .ready, .paused: true
        case .running: false
        case .over, .won: height == 0 && coasting == 0 && sinceEnd >= Self.restartDelay
        }
    }

    /// How far through a jump he is, 0 to 1: half way at the top, however high it is.
    var jumpPhase: Double {
        guard isJumping else { return 0 }
        if velocity > 0 { return Double(0.5 * (1 - velocity / Self.jumpSpeed)) }
        guard peak > 0 else { return 0.5 }
        return Double(0.5 + 0.5 * min(1, ((peak - height) / peak).squareRoot()))
    }

    // MARK: - Playing

    /// The jump key or the mouse button went down. Starts, resumes or plays again too; true
    /// when it did something.
    @discardableResult
    mutating func press() -> Bool {
        switch phase {
        case .ready:
            phase = .running
        case .paused:
            phase = .running
        case .running:
            isHolding = true
            if isJumping { jumpAskedAt = time } else { jump() }
        case .over, .won:
            guard isStill else { return false }
            self = PashaRunGame(course: course, seed: dice.next())
            phase = .running
        }
        return true
    }

    /// The key or button went up: a jump still rising is cut short.
    mutating func release() {
        isHolding = false
    }

    mutating func pause() {
        guard phase == .running else { return }
        phase = .paused
        isHolding = false
        jumpAskedAt = nil
    }

    /// Lets `seconds` go by, in steps short enough that he can't pass through anything and that
    /// a jump is as high on a 60 Hz display as on a 120 Hz one.
    mutating func advance(by seconds: Double) {
        let longest = 1.0 / 120
        var left = seconds
        while left > 0, !isStill {
            let step = min(left, longest)
            left -= step
            self.step(step)
        }
    }

    private mutating func step(_ dt: Double) {
        guard phase == .running else {
            // Bumped: he only comes down. Home: he runs out too.
            sinceEnd += dt
            distance += coasting * CGFloat(dt)
            if let finish, coasting > 0 {
                // Slows evenly, to stand still just there.
                let left = finish + Self.stoppingDistance - distance
                let slowing = finishSpeed * finishSpeed / (2 * Self.stoppingDistance)
                coasting = left > 0.5 ? min(coasting, (2 * slowing * left).squareRoot()) : 0
            }
            fall(dt)
            return
        }
        time += dt
        distance += speed * CGFloat(dt)
        fall(dt)
        if !isJumping, let asked = jumpAskedAt {
            jumpAskedAt = nil
            if time - asked <= Self.jumpMemory { jump() }
        }
        layCourse()
        catchTreats()
        let body = Self.body(x: distance, height: height)
        if hurdles.contains(where: { $0.solid(at: distance).intersects(body) }) {
            phase = .over
            isHolding = false
        } else if let finish, distance >= finish {
            finishSpeed = speed
            coasting = finishSpeed
            phase = .won
            isHolding = false
        }
    }

    private mutating func jump() {
        isJumping = true
        velocity = Self.jumpSpeed
        peak = 0
    }

    private mutating func fall(_ dt: Double) {
        guard isJumping else { return }
        let dt = CGFloat(dt)
        let pull = velocity > 0 && isHolding ? Self.heldGravity : Self.gravity
        height += velocity * dt - pull * dt * dt / 2
        velocity -= pull * dt
        peak = max(peak, height)
        guard height <= 0, velocity < 0 else { return }
        height = 0
        velocity = 0
        isJumping = false
        landedAt = time
        strideStart = distance
    }

    private mutating func catchTreats() {
        // All of him catches, nose and ears too.
        let reach = Self.pashaHeight * 0.42 + Self.ballSize / 2
        for index in treats.indices where treats[index].caughtAt == nil {
            let treat = treats[index]
            guard abs(treat.x - distance) < reach,
                  treat.y > height - Self.ballSize / 2, treat.y < height + Self.pashaHeight * 0.7 + Self.ballSize / 2
            else { continue }
            treats[index].caughtAt = time
            switch treat.kind {
            case .ball: ballsCaught += 1
            case .bone: bonesCaught += 1
            }
        }
    }

    // MARK: - The course

    /// Puts up what comes into view, and takes down what he has left behind.
    private mutating func layCourse() {
        let behind = distance - Self.pashaX - 60
        hurdles.removeAll { $0.place(at: distance).x < behind }
        treats.removeAll { $0.x < behind || $0.caughtAt.map { time - $0 > Self.fadeSeconds } == true }
        while finish == nil, nextBeatX <= distance + Self.horizon + 60 {
            if case .level(let index) = course, beatsLaid == Self.levels[index].length {
                finish = nextBeatX
                return
            }
            let speed = Self.speed(of: course, after: time)
            let beat = takeBeat()
            var last = nextBeatX
            for part in beat.parts(speed: speed) {
                last = nextBeatX + part.dx
                hurdles.append(Hurdle(id: takeID(), kind: part.kind, motion: part.motion, x: last))
            }
            var gap = Self.gap(speed: speed, roll: dice.unit())
            var hasBone = false
            if case .level(let index) = course, Self.boneBeats(of: Self.levels[index].length).contains(beatsLaid) {
                hasBone = true
                gap = speed * Self.boneGap
            }
            layTreats(for: beat, from: nextBeatX, to: last, gap: gap, speed: speed, hasBone: hasBone)
            nextBeatX = last + gap
            beatsLaid += 1
        }
    }

    /// The next beat, never the same twice running.
    private mutating func takeBeat() -> Beat {
        // Somewhere else, other things come up.
        if bag.isEmpty || bagTheme != theme {
            bagTheme = theme
            switch course {
            case .level(let index): bag = Self.levels[index].beats
            case .endless: bag = Self.endlessBeats(in: theme, after: time)
            }
        }
        let others = bag.indices.filter { bag[$0] != lastBeat }
        let index = others.isEmpty ? dice.roll(bag.count) : others[dice.roll(others.count)]
        let beat = bag.remove(at: index)
        lastBeat = beat
        return beat
    }

    private mutating func layTreats(for beat: Beat, from start: CGFloat, to end: CGFloat, gap: CGFloat, speed: CGFloat, hasBone: Bool) {
        let parts = beat.parts(speed: speed)
        let middle = (start + end) / 2
        let passedBelow = hurdles.last?.isPassedBelow == true
        if passedBelow {
            // Along the ground: running on is right.
            for index in 0..<4 { add(.ball, middle + CGFloat(index) * 32 - 48, 22) }
        } else if parts.count == 1 || end - start < 100, dice.roll(3) < 2 {
            // An arc over it: jumping it well catches them.
            let top = max(76, (parts.map(\.kind.size.height).max() ?? 0) + 46)
            for (dx, dy) in [(-46, -16), (0, 0), (46, -16)] as [(CGFloat, CGFloat)] { add(.ball, middle + dx, top + dy) }
        }
        // On the way to the next one, sometimes.
        let ahead = end + gap * 0.55, roll = dice.roll(8)
        if hasBone { return add(.bone, end + gap * 0.5, Self.levelBoneHeight) }
        switch roll {
        case ..<3 where !passedBelow:
            for index in 0..<3 { add(.ball, ahead + CGFloat(index) * 32 - 32, 22) }
        case 5 where course == .endless && gap > speed * 1.55, 6 where course == .endless && gap > speed * 1.55:
            // Worth a jump of its own, with room to land before what comes next.
            add(.bone, ahead - 20, 112)
        default: break
        }
    }

    private mutating func add(_ kind: Treat.Kind, _ x: CGFloat, _ y: CGFloat) {
        treats.append(Treat(id: takeID(), kind: kind, x: x, y: y))
        switch kind {
        case .ball: ballsLaid += 1
        case .bone: bonesLaid += 1
        }
    }

    private mutating func takeID() -> Int {
        nextID += 1
        return nextID
    }

    /// Random numbers from a seed (SplitMix64), so a test can play the same course twice.
    struct Dice: Sendable {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func unit() -> CGFloat { CGFloat(next() >> 11) / CGFloat(UInt64(1) << 53) }
        mutating func roll(_ sides: Int) -> Int { min(sides - 1, Int(unit() * CGFloat(sides))) }
    }
}
