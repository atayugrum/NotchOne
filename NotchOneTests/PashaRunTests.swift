import CoreGraphics
import Foundation
import Testing
@testable import NotchOne

struct PashaRunGameTests {
    private let frame = 1.0 / 60

    /// Runs until it's no longer running, or `seconds` went by.
    private func play(_ game: inout PashaRunGame, seconds: Double, _ each: (PashaRunGame) -> Void = { _ in }) {
        for _ in 0..<Int((seconds / frame).rounded()) where game.phase == .running {
            game.advance(by: frame)
            each(game)
        }
    }

    private func started(_ course: PashaRunGame.Course = .endless, seed: UInt64 = 1) -> PashaRunGame {
        var game = PashaRunGame(course: course, seed: seed)
        game.press()
        return game
    }

    // MARK: - Score and speed

    @Test func distanceBallsAndBonesAllCount() {
        #expect(PashaRunGame.score(distance: 0, balls: 0, bones: 0) == 0)
        #expect(PashaRunGame.score(distance: 399, balls: 0, bones: 0) == 9)
        #expect(PashaRunGame.score(distance: 400, balls: 2, bones: 1) == 10 + 20 + 30)
        #expect(PashaRunGame.score(distance: -5, balls: 0, bones: 0) == 0)
    }

    @Test func endlessRunNeverGetsSlowerAndStopsGettingFasterInTheEnd() {
        let speeds = stride(from: 0.0, through: 400, by: 0.5).map { PashaRunGame.speed(of: .endless, after: $0) }
        #expect(speeds.first == 240)
        #expect(speeds.last == 560)
        // Slowly: never a jump in speed.
        #expect(zip(speeds, speeds.dropFirst()).allSatisfy { $1 >= $0 && $1 - $0 <= 1.51 })
    }

    @Test func levelsGetFaster() {
        let levels = PashaRunGame.levels
        #expect(zip(levels, levels.dropFirst()).allSatisfy { $0.speed.lowerBound < $1.speed.lowerBound && $0.speed.upperBound < $1.speed.upperBound })
        #expect(PashaRunGame.speed(of: .level(0), after: 0) == levels[0].speed.lowerBound)
        #expect(PashaRunGame.speed(of: .level(0), after: 90) == levels[0].speed.upperBound)
    }

    @Test func heGoesAsFarAsHisSpeedSays() {
        var game = started()
        let before = game.distance
        game.advance(by: 0.05)
        #expect(abs(game.distance - before - 240 * 0.05) < 0.1)
    }

    // MARK: - Jumping

    private func highest(held: Int, frame: Double) -> CGFloat {
        var game = started()
        game.press()
        var top: CGFloat = 0, passed = 0
        repeat {
            if passed == held { game.release() }
            game.advance(by: frame)
            top = max(top, game.height)
            passed += 1
        } while game.isJumping
        return top
    }

    @Test func holdingJumpsHigher() {
        let hop = highest(held: 0, frame: frame), jump = highest(held: 60, frame: frame)
        #expect(hop > 50 && hop < 70)
        #expect(jump > 95 && jump < 110)
        #expect(highest(held: 8, frame: frame) > hop)
        #expect(highest(held: 8, frame: frame) < jump)
    }

    @Test func jumpsAreAsHighOnEveryDisplay() {
        #expect(abs(highest(held: 60, frame: 1.0 / 60) - highest(held: 120, frame: 1.0 / 120)) < 1)
        #expect(abs(highest(held: 60, frame: 1.0 / 60) - highest(held: 30, frame: 1.0 / 30)) < 2)
    }

    @Test func noSecondJumpInTheAirButOneAskedForJustBeforeLandingCounts() {
        var game = started()
        game.press()
        game.release()
        play(&game, seconds: 0.2)
        let velocity = game.velocity
        game.press()
        #expect(game.velocity == velocity)
        // Long before landing: forgotten.
        while game.isJumping { game.advance(by: frame) }
        play(&game, seconds: 0.05)
        #expect(!game.isJumping)

        game.press()
        game.release()
        while game.velocity > 0 || game.height > 20 { game.advance(by: frame) }
        game.press()
        var jumpedAgain = false
        for _ in 0..<12 {
            game.advance(by: frame)
            if game.velocity > 0 { jumpedAgain = true }
        }
        #expect(jumpedAgain)
    }

    @Test func jumpPicturesGoForwardOnly() {
        var game = started()
        game.press()
        var phases: [Double] = []
        repeat {
            phases.append(game.jumpPhase)
            game.advance(by: frame)
        } while game.isJumping
        #expect(zip(phases, phases.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(phases.first == 0)
        #expect(phases.last! > 0.85)
    }

    // MARK: - Bumping, pausing, starting over

    @Test func runningIntoTheFirstObstacleEndsTheRun() {
        var game = started(.level(0))
        play(&game, seconds: 10)
        #expect(game.phase == .over)
        #expect(game.speed == 0)
        let distance = game.distance
        // Too soon: that press was meant as a jump.
        let tooSoon = game.press()
        #expect(!tooSoon)
        game.advance(by: 1)
        #expect(game.distance == distance)
        #expect(game.isStill)
        let again = game.press()
        #expect(again)
        #expect(game.phase == .running)
        #expect(game.distance == 0 && game.score == 0)
        #expect(game.course == .level(0))
    }

    @Test func pausedMeansNothingMoves() {
        var game = started()
        game.press()
        play(&game, seconds: 0.1)
        game.pause()
        let distance = game.distance, height = game.height
        game.advance(by: 3)
        #expect(game.distance == distance && game.height == height && game.isStill)
        game.press()
        // Goes on; the press isn't a jump too.
        #expect(game.phase == .running)
        game.advance(by: frame)
        #expect(game.distance > distance)
    }

    // MARK: - Obstacles

    @Test func movingOnesAreWhereTheyShouldBeWhenHeGetsThere() {
        func hurdle(_ motion: PashaRunGame.Motion) -> PashaRunGame.Hurdle { .init(id: 1, kind: .duck, motion: motion, x: 1000) }
        for motion in [PashaRunGame.Motion.still, .walking, .rolling, .hopping(up: false), .hopping(up: true), .flying(up: false), .flying(up: true)] {
            #expect(hurdle(motion).place(at: 1000).x == 1000)
        }
        // Rolling and flying ones come from further off.
        #expect(hurdle(.walking).place(at: 500).x > 1000)
        #expect(hurdle(.rolling).place(at: 500).x > hurdle(.walking).place(at: 500).x)
        #expect(hurdle(.flying(up: true)).place(at: 500).x > hurdle(.rolling).place(at: 500).x)
        // Those he should stay under leave room for him standing.
        for motion in [PashaRunGame.Motion.hopping(up: true), .flying(up: true)] {
            for distance in stride(from: CGFloat(900), through: 1100, by: 2) {
                #expect(!hurdle(motion).solid(at: distance).intersects(PashaRunGame.body(x: distance, height: 0)))
            }
        }
        for motion in [PashaRunGame.Motion.hopping(up: false), .flying(up: false), .walking, .rolling, .still] {
            #expect(hurdle(motion).solid(at: 1000).intersects(PashaRunGame.body(x: 1000, height: 0)))
        }
    }

    // MARK: - Levels

    @Test(arguments: PashaRunGame.levels.indices, [false, true]) func everyLevelCanBeWon(index: Int, withBones: Bool) throws {
        let jumps = try #require(PashaRunPlayer.jumps(in: PashaRunGame(course: .level(index)), bones: withBones))
        // Played again with those jumps, he gets home.
        var game = started(.level(index)), next = 0, held = 0
        for frame in 0..<(120 * 60) where game.phase == .running {
            if next < jumps.count, jumps[next].frame == frame {
                game.press()
                held = jumps[next].held
                next += 1
            }
            if held == 0 { game.release() }
            held -= 1
            game.advance(by: self.frame)
        }
        #expect(game.phase == .won)
        #expect(game.time > 18 && game.time < 60)
        #expect(game.progress == 1)
        #expect(game.ballsLaid > 15)
        // The third star takes more than getting over what's in the way.
        #expect(game.bonesLaid == PashaRunGame.bonesInLevel)
        #expect(game.stars == (withBones ? 3 : 2) && game.bonesCaught == (withBones ? 3 : 0))
        // He runs out and stands still in front of his house.
        let finish = try #require(game.finish)
        game.advance(by: 5)
        #expect(game.isStill)
        #expect(abs(game.distance - finish - PashaRunGame.stoppingDistance) < 2)
    }

    @Test(arguments: [1, 2, 3] as [UInt64]) func endlessRunCanGoOnPastItsTopSpeed(seed: UInt64) {
        #expect(PashaRunPlayer.jumps(in: PashaRunGame(course: .endless, seed: seed), seconds: 330) != nil)
        #expect(PashaRunGame.speed(of: .endless, after: 230) == PashaRunGame.speed(of: .endless, after: 1000))
    }

    /// What comes up in the first `seconds`, by a Pasha who bumps into nothing (his way is found first).
    private func beats(_ course: PashaRunGame.Course, seconds: Double, seed: UInt64 = 5, _ each: (PashaRunGame.Hurdle, PashaRunGame.Theme) -> Void = { _, _ in }) throws -> [PashaRunGame.Hurdle] {
        let jumps = try #require(PashaRunPlayer.jumps(in: PashaRunGame(course: course, seed: seed), seconds: seconds))
        var game = started(course, seed: seed), next = 0, held = 0
        var seen: [PashaRunGame.Hurdle] = []
        for frame in 0..<Int(seconds * 60) where game.phase == .running {
            if next < jumps.count, jumps[next].frame == frame {
                game.press()
                held = jumps[next].held
                next += 1
            }
            if held == 0 { game.release() }
            held -= 1
            game.advance(by: self.frame)
            for hurdle in game.hurdles where hurdle.id > (seen.last?.id ?? 0) {
                seen.append(hurdle)
                each(hurdle, game.theme)
            }
        }
        return seen
    }

    @Test func aLevelIsTheSameEveryTime() throws {
        #expect(try beats(.level(2), seconds: 20) == beats(.level(2), seconds: 20, seed: 6))
        #expect(try beats(.endless, seconds: 20) != beats(.endless, seconds: 20, seed: 6))
    }

    @Test func aMinuteOfEndlessRunIsVaried() throws {
        let hurdles = try beats(.endless, seconds: 60)
        #expect(Set(hurdles.map(\.kind)).count >= 9)
        #expect(hurdles.contains { $0.motion != .still })
    }

    @Test func everyLevelIsSomewhereElseAndEverythingComesUp() {
        let levels = PashaRunGame.levels
        #expect(Set(levels.map(\.theme)).count == levels.count)
        let kinds = levels.map { level in Set(level.beats.flatMap { $0.parts(speed: 300).map(\.kind) }) }
        #expect(kinds.reduce(into: Set()) { $0.formUnion($1) } == Set(PashaRunGame.Obstacle.allCases))
        // Two after each other share only a few.
        for (one, next) in zip(kinds, kinds.dropFirst()) { #expect(one.intersection(next).count <= 3) }
    }

    @Test func anEndlessRunGoesEverywhereWithWhatBelongsThere() throws {
        let length = PashaRunGame.themeSeconds
        let themes = PashaRunGame.levels.indices.map { PashaRunGame.theme(of: .endless, after: (Double($0) + 0.5) * length) }
        #expect(Set(themes) == Set(PashaRunGame.Theme.allCases))
        #expect(PashaRunGame.theme(of: .endless, after: Double(themes.count) * length) == themes[0])
        #expect(PashaRunGame.endlessBeats(in: .day, after: 0) == PashaRunGame.levels[0].beats)
        // A crab at the beach, and nowhere else.
        for theme in themes {
            let kinds = Set(PashaRunGame.endlessBeats(in: theme, after: 60).flatMap { $0.parts(speed: 300).map(\.kind) })
            #expect(kinds.contains(.crab) == (theme == .beach) && kinds.contains(.snowman) == (theme == .snow))
            #expect(kinds.count >= 9)
        }
        // Nor is what was left over from the place before put up in the next.
        var seen: Set<PashaRunGame.Theme> = []
        _ = try beats(.endless, seconds: 330) { hurdle, theme in
            seen.insert(theme)
            let kinds = (PashaRunGame.endlessBeats(in: theme, after: 0) + PashaRunGame.endlessBeats(in: theme, after: 60)).flatMap { $0.parts(speed: 300).map(\.kind) }
            #expect(kinds.contains(hurdle.kind), "\(hurdle.kind) \(theme)")
        }
        #expect(seen == Set(themes))
    }

    @Test func oneStarForHomeOneForTheBallsOneForTheBones() {
        #expect(PashaRunGame.stars(balls: 0, of: 20, bones: 0) == 1)
        #expect(PashaRunGame.stars(balls: 16, of: 20, bones: 2) == 1)
        #expect(PashaRunGame.stars(balls: 17, of: 20, bones: 2) == 2)
        #expect(PashaRunGame.stars(balls: 0, of: 20, bones: 3) == 2)
        #expect(PashaRunGame.stars(balls: 17, of: 20, bones: 3) == 3)
    }

    @Test func aBoneInALevelTakesALongJump() {
        // Out of reach of a hop, within that of a jump held to the end.
        let reach = PashaRunGame.pashaHeight * 0.7 + PashaRunGame.ballSize / 2
        #expect(highest(held: 0, frame: frame) + reach < PashaRunGame.levelBoneHeight - 10)
        #expect(highest(held: 60, frame: frame) + reach > PashaRunGame.levelBoneHeight + 10)
        for level in PashaRunGame.levels {
            let beats = PashaRunGame.boneBeats(of: level.length)
            #expect(Set(beats).count == PashaRunGame.bonesInLevel && beats.allSatisfy { $0 > 0 && $0 < level.length - 1 })
        }
    }
}

@MainActor
struct PashaRunStoreTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "notchone-run-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func startsAtTheFirstLevelNotWonYet() {
        withDefaults { defaults in
            #expect(PashaRun(defaults: defaults).course == .level(0))
            defaults.set([3, 1], forKey: PashaRun.Key.stars)
            let run = PashaRun(defaults: defaults)
            #expect(run.course == .level(2))
            #expect(run.stars.count == PashaRunGame.levels.count)
            #expect(run.isOpen(.level(2)) && !run.isOpen(.level(3)) && run.isOpen(.endless))
            defaults.set(Array(repeating: 1, count: PashaRunGame.levels.count), forKey: PashaRun.Key.stars)
            #expect(PashaRun(defaults: defaults).course == .endless)
        }
    }

    @Test func picksOnlyOpenLevelsAndOnlyBetweenRuns() {
        withDefaults { defaults in
            defaults.set([1], forKey: PashaRun.Key.stars)
            let run = PashaRun(defaults: defaults)
            run.pick(.level(5))
            #expect(run.course == .level(1))
            run.pickNeighbour(forward: true)
            #expect(run.course == .endless)
            run.pickNeighbour(forward: false)
            #expect(run.course == .level(1))
            run.press()
            run.pick(.level(0))
            #expect(run.course == .level(1) && run.phase == .running)
        }
    }

    @Test func winningKeepsTheStarsAndLeadsToTheNextLevel() throws {
        try withDefaults { defaults in
            let run = PashaRun(defaults: defaults)
            let jumps = try #require(PashaRunPlayer.jumps(in: PashaRunGame(course: .level(0))))
            run.press()
            var ended = 0, next = 0, held = 0
            run.onEnd = { ended += 1 }
            for frame in 0..<(60 * 60) where run.phase == .running {
                if next < jumps.count, jumps[next].frame == frame {
                    run.press()
                    held = jumps[next].held
                    next += 1
                }
                if held == 0 { run.release() }
                held -= 1
                run.advance(by: PashaRunPlayer.frame)
            }
            #expect(run.phase == .won && ended == 1)
            #expect(run.starsWon > 0 && run.stars[0] == run.starsWon)
            #expect(defaults.array(forKey: PashaRun.Key.stars) as? [Int] == run.stars)
            // The endless run's best has nothing to do with it.
            #expect(run.best == 0)
            run.press()
            #expect(run.phase == .won)
            run.advance(by: 5)
            run.press()
            #expect(run.phase == .ready && run.course == .level(1))
        }
    }

    /// Plays the level that's picked to its end, all the bones caught.
    private func win(_ run: PashaRun) throws {
        let jumps = try #require(PashaRunPlayer.jumps(in: run.game, bones: true))
        run.press()
        var next = 0, held = 0
        for frame in 0..<(60 * 60) where run.phase == .running {
            if next < jumps.count, jumps[next].frame == frame {
                run.press()
                held = jumps[next].held
                next += 1
            }
            if held == 0 { run.release() }
            held -= 1
            run.advance(by: PashaRunPlayer.frame)
        }
        #expect(run.phase == .won && run.starsWon == 3)
    }

    @Test func theLastStarEarnsHimHisCape() throws {
        try withDefaults { defaults in
            #expect(PashaRun.starsForCape == 24 && !PashaRun.hasCape(defaults))
            // Stars from before there were bones to catch still count.
            defaults.set([2, 3, 3, 3, 3, 3, 3, 2], forKey: PashaRun.Key.stars)
            let run = PashaRun(course: .level(0), defaults: defaults)
            try win(run)
            #expect(run.bones == 3 && run.starsSoFar == 23 && !run.hasWonCape && !PashaRun.hasCape(defaults))
            run.advance(by: 5)
            run.pick(.level(7))
            try win(run)
            #expect(run.hasWonCape && PashaRun.hasCape(defaults))
            #expect(defaults.string(forKey: SettingsKey.petAccessory) == nil)
            run.putCapeOn()
            #expect(defaults.string(forKey: SettingsKey.petAccessory) == PetAccessory.cape.rawValue)
            // Told once: winning again doesn't earn it again.
            run.advance(by: 5)
            run.pick(.level(7))
            try win(run)
            #expect(!run.hasWonCape && PashaRun.hasCape(defaults))
            // Nor does he lose it when the key wasn't written yet.
            defaults.removeObject(forKey: PashaRun.Key.cape)
            _ = PashaRun(defaults: defaults)
            // More levels one day don't take it away.
            defaults.set([3, 3], forKey: PashaRun.Key.stars)
            #expect(PashaRun.hasCape(defaults))
        }
    }

    @Test func aRunOnAnotherDisplayKeepsItsStars() throws {
        try withDefaults { defaults in
            let run = PashaRun(defaults: defaults)
            // Meanwhile, elsewhere.
            defaults.set([1, 3], forKey: PashaRun.Key.stars)
            defaults.set(5000, forKey: PashaRun.Key.best)
            let jumps = try #require(PashaRunPlayer.jumps(in: run.game))
            run.press()
            var next = 0, held = 0
            for frame in 0..<(60 * 60) where run.phase == .running {
                if next < jumps.count, jumps[next].frame == frame {
                    run.press()
                    held = jumps[next].held
                    next += 1
                }
                if held == 0 { run.release() }
                held -= 1
                run.advance(by: PashaRunPlayer.frame)
            }
            #expect(run.phase == .won && run.stars[1] == 3)
            #expect((defaults.array(forKey: PashaRun.Key.stars) as? [Int])?[1] == 3)

            run.advance(by: 5)
            run.pick(.endless)
            run.press()
            for _ in 0..<1200 where run.phase == .running { run.advance(by: PashaRunPlayer.frame) }
            #expect(run.phase == .over && !run.isNewBest && run.best == 5000)
        }
    }

    @Test func progressNeverGoesBack() {
        withDefaults { defaults in
            let run = PashaRun(defaults: defaults)
            run.press()
            var last = 0.0
            for frame in 0..<1200 where run.phase != .over {
                if frame.isMultiple(of: 30) { run.pause() }
                if frame.isMultiple(of: 30) { #expect(run.progress >= last); run.press() }
                run.advance(by: PashaRunPlayer.frame)
                #expect(run.progress >= last)
                last = run.progress
            }
        }
    }

    @Test func howFarHeGotStaysAfterABump() throws {
        try withDefaults { defaults in
            defaults.set(Array(repeating: 1, count: 8), forKey: PashaRun.Key.stars)
            for level in PashaRunGame.levels.indices {
                let jumps = try #require(PashaRunPlayer.jumps(in: PashaRunGame(course: .level(level))))
                // No more jumps from here on.
                for last in stride(from: 1, to: jumps.count, by: 3) {
                    let run = PashaRun(course: .level(level), defaults: defaults)
                    run.press()
                    var next = 0, held = 0
                    for frame in 0..<(60 * 60) where run.phase == .running {
                        if next < last, jumps[next].frame == frame { run.press(); held = jumps[next].held; next += 1 }
                        if held == 0 { run.release() }
                        held -= 1
                        run.advance(by: PashaRunPlayer.frame)
                    }
                    let there = run.progress
                    run.advance(by: 1)
                    #expect(run.phase == .over && run.progress == there && there > 0)
                    run.press()
                    run.advance(by: PashaRunPlayer.frame)
                    #expect(run.phase == .running && run.progress == 0)
                }
            }
        }
    }

    @Test func endlessBestIsKept() {
        withDefaults { defaults in
            let run = PashaRun(course: .endless, defaults: defaults)
            run.press()
            for _ in 0..<1200 where run.phase == .running { run.advance(by: PashaRunPlayer.frame) }
            #expect(run.phase == .over && run.isNewBest && run.best == run.score && run.best > 0)
            #expect(PashaRun(defaults: defaults).best == run.best)
        }
    }

    @Test func aRunKeepsTheNotchOpenAndWaitsWhenItCloses() {
        withDefaults { defaults in
            let metrics = NotchMetrics(notchRect: CGRect(x: 865, y: 1050, width: 190, height: 32), hasHardwareNotch: true)
            let model = NotchViewModel(activity: ActivityState(), metrics: metrics, panelFrame: CGRect(x: 576, y: 600, width: 768, height: 480))
            var tookKeyboard = 0
            model.takeKeyboard = { tookKeyboard += 1 }
            let run = PashaRun(defaults: defaults)
            // Only from his own tab.
            model.selectedTab = .home
            model.startPashaRun(run)
            #expect(model.pashaRun == nil)

            model.selectedTab = .pasha
            model.open()
            #expect(!model.wantsKeyboard)
            model.startPashaRun(run)
            #expect(model.wantsKeyboard && tookKeyboard == 1)
            #expect(!model.isPinnedOpen)
            run.press()
            #expect(model.isPinnedOpen)
            // Another app gets the keyboard: he waits, and the notch may close.
            model.lostKeyboard()
            #expect(run.phase == .paused && !model.isPinnedOpen)
            model.close()
            #expect(model.pashaRun === run && !model.wantsKeyboard)
            // Closed in the middle of a run (a hotkey): the same.
            model.open()
            run.press()
            model.close()
            #expect(run.phase == .paused)
            // Its end stays to be read until the pointer has been there.
            model.open()
            run.press()
            for _ in 0..<1200 where run.phase == .running { run.advance(by: PashaRunPlayer.frame) }
            #expect(run.phase == .over && model.isHeld)
            model.close()
            #expect(model.pashaRun == nil)

            model.open()
            model.startPashaRun(PashaRun(defaults: defaults))
            model.selectedTab = .home
            #expect(model.pashaRun == nil && !model.wantsKeyboard)

            // Left after its end, it doesn't keep the notch open; and there's only ever one.
            model.selectedTab = .pasha
            let last = PashaRun(defaults: defaults)
            model.startPashaRun(last)
            model.startPashaRun(PashaRun(defaults: defaults))
            #expect(model.pashaRun === last)
            last.press()
            for _ in 0..<1200 where last.phase == .running { last.advance(by: PashaRunPlayer.frame) }
            #expect(model.isHeld)
            model.endPashaRun()
            #expect(model.pashaRun == nil && !model.isHeld && !model.isPinnedOpen)
            // Left in the middle of it: he stops at once.
            let left = PashaRun(defaults: defaults)
            model.startPashaRun(left)
            left.press()
            model.endPashaRun()
            #expect(left.phase == .paused)
        }
    }
}

struct PashaRunGaitTests {
    @Test func jumpPicturesStayInTheLeap() {
        #expect(PashaRunGait.jumpFrame(phase: 0) == 3)
        #expect(PashaRunGait.jumpFrame(phase: 1) == 27)
        #expect(PashaRunGait.jumpFrame(phase: 2) == 27)
        #expect(PashaRunGait.jumpLift(frame: 0) == 0)
        #expect(abs(PashaRunGait.jumpLift(frame: 18) - 62.0 / 256) < 0.001)
        // No step from one picture to the next.
        let lifts = stride(from: CGFloat(3), through: 27, by: 0.5).map(PashaRunGait.jumpLift)
        #expect(zip(lifts, lifts.dropFirst()).allSatisfy { abs($0 - $1) < 0.02 })
    }

    @MainActor @Test func everythingInARunHasItsPicture() {
        for obstacle in PashaRunGame.Obstacle.allCases { #expect(PetArt.image(obstacle.art) != nil) }
        for theme in PashaRunGame.Theme.allCases { #expect(PetArt.image("pet-garden-\(theme)") != nil) }
        // Without their numbers.
        #expect(Set(PashaRun.courses.map { $0.title.split(separator: ". ").last }).count == PashaRunGame.levels.count + 1)
    }
}
