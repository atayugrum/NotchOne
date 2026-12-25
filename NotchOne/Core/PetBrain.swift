import CoreGraphics
import Foundation

/// Where the pet lives.
enum PetHome: String, CaseIterable, Identifiable, Sendable {
    /// In the closed notch: he peeks out under it now and then, when nothing else is there.
    case notch
    /// Out on the screen: it walks along the bottom and can be picked up.
    case screen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notch: String(localized: "In the notch")
        case .screen: String(localized: "Around the screen")
        }
    }
}

/// Pure rules for the notch's pet.
enum PetLogic {
    /// The index of the frame nearest `point` (0 away when it's inside one), or nil for none.
    static func nearest(to point: CGPoint, in frames: [CGRect]) -> Int? {
        func distance(_ frame: CGRect) -> CGFloat {
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            return dx * dx + dy * dy
        }
        return frames.indices.min { distance(frames[$0]) < distance(frames[$1]) }
    }

    /// Where the Pasha on the screen sits to hand over to the one peeking out of the notch:
    /// under the notch, in the middle, as his window's origin (paws at the bottom) and the
    /// scale he is there.
    static func seat(under notch: CGRect, petSize: CGFloat) -> (origin: CGPoint, scale: CGFloat) {
        let height = EarLayout.petHeight
        let bottom = notch.minY - EarLayout.petDrop + (EarLayout.petDrop - height) / 2
        return (CGPoint(x: notch.midX - petSize / 2, y: bottom), height / petSize)
    }

    /// No keyboard or mouse for this long and the pet lies down for a nap.
    static let napAfter: TimeInterval = 120

    static func isNapping(idleSeconds: TimeInterval) -> Bool {
        idleSeconds >= napAfter
    }

    /// What a pet out on the screen does next.
    enum Move: Equatable, CaseIterable {
        case walk, fidget, sit
        /// Dashing back and forth for no reason.
        case zoomies
        /// Chasing a butterfly.
        case butterfly
        /// A hop on the spot.
        case hop
        /// A happy wiggle.
        case dance
        /// A short nap, even with you around.
        case snooze
        /// Bowing at the pointer: play with me.
        case bow
    }

    /// Mostly walking and fidgeting, now and then something of his own. `roll` is 0..<1.
    static func move(roll: Double) -> Move {
        switch roll {
        case ..<0.34: .walk
        case ..<0.52: .fidget
        case ..<0.64: .sit
        case ..<0.71: .zoomies
        case ..<0.77: .butterfly
        case ..<0.84: .hop
        case ..<0.91: .dance
        case ..<0.95: .snooze
        default: .bow
        }
    }

    /// The same with Reduce Motion on: he stays where he is, and doesn't dash or hop about.
    static func calm(_ move: Move) -> Move {
        switch move {
        case .walk, .zoomies, .butterfly, .hop, .dance, .bow: .sit
        case .fidget, .sit, .snooze: move
        }
    }

    /// Something Pasha would like, said now and then in a small bubble.
    enum Wish: Equatable, CaseIterable {
        case food, water, play, rest
    }

    /// The bubble's words.
    static func text(for wish: Wish) -> String {
        switch wish {
        case .food: String(localized: "I'm hungry…")
        case .water: String(localized: "I'm thirsty…")
        case .play: String(localized: "Play with me?")
        case .rest: String(localized: "Time for a little break?")
        }
    }

    /// At most one wish this often.
    static let wishGap: TimeInterval = 30 * 60
    /// An hour at the Mac without a break and he suggests one.
    static let breakAfter: TimeInterval = 60 * 60
    /// He asks to play when nobody has played with him for this long.
    static let playAfter: TimeInterval = 90 * 60

    /// What he'd ask for now, if anything: rarely, and only for something he really lacks.
    static func wish(hasFood: Bool, hasWater: Bool, sincePlay: TimeInterval, workingFor: TimeInterval, sinceLastWish: TimeInterval) -> Wish? {
        guard sinceLastWish >= wishGap else { return nil }
        if !hasFood { return .food }
        if !hasWater { return .water }
        if workingFor >= breakAfter { return .rest }
        if sincePlay >= playAfter { return .play }
        return nil
    }

    /// Somewhere 80–400 points away, kept between `minX` and `maxX`, turning back at an edge.
    static func walkTarget(from x: CGFloat, minX: CGFloat, maxX: CGFloat, distanceRoll: Double, leftward: Bool) -> CGFloat {
        guard maxX > minX else { return minX }
        let distance = 80 + 320 * CGFloat(distanceRoll)
        let wanted = leftward ? x - distance : x + distance
        let turned = wanted < minX || wanted > maxX ? (leftward ? x + distance : x - distance) : wanted
        return min(max(turned, minX), maxX)
    }

    /// Walking speed, points per second.
    static let walkSpeed: CGFloat = 70
    /// Fall acceleration, points per second squared.
    static let gravity: CGFloat = 2400

    /// One step of a fall: the new height and speed, stopping on `ground`.
    static func fall(y: CGFloat, speed: CGFloat, ground: CGFloat, dt: CGFloat) -> (y: CGFloat, speed: CGFloat, landed: Bool) {
        let newSpeed = speed + gravity * dt
        let newY = y - newSpeed * dt
        return newY <= ground ? (ground, 0, true) : (newY, newSpeed, false)
    }

    /// Where a thrown toy lands on the lawn `range`: anywhere at least `gap` away from where
    /// he stands, so it's a different place each time. `roll` is 0..<1.
    static func landing(from x: CGFloat, in range: ClosedRange<CGFloat>, gap: CGFloat, roll: Double) -> CGFloat {
        let low = range.lowerBound, high = range.upperBound
        let left = max(0, (x - gap) - low)
        let right = max(0, high - (x + gap))
        guard left + right > 0 else { return x < (low + high) / 2 ? high : low }
        let pick = CGFloat(roll) * (left + right)
        return pick < left ? low + pick : x + gap + (pick - left)
    }

    /// A throw across the screen: a random way (more often towards the open side) and a
    /// random strength, so the toy lands somewhere new. Rolls are 0..<1.
    static func throwSpeed(roomLeft: CGFloat, roomRight: CGFloat, wayRoll: Double, strengthRoll: Double, liftRoll: Double) -> (vx: CGFloat, vy: CGFloat) {
        let total = max(1, roomLeft + roomRight)
        let rightward = wayRoll < Double(roomRight / total)
        let strength = 320 + 760 * CGFloat(strengthRoll)
        return ((rightward ? 1 : -1) * strength, 420 + 600 * CGFloat(liftRoll))
    }

    /// He pops into the notch of his own accord now and then: not within this long of the last
    /// visit, and then only sometimes.
    static let visitGap: TimeInterval = 15 * 60

    /// Whether to go into the notch for a while now. More likely when he's sleepy (you're
    /// away). `roll` is 0..<1.
    static func wantsVisit(sinceLastVisit: TimeInterval, napping: Bool, roll: Double) -> Bool {
        guard sinceLastVisit >= visitGap else { return false }
        return roll < (napping ? 0.5 : 0.08)
    }

    /// How long a visit lasts. `roll` is 0..<1.
    static func visitLength(roll: Double) -> TimeInterval {
        3 * 60 + roll * 9 * 60
    }

    /// He's in the notch on a visit of his own (not sent there), until `until`.
    static func isVisiting(until: Double, now: Date) -> Bool {
        until > now.timeIntervalSince1970
    }

    /// Running speed, points per second.
    static let runSpeed: CGFloat = 230

    /// The upward speed that just reaches `height` points above.
    static func leapSpeed(height: CGFloat) -> CGFloat {
        (2 * gravity * max(0, height)).squareRoot()
    }

    /// How long a balloon ride up to or down from the notch takes: unhurried, but not slow.
    static func floatSeconds(distance: CGFloat) -> Double {
        min(3.2, max(1.4, Double(abs(distance)) / 480))
    }

    /// How far into the jump's pictures a leap is now, 0 to 1: launching while he rises fast,
    /// stretched toward the top, tucked over it, reaching for the ground on the way down.
    /// `speed` is upward, `launch` the speed it started with. Crouched (0) before it and
    /// landed (1) after it are for whoever leaps him to say.
    static func leapPhase(speed: CGFloat, launch: CGFloat) -> Double {
        guard launch > 0 else { return 0 }
        let rise = min(1, max(-1, Double(speed / launch)))
        return 0.55 - 0.35 * rise
    }

    /// How fast a walk or run has to play for his paws to stay put on the ground at `speed`
    /// points a second, for a Pasha `height` points tall; 1 for anything done on the spot.
    static func gaitRate(_ animation: PetAnimation, speed: CGFloat, height: CGFloat) -> Double {
        guard let stride = animation.stride, height > 0, speed > 0 else { return 1 }
        return Double(speed / (stride * height)) * animation.cycleSeconds
    }

    /// The day you met counts as day one.
    static func daysTogether(since met: Date, now: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: met), to: calendar.startOfDay(for: now)).day ?? 0
        return max(1, days + 1)
    }

    /// Days worth a little party: the first week, a month, a hundred days, and every year.
    static func isMilestone(day: Int) -> Bool {
        [7, 30, 100, 200, 300].contains(day) || (day > 1 && (day - 1) % 365 == 0)
    }

    /// A meeting starting in the next three minutes (and not already started).
    static func meetingSoon(start: Date, now: Date) -> Bool {
        let wait = start.timeIntervalSince(now)
        return wait > 0 && wait <= 180
    }

    /// Below this, on battery, he's tired.
    static let tiredBelow = 15

    static func isTired(percent: Int?, pluggedIn: Bool?) -> Bool {
        guard let percent, pluggedIn == false else { return false }
        return percent <= tiredBelow
    }

    /// A thrown toy, y pointing up.
    struct Toss: Equatable {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
    }

    /// One step of a thrown toy: it bounces off the floor and the screen's sides, losing speed
    /// each time, and rests when it has almost none left.
    static func bounce(_ toss: Toss, ground: CGFloat, minX: CGFloat, maxX: CGFloat, dt: CGFloat) -> (toss: Toss, resting: Bool) {
        var next = toss
        next.vy -= gravity * dt
        next.x += next.vx * dt
        next.y += next.vy * dt
        if next.x < minX {
            next.x = minX
            next.vx = -next.vx * 0.6
        } else if next.x > maxX {
            next.x = maxX
            next.vx = -next.vx * 0.6
        }
        if next.y <= ground {
            next.y = ground
            next.vy = abs(next.vy) < 160 ? 0 : -next.vy * 0.45
            next.vx *= next.vy == 0 ? 0.9 : 0.75
        }
        let resting = next.y == ground && next.vy == 0 && abs(next.vx) < 12
        return (next, resting)
    }

    /// Seconds between two plays of the idle or sleep cycle; still in between.
    static func pause(napping: Bool, roll: Double) -> Double {
        napping ? 4 + 2 * roll : 2.5 + 3.5 * roll
    }
}

/// What the pet is doing right now. It only animates for a moment now and then, and holds
/// still in between, so it costs next to nothing.
@MainActor
@Observable
final class PetBrain {
    private(set) var animation: PetAnimation = .idle
    private(set) var started = Date()
    private(set) var isPlaying = false

    /// Pasha in the notch says what he'd like here (a message under the notch).
    @ObservationIgnored var onWish: ((PetLogic.Wish) -> Void)?
    @ObservationIgnored var care: PashaCare?
    @ObservationIgnored private var since = Date()

    /// One pet for every notch that shows it: the first to appear starts it, the last to go stops it.
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var life: Task<Void, Never>?

    /// True while the pet's timer runs.
    var isAlive: Bool { life != nil }

    func appeared() {
        viewers += 1
        guard viewers == 1 else { return }
        life = Task { [weak self] in await self?.live() }
    }

    func disappeared() {
        viewers = max(0, viewers - 1)
        guard viewers == 0 else { return }
        life?.cancel()
        life = nil
        isPlaying = false
    }

    private func live() async {
        #if DEBUG
        if let mood = UserDefaults.standard.string(forKey: "debugPetMood"),
           let row = Int(mood).flatMap(PetAnimation.init(rawValue:)) {
            animation = row
            started = Date()
            isPlaying = true
            return
        }
        #endif
        since = Date()
        while !Task.isCancelled {
            let idle = Self.idleSeconds()
            let napping = PetLogic.isNapping(idleSeconds: idle)
            if !napping, Date().timeIntervalSince(since) > 120, let wish = care?.nextWish(idleSeconds: idle) {
                onWish?(wish)
            }
            await play(napping ? .sleep : .idle)
            try? await Task.sleep(for: .seconds(PetLogic.pause(napping: napping, roll: .random(in: 0..<1))))
        }
    }

    private func play(_ next: PetAnimation) async {
        animation = next
        started = Date()
        isPlaying = true
        try? await Task.sleep(for: .seconds(PetSheet.duration(of: next)))
        isPlaying = false
    }

    /// Seconds since the last key press, click or mouse move anywhere.
    static func idleSeconds() -> TimeInterval {
        let state = CGEventSourceStateID.combinedSessionState
        if let any = CGEventType(rawValue: ~0) {
            return CGEventSource.secondsSinceLastEventType(state, eventType: any)
        }
        let kinds: [CGEventType] = [.mouseMoved, .keyDown, .leftMouseDown, .scrollWheel]
        return kinds.map { CGEventSource.secondsSinceLastEventType(state, eventType: $0) }.min() ?? 0
    }
}

/// Tells petting from passing by: the pointer rubbing back and forth over the pet.
struct PettingDetector {
    /// Direction changes within `window` seconds that count as petting.
    static let strokes = 3
    static let window: TimeInterval = 1.2

    private var lastX: CGFloat?
    private var direction = 0
    private var turns: [TimeInterval] = []

    /// Feed pointer positions; true once it has been rubbed enough, then it starts counting again.
    mutating func moved(to x: CGFloat, at time: TimeInterval) -> Bool {
        guard let lastX else {
            self.lastX = x
            return false
        }
        let dx = x - lastX
        guard abs(dx) >= 2 else { return false }
        self.lastX = x
        let now = dx > 0 ? 1 : -1
        if direction != 0, now != direction { turns.append(time) }
        direction = now
        turns.removeAll { time - $0 > Self.window }
        guard turns.count >= Self.strokes else { return false }
        turns.removeAll()
        return true
    }
}

/// What you chose Pasha to wear (Settings → Appearance), when the weather doesn't decide.
enum PetAccessory: String, CaseIterable, Identifiable, Sendable {
    case none, bandana, bowTie
    /// Earned in his run.
    case cape

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: String(localized: "Nothing")
        case .bandana: String(localized: "Bandana")
        case .bowTie: String(localized: "Bow tie")
        case .cape: String(localized: "Cape")
        }
    }

    var outfit: PetOutfit? {
        switch self {
        case .none: nil
        case .bandana: .bandana
        case .bowTie: .bowTie
        case .cape: .cape
        }
    }
}

/// The weather in his garden.
enum PetSky: Equatable, Sendable {
    case fair, rain, snow
}

/// Things put out in the garden for a special time.
enum PetDecoration: String, CaseIterable, Sendable {
    case tree, cake, pumpkin, gift, snowman, bunting

    var art: String { "pet-\(rawValue)" }
}

extension PetLogic {
    static func sky(_ condition: WeatherCondition?) -> PetSky {
        switch condition {
        case .snow, .snowShowers: .snow
        case .rain, .rainShowers, .drizzle, .freezingDrizzle, .freezingRain, .thunderstorm: .rain
        default: .fair
        }
    }

    /// What he wears: the cape he earned, whatever the day; a party hat on a special one, then
    /// whatever the weather calls for (a raincoat in the rain, a beanie and scarf in snow or real
    /// cold, sunglasses on a warm sunny day), else what you chose.
    static func outfit(condition: WeatherCondition?, temperature: Double?, isDay: Bool,
                       celebrating: Bool, dressForWeather: Bool, accessory: PetAccessory) -> PetOutfit? {
        if accessory == .cape { return .cape }
        if celebrating { return .partyHat }
        if dressForWeather {
            switch sky(condition) {
            case .rain: return .raincoat
            case .snow: return .winter
            case .fair:
                if let temperature, temperature <= 3 { return .winter }
                if isDay, let temperature, temperature >= 24, condition == .clear || condition == .mainlyClear { return .sunglasses }
            }
        }
        return accessory.outfit
    }

    /// What's out in the garden on `date`: a tree over the new year, a pumpkin at the end of
    /// October, a snowman when it snows, a cake, a present and bunting on a day worth celebrating.
    static func decorations(on date: Date, celebrating: Bool, sky: PetSky, calendar: Calendar = .current) -> [PetDecoration] {
        let parts = calendar.dateComponents([.month, .day], from: date)
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        var result: [PetDecoration] = []
        if (month == 12 && day >= 10) || (month == 1 && day <= 6) { result.append(.tree) }
        if month == 10 && day >= 24 { result.append(.pumpkin) }
        if sky == .snow { result.append(.snowman) }
        if celebrating { result += [.cake, .gift, .bunting] }
        if month == 12 && day == 31 || month == 1 && day == 1 { result.append(.bunting) }
        return Array(NSOrderedSet(array: result).array.compactMap { $0 as? PetDecoration })
    }

    /// A day to celebrate: a milestone together, or the yearly day you met.
    static func isCelebrating(daysTogether: Int?) -> Bool {
        guard let days = daysTogether else { return false }
        return isMilestone(day: days)
    }
}
