import CoreGraphics

/// What a run is made of: the obstacles and how they move, the beats they come in, the levels.
extension PashaRunGame {
    /// Where a run goes through: his garden by day or night or in the weather, or further off.
    enum Theme: CaseIterable, Sendable { case day, night, rain, snow, park, beach, forest, city }

    enum Obstacle: CaseIterable, Sendable {
        case bowl, food, duck, pumpkin, gift, chicken, teddy, toyBox, cake, bed, snowman, tree, frisbee
        case hedgehog, log, flowerpot, gnome, leaves, crow, sandcastle, crab, beachBall, cone, trashCan, seagull

        var size: CGSize {
            switch self {
            case .bowl: CGSize(width: 40, height: 22)
            case .food: CGSize(width: 40, height: 23)
            case .duck: CGSize(width: 32, height: 31)
            case .pumpkin: CGSize(width: 35, height: 32)
            case .gift: CGSize(width: 34, height: 33)
            case .chicken: CGSize(width: 20, height: 40)
            case .teddy: CGSize(width: 32, height: 39)
            case .toyBox: CGSize(width: 42, height: 40)
            case .cake: CGSize(width: 38, height: 42)
            case .bed: CGSize(width: 72, height: 39)
            case .snowman: CGSize(width: 38, height: 48)
            case .tree: CGSize(width: 45, height: 59)
            case .frisbee: CGSize(width: 44, height: 22)
            case .hedgehog: CGSize(width: 46, height: 37)
            case .log: CGSize(width: 54, height: 37)
            case .flowerpot: CGSize(width: 30, height: 46)
            case .gnome: CGSize(width: 32, height: 49)
            case .leaves: CGSize(width: 52, height: 32)
            case .crow: CGSize(width: 46, height: 37)
            case .sandcastle: CGSize(width: 47, height: 49)
            case .crab: CGSize(width: 46, height: 36)
            case .beachBall: CGSize(width: 39, height: 39)
            case .cone: CGSize(width: 38, height: 41)
            case .trashCan: CGSize(width: 40, height: 46)
            case .seagull: CGSize(width: 46, height: 38)
            }
        }
    }

    enum Motion: Equatable, Sendable {
        case still
        /// Rolls towards him along the ground.
        case rolling
        /// Comes towards him on its own feet.
        case walking
        /// Hops on the spot: down as he gets there, so he jumps it, or `up`, so he runs under it.
        case hopping(up: Bool)
        /// Flies towards him, low (he jumps it) or `up` high (he had better not jump).
        case flying(up: Bool)
    }

    struct Hurdle: Equatable, Sendable {
        let id: Int
        let kind: Obstacle
        let motion: Motion
        /// Where he meets its middle, as a distance from the start.
        let x: CGFloat

        /// How much faster than the ground one that comes by itself comes at him.
        private var approach: CGFloat {
            switch motion {
            case .walking: 0.2
            case .rolling: 0.4
            case .flying: 0.6
            case .still, .hopping: 0
            }
        }

        /// The middle of its foot once he has come `distance` far. It goes by how far he has
        /// come, not by the clock: whatever his speed, he meets it at `x`.
        func place(at distance: CGFloat) -> CGPoint {
            let along = x + (x - distance) * approach
            switch motion {
            case .still, .walking, .rolling: return CGPoint(x: along, y: 0)
            case .hopping(let up):
                let turn = (x - distance) / 270 + (up ? 0.5 : 0)
                return CGPoint(x: along, y: 64 * abs(sin(turn * .pi)))
            case .flying(let up): return CGPoint(x: along, y: up ? 58 : 14)
            }
        }

        /// The part that counts, a little smaller than it looks.
        func solid(at distance: CGFloat) -> CGRect {
            let size = kind.size, place = place(at: distance)
            return CGRect(x: place.x - size.width * 0.37, y: place.y + size.height * 0.07, width: size.width * 0.74, height: size.height * 0.79)
        }

        /// He gets past it by staying on the ground.
        var isPassedBelow: Bool { motion == .hopping(up: true) || motion == .flying(up: true) }
    }

    /// One thing to deal with: an obstacle, or a few that belong together.
    enum Beat: Equatable, Sendable {
        case one(Obstacle)
        /// Side by side: one long jump.
        case pair(Obstacle, Obstacle)
        /// One after the other: a hop, and right away another.
        case double(Obstacle, Obstacle)
        case rolling(Obstacle)
        case walking(Obstacle)
        case hopping(Obstacle, up: Bool)
        case flying(Obstacle, up: Bool)

        /// Its obstacles, and how far each is past where the beat starts.
        func parts(speed: CGFloat) -> [(kind: Obstacle, motion: Motion, dx: CGFloat)] {
            switch self {
            case .one(let kind): [(kind, .still, 0)]
            case .pair(let first, let second):
                [(first, .still, 0), (second, .still, (first.size.width + second.size.width) / 2 + 2)]
            case .double(let first, let second): [(first, .still, 0), (second, .still, speed * 0.85)]
            case .rolling(let kind): [(kind, .rolling, 0)]
            case .walking(let kind): [(kind, .walking, 0)]
            case .hopping(let kind, let up): [(kind, .hopping(up: up), 0)]
            case .flying(let kind, let up): [(kind, .flying(up: up), 0)]
            }
        }
    }

    /// A level: always the same course, so it can be learnt.
    struct Level: Sendable {
        let theme: Theme
        /// Points a second, at its start and from half a minute on.
        let speed: ClosedRange<CGFloat>
        /// How many beats until Pasha's house.
        let length: Int
        /// What comes up in it. All of it comes once before any of it comes again.
        let beats: [Beat]
    }

    enum Course: Equatable, Sendable {
        case level(Int)
        /// On and on, a little faster all the time.
        case endless
    }

    /// Each is somewhere else, with what's found there.
    static let levels: [Level] = [
        // Short hops.
        Level(theme: .day, speed: 235...265, length: 13, beats: [
            .one(.bowl), .one(.duck), .one(.leaves), .one(.food), .one(.pumpkin), .pair(.bowl, .food),
        ]),
        // Taller ones, and the first that move.
        Level(theme: .park, speed: 245...285, length: 15, beats: [
            .one(.log), .one(.flowerpot), .walking(.hedgehog), .pair(.duck, .duck), .double(.leaves, .duck), .hopping(.duck, up: true), .flying(.crow, up: true),
        ]),
        // Ducks in the rain: over some, under others.
        Level(theme: .rain, speed: 255...300, length: 16, beats: [
            .hopping(.duck, up: true), .hopping(.duck, up: false), .one(.bed), .double(.bowl, .bowl), .pair(.duck, .bowl), .one(.gnome), .one(.teddy),
        ]),
        Level(theme: .forest, speed: 265...315, length: 17, beats: [
            .walking(.hedgehog), .one(.log), .rolling(.pumpkin), .pair(.pumpkin, .leaves), .double(.log, .pumpkin), .one(.gnome), .hopping(.pumpkin, up: true),
        ]),
        Level(theme: .snow, speed: 280...330, length: 18, beats: [
            .one(.snowman), .one(.tree), .pair(.gift, .gift), .rolling(.snowman), .double(.gift, .snowman), .hopping(.gift, up: false), .pair(.snowman, .gift),
        ]),
        Level(theme: .beach, speed: 290...345, length: 19, beats: [
            .flying(.seagull, up: true), .flying(.seagull, up: false), .one(.sandcastle), .walking(.crab), .rolling(.beachBall),
            .hopping(.beachBall, up: true), .double(.crab, .crab), .pair(.sandcastle, .duck),
        ]),
        // A street party.
        Level(theme: .city, speed: 305...365, length: 20, beats: [
            .one(.trashCan), .pair(.cone, .cone), .double(.cone, .trashCan), .one(.cake), .pair(.gift, .cake), .hopping(.gift, up: true),
            .hopping(.chicken, up: false), .flying(.frisbee, up: true), .rolling(.beachBall),
        ]),
        // Home again, with something of everything.
        Level(theme: .night, speed: 325...395, length: 22, beats: [
            .rolling(.pumpkin), .flying(.frisbee, up: true), .flying(.frisbee, up: false), .walking(.hedgehog), .pair(.gnome, .flowerpot), .one(.tree),
            .double(.gift, .toyBox), .hopping(.duck, up: true), .hopping(.duck, up: false), .one(.bed), .pair(.cake, .gift),
        ]),
    ]

    /// The endless run starts with the first level's; after a while, wherever he is, what's
    /// found there comes up, and his own things with it.
    static func endlessBeats(in theme: Theme, after seconds: Double) -> [Beat] {
        guard seconds >= easySeconds else { return levels[0].beats }
        let own: [Beat] = [
            .one(.toyBox), .one(.teddy), .double(.chicken, .duck), .hopping(.teddy, up: true), .flying(.frisbee, up: false), .rolling(.beachBall), .one(.gift),
        ]
        return levels.filter { $0.theme == theme }.flatMap(\.beats) + own
    }
    static let easySeconds = 15.0

    /// The endless run goes everywhere in turn.
    static let themeSeconds = 40.0
    static func theme(of course: Course, after seconds: Double) -> Theme {
        switch course {
        case .level(let index): return levels[index].theme
        case .endless:
            let way: [Theme] = [.day, .park, .night, .beach, .rain, .city, .forest, .snow]
            return way[Int(max(0, seconds) / themeSeconds) % way.count]
        }
    }

    static func speed(of course: Course, after seconds: Double) -> CGFloat {
        let seconds = CGFloat(max(0, seconds))
        switch course {
        case .level(let index):
            let range = levels[index].speed
            return range.lowerBound + (range.upperBound - range.lowerBound) * min(1, seconds / 30)
        case .endless:
            // Quicker by the second for a minute, then slowly on, up to what can still be seen coming.
            return min(560, min(430, 240 + 3 * seconds) + 0.8 * max(0, seconds - 190 / 3))
        }
    }

    /// The way to the next beat: always time to land from the longest jump and see it coming;
    /// `roll` (0 to 1) adds some.
    static func gap(speed: CGFloat, roll: CGFloat) -> CGFloat {
        speed * (1.25 + 0.6 * roll)
    }

    // MARK: - Stars

    /// Every level has this many bones, spread over it. Balls lie on his way; a bone is out of
    /// the way: only a jump held for a moment, just there, gets it.
    static let bonesInLevel = 3
    static let levelBoneHeight: CGFloat = 152
    /// Seconds of room round a bone: to land before it, and after it.
    static let boneGap: CGFloat = 2.1

    /// The beats with a bone after them.
    static func boneBeats(of length: Int) -> [Int] {
        (1...bonesInLevel).map { length * $0 / (bonesInLevel + 1) }
    }

    /// One star for getting home, one for nearly all the balls, one for all the bones.
    static func stars(balls: Int, of laid: Int, bones: Int) -> Int {
        1 + (Double(balls) >= Double(laid) * 0.85 ? 1 : 0) + (bones >= bonesInLevel ? 1 : 0)
    }
}
