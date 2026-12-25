import Foundation
import Observation

/// Pasha's run in an open notch: the rules, which level it is, and the few things about it that
/// are written beside the picture. Those change a few times a second, not with every frame, so
/// the texts aren't laid out again for each one.
@MainActor
@Observable
final class PashaRun {
    typealias Course = PashaRunGame.Course

    enum Key {
        /// The best score of the endless run.
        static let best = "pashaRunBest"
        /// The stars of each level, in order.
        static let stars = "pashaRunStars"
        /// He earned the cape; his to keep, even if there are more stars to get one day.
        static let cape = "pashaRunCape"
    }

    @ObservationIgnored private(set) var game: PashaRunGame
    private(set) var course: Course
    private(set) var phase: PashaRunGame.Phase = .ready
    private(set) var theme: PashaRunGame.Theme
    private(set) var score = 0
    private(set) var balls = 0
    private(set) var bones = 0
    /// How far through the level he is, 0 to 1, in fiftieths.
    private(set) var progress = 0.0
    private(set) var best: Int
    /// The endless run that just ended beat the best one before it.
    private(set) var isNewBest = false
    /// The most stars got in each level.
    private(set) var stars: [Int]
    /// The stars of the level that was just won.
    private(set) var starsWon = 0
    /// That win got the last of all the stars: the cape is his.
    private(set) var hasWonCape = false

    /// Told when there's something to draw again: whoever draws starts its clock.
    @ObservationIgnored var onWake: (() -> Void)?
    /// Told when a run ends by itself.
    @ObservationIgnored var onEnd: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    /// Without a `course`, the first level not won yet, and the endless run after the last.
    init(course: Course? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stars = Self.savedStars(defaults)
        self.stars = stars
        best = defaults.integer(forKey: Key.best)
        let course = course ?? stars.firstIndex(of: 0).map(Course.level) ?? .endless
        self.course = course
        game = PashaRunGame(course: course)
        theme = PashaRunGame.theme(of: course, after: 0)
        // Every star from before the cape was written down.
        if starsSoFar == Self.starsForCape { defaults.set(true, forKey: Key.cape) }
    }

    /// One for each level, whatever was saved.
    private static func savedStars(_ defaults: UserDefaults) -> [Int] {
        let saved = (defaults.array(forKey: Key.stars) as? [Int] ?? []).map { min(3, max(0, $0)) }
        let count = PashaRunGame.levels.count
        return Array((saved + Array(repeating: 0, count: count)).prefix(count))
    }

    var isRunning: Bool { phase == .running }
    /// Between runs, another level can be picked.
    var isPicking: Bool { phase == .ready || phase == .over || phase == .won }

    // MARK: - The cape

    static let starsForCape = PashaRunGame.levels.count * 3
    var starsSoFar: Int { stars.reduce(0, +) }

    /// All the stars there are earn him a superhero's cape.
    static func hasCape(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: Key.cape) || savedStars(defaults).reduce(0, +) == starsForCape
    }

    var hasCape: Bool { Self.hasCape(defaults) }

    func putCapeOn() { defaults.set(PetAccessory.cape.rawValue, forKey: SettingsKey.petAccessory) }

    static let courses: [Course] = PashaRunGame.levels.indices.map(Course.level) + [.endless]

    /// A level opens once the one before it is won; the endless run always is.
    func isOpen(_ course: Course) -> Bool {
        guard case .level(let index) = course else { return true }
        return index == 0 || stars[index - 1] > 0
    }

    /// Gets `course` ready to start.
    func pick(_ course: Course) {
        guard isPicking, isOpen(course) else { return }
        self.course = course
        game = PashaRunGame(course: course)
        publish()
        onWake?()
    }

    /// The next open one to the right or left.
    func pickNeighbour(forward: Bool) {
        guard isPicking, let index = Self.courses.firstIndex(of: course) else { return }
        let others = forward ? Array(Self.courses[(index + 1)...]) : Self.courses[..<index].reversed()
        if let next = others.first(where: isOpen) { pick(next) }
    }

    func press() {
        // Home: on to the next level, which waits for a press of its own.
        if phase == .won, let index = Self.courses.firstIndex(of: course), index + 1 < Self.courses.count {
            if game.isStill { pick(Self.courses[index + 1]) }
            return
        }
        guard game.press() else { return }
        stayLonger()
        publish()
        onWake?()
    }

    func release() { game.release() }

    func pause() {
        game.pause()
        publish()
    }

    func advance(by seconds: Double) {
        game.advance(by: seconds)
        publish()
    }

    private func publish() {
        if game.score != score { score = game.score }
        if game.ballsCaught != balls { balls = game.ballsCaught }
        if game.bonesCaught != bones { bones = game.bonesCaught }
        if game.theme != theme { theme = game.theme }
        var progress = (game.progress * 50).rounded(.down) / 50
        // An estimate until the end is in sight: it never goes back.
        if phase == .running || phase == .paused || (phase == .over && game.phase == .over) { progress = max(progress, self.progress) }
        if progress != self.progress { self.progress = progress }
        guard game.phase != phase else { return }
        phase = game.phase
        isNewBest = false
        hasWonCape = false
        switch phase {
        case .over:
            // Read again: a notch on another display may have a run of its own.
            best = max(best, defaults.integer(forKey: Key.best))
            if course == .endless, score > best {
                isNewBest = true
                best = score
                defaults.set(best, forKey: Key.best)
            }
            onEnd?()
        case .won:
            starsWon = game.stars
            stars = zip(stars, Self.savedStars(defaults)).map(max)
            if case .level(let index) = course, starsWon > stars[index] {
                stars[index] = starsWon
                defaults.set(stars, forKey: Key.stars)
                if starsSoFar == Self.starsForCape, !defaults.bool(forKey: Key.cape) {
                    hasWonCape = true
                    defaults.set(true, forKey: Key.cape)
                }
            }
            onEnd?()
        case .ready, .running, .paused: break
        }
    }

    /// Pasha on a visit of his own doesn't walk out of the notch in the middle of a run.
    private func stayLonger(now: Date = Date()) {
        let until = defaults.double(forKey: SettingsKey.petVisitUntil)
        guard PetLogic.isVisiting(until: until, now: now), until < now.timeIntervalSince1970 + 120 else { return }
        defaults.set(now.timeIntervalSince1970 + 300, forKey: SettingsKey.petVisitUntil)
    }
}
