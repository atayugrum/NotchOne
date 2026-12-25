import CoreGraphics
@testable import NotchOne

/// Finds a way through Pasha's run by trying, going back a little after every bump. It only takes
/// jumps a person can make: each works as well started up to a tenth of a second later.
struct PashaRunPlayer {
    /// A sixtieth of a second, as the display ticks.
    static let frame = 1.0 / 60
    /// How many frames late a jump may start.
    static let slack = 6

    struct Jump: Equatable {
        /// The frame it starts on, and for how many the key is held.
        let frame: Int
        let held: Int
    }

    private let start: PashaRunGame
    private let until: Int
    /// A bone left behind won't do.
    private let wantsBones: Bool
    /// Where he stood: the frame, and the bones he had by then.
    private struct Place: Hashable { let frame: Int, bones: Int }
    private var deadEnds: Set<Place> = []

    /// The jumps that get him to the end of the level, or through `seconds`, with all the bones on
    /// the way if `bones`; nil if there are none.
    static func jumps(in game: PashaRunGame, seconds: Double = 120, bones: Bool = false) -> [Jump]? {
        var player = PashaRunPlayer(start: game, until: Int(seconds / frame), wantsBones: bones)
        return player.solve()
    }

    private init(start: PashaRunGame, until: Int, wantsBones: Bool) {
        self.start = start
        self.until = until
        self.wantsBones = wantsBones
    }

    private mutating func solve() -> [Jump]? {
        var game = start
        game.press()
        // Where he stood on the ground, which choice comes next there, and the jump taken.
        var stack: [(game: PashaRunGame, frame: Int, choice: Int)] = [(game, 0, 0)]
        // Running on first, then the shortest hop up to the longest jump.
        let holds: [Int?] = [nil, 0, 8, 30]
        while let top = stack.last {
            if top.game.phase == .won || top.frame >= until {
                return zip(stack, stack.dropFirst()).compactMap { from, _ in holds[from.choice - 1].map { Jump(frame: from.frame, held: $0) } }
            }
            let place = Place(frame: top.frame, bones: top.game.bonesCaught)
            guard top.choice < holds.count, !deadEnds.contains(place) else {
                deadEnds.insert(place)
                stack.removeLast()
                continue
            }
            stack[stack.count - 1].choice += 1
            var next = top.game, frame = top.frame
            if let held = holds[top.choice] {
                guard worksLate(top.game, held: held) else { continue }
                frame += Self.jump(&next, held: held)
            } else {
                for _ in 0..<2 where next.phase == .running {
                    next.advance(by: Self.frame)
                    frame += 1
                }
            }
            if next.phase != .over, !(wantsBones && Self.hasMissedABone(next)) { stack.append((next, frame, 0)) }
        }
        return nil
    }

    private static func hasMissedABone(_ game: PashaRunGame) -> Bool {
        let ahead = game.treats.filter { $0.kind == .bone && $0.caughtAt == nil && $0.x > game.distance - 45 }.count
        return game.bonesCaught + ahead < game.bonesLaid
    }

    /// Jumps and lands; how many frames that took.
    private static func jump(_ game: inout PashaRunGame, held: Int) -> Int {
        game.press()
        var passed = 0
        repeat {
            if passed == held { game.release() }
            game.advance(by: frame)
            passed += 1
        } while game.phase == .running && game.isJumping
        game.release()
        return passed
    }

    private func worksLate(_ game: PashaRunGame, held: Int) -> Bool {
        for late in [Self.slack / 2, Self.slack] {
            var game = game
            for _ in 0..<late { game.advance(by: Self.frame) }
            guard game.phase == .running else { return game.phase == .won }
            _ = Self.jump(&game, held: held)
            if game.phase == .over || (wantsBones && Self.hasMissedABone(game)) { return false }
        }
        return true
    }
}
