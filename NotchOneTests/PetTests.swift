import CoreGraphics
import Foundation
import Testing
@testable import NotchOne

struct PetLogicTests {
    @Test func napsOnlyAfterTwoQuietMinutes() {
        #expect(!PetLogic.isNapping(idleSeconds: 0))
        #expect(!PetLogic.isNapping(idleSeconds: 119))
        #expect(PetLogic.isNapping(idleSeconds: 120))
        #expect(PetLogic.isNapping(idleSeconds: 3600))
    }

    @Test func restsLongerWhileNapping() {
        for roll in [0.0, 0.5, 0.99] {
            #expect(PetLogic.pause(napping: true, roll: roll) >= 4)
            #expect(PetLogic.pause(napping: false, roll: roll) >= 2.5)
            #expect(PetLogic.pause(napping: false, roll: roll) < 6)
        }
    }

    @Test func mostlyWalksAndSometimesDoesHisOwnThing() {
        #expect(PetLogic.move(roll: 0) == .walk)
        #expect(PetLogic.move(roll: 0.4) == .fidget)
        #expect(PetLogic.move(roll: 0.6) == .sit)
        #expect(PetLogic.move(roll: 0.99) == .bow)
        // Every move happens sometimes.
        let seen = Set(stride(from: 0.0, to: 1.0, by: 0.005).map { PetLogic.move(roll: $0) })
        #expect(seen.count == PetLogic.Move.allCases.count)
    }

    @Test func asksRarelyAndOnlyForWhatHeLacks() {
        let hour: TimeInterval = 3600
        // Too soon after the last wish: nothing, however empty the bowls.
        #expect(PetLogic.wish(hasFood: false, hasWater: false, sincePlay: 9 * hour, workingFor: 9 * hour, sinceLastWish: 60) == nil)
        // Food first, then water, then a break, then play.
        #expect(PetLogic.wish(hasFood: false, hasWater: false, sincePlay: 0, workingFor: 0, sinceLastWish: hour) == .food)
        #expect(PetLogic.wish(hasFood: true, hasWater: false, sincePlay: 0, workingFor: 0, sinceLastWish: hour) == .water)
        #expect(PetLogic.wish(hasFood: true, hasWater: true, sincePlay: 2 * hour, workingFor: hour, sinceLastWish: hour) == .rest)
        #expect(PetLogic.wish(hasFood: true, hasWater: true, sincePlay: 2 * hour, workingFor: 0, sinceLastWish: hour) == .play)
        // Nothing missing: nothing said.
        #expect(PetLogic.wish(hasFood: true, hasWater: true, sincePlay: 0, workingFor: 0, sinceLastWish: hour) == nil)
        for wish in PetLogic.Wish.allCases { #expect(!PetLogic.text(for: wish).isEmpty) }
    }

    @Test func walkingStaysOnTheScreenAndTurnsAtTheEdge() {
        // Room to the left: goes left.
        #expect(PetLogic.walkTarget(from: 500, minX: 0, maxX: 1000, distanceRoll: 0, leftward: true) == 420)
        // At the left edge: turns around instead.
        #expect(PetLogic.walkTarget(from: 30, minX: 0, maxX: 1000, distanceRoll: 0, leftward: true) == 110)
        // A narrow screen: kept inside it either way.
        let x = PetLogic.walkTarget(from: 50, minX: 0, maxX: 100, distanceRoll: 1, leftward: false)
        #expect((0...100).contains(x))
        #expect(PetLogic.walkTarget(from: 5, minX: 10, maxX: 10, distanceRoll: 0.5, leftward: true) == 10)
    }

    @Test func fallsFasterAndLandsOnTheGround() {
        var y: CGFloat = 800
        var speed: CGFloat = 0
        var steps = 0
        var lastDrop: CGFloat = 0
        while true {
            let next = PetLogic.fall(y: y, speed: speed, ground: 100, dt: 1 / 60)
            steps += 1
            if next.landed {
                #expect(next.y == 100)
                break
            }
            #expect(y - next.y > lastDrop)
            lastDrop = y - next.y
            y = next.y
            speed = next.speed
        }
        // About three-quarters of a second from 700 points up.
        #expect((30...60).contains(steps))
    }


}

@MainActor
struct PetInNotchTests {
    @Test func theDogNoLongerSitsInTheClosedNotch() {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: SettingsKey.petEnabled)
        defer { defaults.set(saved, forKey: SettingsKey.petEnabled) }
        defaults.set(true, forKey: SettingsKey.petEnabled)
        let activity = ActivityState()
        #expect(activity.ears == nil)
        #expect(activity.earDrop == 0)
    }

    @Test func inTheNotchHePeeksOutUnderItNowAndThen() async throws {
        let activity = ActivityState()
        activity.petInNotch = true
        defer { activity.petInNotch = false }
        #expect(activity.ears == nil)
        try await Task.sleep(for: .seconds(ActivityState.petArrivalDelay + 0.5))
        #expect(activity.ears == .pet)
        #expect(activity.earDrop == EarLayout.petDrop)
        // Anything else that shows comes first.
        activity.showPeek(.focus(on: true))
        #expect(activity.ears == .peek(.focus(on: true)))
    }

    @Test func offTheEdgeTheNearestDisplayCatchesHim() {
        let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        let side = CGRect(x: -1920, y: 360, width: 1920, height: 1080)
        // Half off the side display's left edge: the side display, not the main one.
        #expect(PetLogic.nearest(to: CGPoint(x: -1960, y: 900), in: [main, side]) == 1)
        #expect(PetLogic.nearest(to: CGPoint(x: 1000, y: 700), in: [main, side]) == 0)
        #expect(PetLogic.nearest(to: .zero, in: []) == nil)
    }

    @Test func hisSeatIsUnderTheNotchNotBesideIt() {
        let notch = CGRect(x: 645, y: 924, width: 179, height: 32)
        let seat = PetLogic.seat(under: notch, petSize: 90)
        // Centred under the notch, his paws within the strip the peek opens below it.
        #expect(seat.origin.x + 45 == notch.midX)
        #expect(seat.origin.y < notch.minY)
        #expect(seat.origin.y >= notch.minY - EarLayout.petDrop)
        #expect(seat.scale * 90 == EarLayout.petHeight)
    }

    @Test func offByDefaultAndRoamsWhenTurnedOn() {
        #expect(SettingsDefault.petEnabled == false)
        #expect(SettingsDefault.petHome == .screen)
    }
}

@MainActor
struct PetBrainTests {
    @Test func oneDogForEveryScreen() {
        let brain = PetBrain()
        #expect(!brain.isAlive)
        brain.appeared()
        brain.appeared()
        brain.disappeared()
        // Still shown on one screen, so it keeps going.
        #expect(brain.isAlive)
        brain.disappeared()
        #expect(!brain.isAlive)
        // An extra goodbye doesn't leave it in a bad count.
        brain.disappeared()
        brain.appeared()
        #expect(brain.isAlive)
        brain.disappeared()
    }
}

struct PetSheetTests {
    private func sheet(width: Int, height: Int) -> CGImage? {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage()
    }

    @Test func cutsTheSheetIntoEqualCells() throws {
        let image = try #require(sheet(width: 1536, height: 1024))
        let image2 = try #require(sheet(width: 1024, height: 1536))
        let frames = try #require(PetSheet.cut(image2, columns: PetSheet.columns(in: image2), rows: PetSheet.rows))
        #expect(frames.count == 6)
        #expect(frames.allSatisfy { $0.count == 4 })
        #expect(frames[5][3].width == 256)
        #expect(frames[5][3].height == 256)
        #expect(PetSheet.cut(image, columns: 6, rows: 4)?.count == 4)
    }

    @Test func refusesASheetTooSmallToCut() throws {
        let image = try #require(sheet(width: 4, height: 2))
        #expect(PetSheet.cut(image, columns: 6, rows: 4) == nil)
    }

    @Test func loopsOrStopsOnTheLastFrame() {
        let fps = PetAnimation.music.framesPerSecond
        #expect(PetSheet.frameIndex(elapsed: 0, animation: .music, loops: true) == 0)
        #expect(PetSheet.frameIndex(elapsed: 5 / fps, animation: .music, loops: true) == 1)
        #expect(PetSheet.frameIndex(elapsed: 5 / fps, animation: .music, loops: false) == 3)
        #expect(PetSheet.frameIndex(elapsed: -1, animation: .music, loops: true) == 0)
    }

    @Test func aCycleIsFourFrames() {
        #expect(PetSheet.duration(of: .idle) == 4 / PetAnimation.idle.framesPerSecond)
    }
}

struct PashaPlayTests {
    private func blank(width: Int, height: Int) -> CGImage? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }

    @Test func missingArtFallsBackToWhatThereIs() throws {
        let first = try #require(blank(width: 1024, height: 1536))
        let one = try #require(PetSheet(sheets: [first]))
        #expect(one.has(.walk))
        #expect(!one.has(.run))
        #expect(one.resolved(.run) == .walk)
        #expect(one.resolved(.carry) == .walk)
        #expect(one.resolved(.jump) == .held)
        #expect(one.resolved(.happy) == .idle)
        let two = try #require(PetSheet(sheets: [first, first]))
        #expect(two.has(.run))
        #expect(two.resolved(.run) == .run)
    }

    @Test func secondSheetRowsFollowTheFirst() {
        #expect(PetAnimation.held.sheet == 0)
        #expect(PetAnimation.run.sheet == 1)
        #expect(PetAnimation.run.row == 0)
        #expect(PetAnimation.playBow.row == 5)
    }

    @Test func aThrownBallBouncesOffTheWallsAndComesToRest() {
        var toss = PetLogic.Toss(x: 900, y: 300, vx: 800, vy: 700)
        var steps = 0
        var hitWall = false
        while steps < 2000 {
            let next = PetLogic.bounce(toss, ground: 100, minX: 0, maxX: 1000, dt: 1 / 60)
            if next.toss.x == 1000 { hitWall = true }
            #expect(next.toss.y >= 100)
            #expect((0...1000).contains(next.toss.x))
            toss = next.toss
            steps += 1
            if next.resting { break }
        }
        #expect(hitWall)
        #expect(steps < 2000)
    }

    @Test func aLeapReachesTheHeight() {
        let speed = PetLogic.leapSpeed(height: 1000)
        // v² = 2gh: the top of the leap is exactly 1000 up.
        #expect(abs(speed * speed / (2 * PetLogic.gravity) - 1000) < 0.01)
        #expect(PetLogic.leapSpeed(height: -5) == 0)
    }

    @Test func rubbingBackAndForthIsPettingPassingByIsNot() {
        var passing = PettingDetector()
        var petted = false
        for step in 0..<40 { petted = petted || passing.moved(to: CGFloat(step * 5), at: Double(step) * 0.02) }
        #expect(!petted)

        var rubbing = PettingDetector()
        let xs: [CGFloat] = [0, 20, 40, 20, 0, 20, 40, 20]
        let results = xs.enumerated().map { rubbing.moved(to: $0.element, at: Double($0.offset) * 0.1) }
        #expect(results.contains(true))
    }

    @Test func slowRubsDontCount() {
        var detector = PettingDetector()
        let xs: [CGFloat] = [0, 20, 0, 20, 0, 20]
        let results = xs.enumerated().map { detector.moved(to: $0.element, at: Double($0.offset) * 1.5) }
        #expect(!results.contains(true))
    }
}

@MainActor
struct PashaCareTests {
    @Test func bowlsEmptyOverTheDay() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(!PashaCareLogic.isFull(filledAt: nil, lasts: 3600, now: start))
        #expect(PashaCareLogic.isFull(filledAt: start, lasts: 3600, now: start.addingTimeInterval(3599)))
        #expect(!PashaCareLogic.isFull(filledAt: start, lasts: 3600, now: start.addingTimeInterval(3600)))
        // A clock set back doesn't count as full.
        #expect(!PashaCareLogic.isFull(filledAt: start, lasts: 3600, now: start.addingTimeInterval(-10)))
        #expect(PashaCareLogic.waterLasts < PashaCareLogic.foodLasts)
    }

    @Test func fillingIsRemembered() throws {
        let name = "pasha-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let care = PashaCare(defaults: defaults)
        #expect(!care.hasFood(now: now))
        care.fillFood(now: now)
        care.fillWater(now: now)
        let again = PashaCare(defaults: defaults)
        #expect(again.hasFood(now: now.addingTimeInterval(60)))
        #expect(again.hasWater(now: now.addingTimeInterval(60)))
        #expect(!again.hasWater(now: now.addingTimeInterval(PashaCareLogic.waterLasts + 1)))
    }

    @Test func aWishWaitsHalfAnHourForTheNext() throws {
        let name = "pasha-wish-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date()
        let care = PashaCare(defaults: defaults)
        #expect(care.nextWish(idleSeconds: 0, now: now) == .food)
        #expect(care.nextWish(idleSeconds: 0, now: now.addingTimeInterval(60)) == nil)
        care.fillFood(now: now)
        care.fillWater(now: now)
        #expect(care.nextWish(idleSeconds: 0, now: now.addingTimeInterval(PetLogic.wishGap + 1)) == nil)
    }

    @Test func pashaTabOnlyWhilePashaIsOn() throws {
        let name = "pasha-tab-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(!AppearanceLogic.showsPasha(defaults))
        defaults.set(true, forKey: SettingsKey.petEnabled)
        #expect(AppearanceLogic.showsPasha(defaults))
        #expect(!AppearanceLogic.tabs(order: "", hidden: "", unavailable: [.pasha]).contains(.pasha))
        #expect(AppearanceLogic.tabs(order: "", hidden: "", unavailable: []).contains(.pasha))
    }
}

struct PashaMotionTests {
    @Test func leapPicturesFollowTheLeap() {
        let launch: CGFloat = 500
        #expect(PetLogic.leapFrame(speed: 500, launch: launch) == 1)
        #expect(PetLogic.leapFrame(speed: 0, launch: launch) == 2)
        #expect(PetLogic.leapFrame(speed: -400, launch: launch) == 3)
        #expect(PetLogic.leapFrame(speed: 10, launch: 0) == 0)
    }

    @Test func balloonRidesAreUnhurriedButNotSlow() {
        #expect(PetLogic.floatSeconds(distance: 100) == 1.4)
        #expect(PetLogic.floatSeconds(distance: 1300) > 2.5)
        #expect(PetLogic.floatSeconds(distance: -5000) == 3.2)
    }
}

struct PashaDaysTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    @Test func theDayYouMetIsDayOne() {
        let met = Date(timeIntervalSince1970: 1_765_000_000)
        #expect(PetLogic.daysTogether(since: met, now: met, calendar: calendar) == 1)
        #expect(PetLogic.daysTogether(since: met, now: met.addingTimeInterval(86_400), calendar: calendar) == 2)
        #expect(PetLogic.daysTogether(since: met, now: met.addingTimeInterval(-86_400), calendar: calendar) == 1)
    }

    @Test func milestonesAreSpecialDaysOnly() {
        for day in [7, 30, 100, 366, 731] { #expect(PetLogic.isMilestone(day: day)) }
        for day in [1, 2, 8, 99, 365] { #expect(!PetLogic.isMilestone(day: day)) }
    }

    @MainActor
    @Test func aMilestoneIsCelebratedOnce() throws {
        let name = "pasha-days-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let met = Date()
        let care = PashaCare(defaults: defaults)
        care.meet(now: met)
        care.meet(now: met.addingTimeInterval(999_999))
        #expect(care.daysTogether(now: met) == 1)
        let seventh = met.addingTimeInterval(6 * 86_400 + 60)
        #expect(care.milestoneToCelebrate(now: seventh) == 7)
        #expect(care.milestoneToCelebrate(now: seventh) == nil)
        #expect(care.milestoneToCelebrate(now: met) == nil)
    }

    @Test func meetingsAreAnnouncedInTheLastThreeMinutes() {
        let now = Date()
        #expect(PetLogic.meetingSoon(start: now.addingTimeInterval(120), now: now))
        #expect(!PetLogic.meetingSoon(start: now.addingTimeInterval(600), now: now))
        #expect(!PetLogic.meetingSoon(start: now.addingTimeInterval(-30), now: now))
    }

    @Test func tiredOnlyOnALowBattery() {
        #expect(PetLogic.isTired(percent: 10, pluggedIn: false))
        #expect(!PetLogic.isTired(percent: 10, pluggedIn: true))
        #expect(!PetLogic.isTired(percent: 40, pluggedIn: false))
        // A desktop Mac has no battery.
        #expect(!PetLogic.isTired(percent: nil, pluggedIn: nil))
    }
}

struct PashaWardrobeTests {
    @Test func weatherDecidesWhatHeWears() {
        func wear(_ condition: WeatherCondition?, _ temperature: Double?, day: Bool = true, party: Bool = false,
                  dress: Bool = true, chosen: PetAccessory = .none) -> PetOutfit? {
            PetLogic.outfit(condition: condition, temperature: temperature, isDay: day, celebrating: party,
                            dressForWeather: dress, accessory: chosen)
        }
        #expect(wear(.rain, 12) == .raincoat)
        #expect(wear(.snow, -2) == .winter)
        #expect(wear(.overcast, 1) == .winter)
        #expect(wear(.clear, 28) == .sunglasses)
        #expect(wear(.clear, 28, day: false) == nil)
        #expect(wear(.partlyCloudy, 15, chosen: .bowTie) == .bowTie)
        // A special day beats the weather; turned off, the weather doesn't dress him.
        #expect(wear(.rain, 12, party: true) == .partyHat)
        #expect(wear(.rain, 12, dress: false, chosen: .bandana) == .bandana)
        #expect(wear(nil, nil) == nil)
    }

    @Test func gardenSkyFollowsTheWeather() {
        #expect(PetLogic.sky(.thunderstorm) == .rain)
        #expect(PetLogic.sky(.snowShowers) == .snow)
        #expect(PetLogic.sky(.clear) == .fair)
        #expect(PetLogic.sky(nil) == .fair)
    }

    @Test func decorationsComeOutForTheirSeason() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        func on(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
        }
        #expect(PetLogic.decorations(on: on(12, 16), celebrating: false, sky: .fair, calendar: calendar) == [.tree])
        #expect(PetLogic.decorations(on: on(10, 31), celebrating: false, sky: .fair, calendar: calendar) == [.pumpkin])
        #expect(PetLogic.decorations(on: on(6, 1), celebrating: false, sky: .fair, calendar: calendar).isEmpty)
        #expect(PetLogic.decorations(on: on(2, 3), celebrating: false, sky: .snow, calendar: calendar) == [.snowman])
        #expect(PetLogic.decorations(on: on(6, 1), celebrating: true, sky: .fair, calendar: calendar) == [.cake, .gift, .bunting])
        // New Year's Eve: the tree and bunting, once each even when celebrating too.
        #expect(PetLogic.decorations(on: on(12, 31), celebrating: true, sky: .fair, calendar: calendar) == [.tree, .cake, .gift, .bunting])
    }

    @Test func everyTrickHasANameAndPicturesOrAStandIn() {
        for trick in PetAnimation.tricks {
            #expect(!trick.trickTitle.isEmpty)
            #expect(trick.sheet == 2)
            #expect(trick.fallback != nil)
        }
    }
}

struct PashaThrowTests {
    @Test func toysLandSomewhereNewOnTheLawn() {
        let lawn: ClosedRange<CGFloat> = 100...500
        var spots = Set<Int>()
        for roll in stride(from: 0.0, to: 1.0, by: 0.1) {
            let x = PetLogic.landing(from: 300, in: lawn, gap: 50, roll: roll)
            #expect(lawn.contains(x))
            #expect(abs(x - 300) >= 50)
            spots.insert(Int(x))
        }
        #expect(spots.count >= 8)
        // Standing at an edge: it still lands away from him, on the lawn.
        let edge = PetLogic.landing(from: 110, in: lawn, gap: 50, roll: 0.5)
        #expect(edge >= 160 && edge <= 500)
    }

    @Test func throwsAcrossTheScreenVary() {
        let calm = PetLogic.throwSpeed(roomLeft: 500, roomRight: 500, wayRoll: 0.1, strengthRoll: 0, liftRoll: 0)
        let hard = PetLogic.throwSpeed(roomLeft: 500, roomRight: 500, wayRoll: 0.9, strengthRoll: 1, liftRoll: 1)
        #expect(calm.vx > 0)
        #expect(hard.vx < 0)
        #expect(abs(hard.vx) > abs(calm.vx))
        #expect(hard.vy > calm.vy)
        // No room on the right: always thrown left.
        #expect(PetLogic.throwSpeed(roomLeft: 800, roomRight: 0, wayRoll: 0.01, strengthRoll: 0.5, liftRoll: 0.5).vx < 0)
    }
}

struct PashaVisitTests {
    @Test func visitsOnlyNowAndThen() {
        #expect(!PetLogic.wantsVisit(sinceLastVisit: 60, napping: true, roll: 0))
        #expect(PetLogic.wantsVisit(sinceLastVisit: PetLogic.visitGap, napping: true, roll: 0.3))
        #expect(!PetLogic.wantsVisit(sinceLastVisit: PetLogic.visitGap, napping: false, roll: 0.3))
        #expect(PetLogic.wantsVisit(sinceLastVisit: PetLogic.visitGap, napping: false, roll: 0.05))
    }

    @Test func aVisitLastsAFewMinutesAndEnds() {
        #expect(PetLogic.visitLength(roll: 0) == 180)
        #expect(PetLogic.visitLength(roll: 0.99) < 12 * 60)
        let now = Date()
        #expect(PetLogic.isVisiting(until: now.timeIntervalSince1970 + 30, now: now))
        #expect(!PetLogic.isVisiting(until: now.timeIntervalSince1970 - 1, now: now))
        #expect(!PetLogic.isVisiting(until: 0, now: now))
    }
}

@MainActor
@Suite struct ReentrySafeRunnerTests {
    /// Turning Pasha on writes a setting while settings are being applied; the write calls
    /// back at once. The nested call must wait for the current pass, not run inside it.
    @Test func nestedRequestRunsAfterNotInside() {
        let runner = ReentrySafeRunner()
        var depth = 0, deepest = 0, passes = 0
        func apply() {
            runner.run {
                depth += 1; deepest = max(deepest, depth); passes += 1
                if passes == 1 { apply() }   // the settings write calling back
                depth -= 1
            }
        }
        apply()
        #expect(deepest == 1)
        #expect(passes == 2)
    }

    @Test func plainCallRunsOnce() {
        let runner = ReentrySafeRunner()
        var passes = 0
        runner.run { passes += 1 }
        runner.run { passes += 1 }
        #expect(passes == 2)
    }
}

struct SmootherArtTests {
    @Test func eightFramesPlayTheSameCycleTwiceAsSmoothly() {
        let half = PetSheet.duration(of: .walk) / 2
        // Halfway through: frame 2 of 4, frame 4 of 8.
        #expect(PetSheet.frameIndex(elapsed: half, animation: .walk, loops: true, count: 4) == 2)
        #expect(PetSheet.frameIndex(elapsed: half, animation: .walk, loops: true, count: 8) == 4)
        #expect(PetSheet.frameIndex(elapsed: 10, animation: .walk, loops: false, count: 8) == 7)
    }

    @Test func framesToARowComeFromTheArtsShape() throws {
        func sheet(_ width: Int) throws -> CGImage {
            let context = try #require(CGContext(data: nil, width: width, height: 1152, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            return try #require(context.makeImage())
        }
        #expect(PetSheet.columns(in: try sheet(768)) == 4)
        #expect(PetSheet.columns(in: try sheet(1536)) == 8)
    }
}

@MainActor
struct PetDressTests {
    @Test func everyAnimationOfTheSmootherArtHasItsHeadMarked() throws {
        let dress = try #require(PetDress.shared)
        let sheet = try #require(PetSheet.golden)
        // Spinning round after his tail and rolling over are too quick to dress.
        for animation in PetAnimation.allCases where ![.chaseTail, .rollOver].contains(animation) {
            #expect(dress.covers(animation, count: sheet.count(animation)), "\(animation)")
        }
    }

    @Test func itemsAreCutToSize() throws {
        let dress = try #require(PetDress.shared)
        // Sizes measured on the sheet itself.
        let hat = try #require(dress.picture(PetDress.rainHat, side: false))
        #expect(abs(hat.width - 159) <= 2 && abs(hat.height - 91) <= 2)
        let glasses = try #require(dress.picture(PetDress.sunglasses, side: true))
        #expect(abs(glasses.width - 85) <= 2 && abs(glasses.height - 30) <= 2)
        let bow = try #require(dress.picture(PetDress.bowTie, side: false))
        #expect(abs(bow.width - 48) <= 2 && abs(bow.height - 24) <= 2)
    }

    @Test func aHatSitsOnTheHeadAndHidesUnderHeadphones() throws {
        let dress = try #require(PetDress.shared)
        let (_, place) = try #require(dress.placement(PetDress.beanie, animation: .idle, index: 0))
        // The brim's middle on the head's top (133, 50).
        #expect(abs(place.rect.minX + place.pivot.x - 133) < 3)
        #expect(abs(place.rect.minY + place.pivot.y - 50) < 3)
        #expect(dress.placement(PetDress.beanie, animation: .music, index: 0) == nil)
        #expect(dress.placement(PetDress.sunglasses, animation: .sleep, index: 0) == nil)
        // From behind (a spin), no bow tie.
        #expect(dress.placement(PetDress.bowTie, animation: .spin, index: 3) == nil)
    }
}

struct PetSurfaceTests {
    // A 1470 × 956 screen with the Dock: usable from y 64 to 923.
    private let screen = CGRect(x: 0, y: 64, width: 1470, height: 859)

    @Test func aWindowTopIsALedgeWhereNothingCoversIt() {
        let back = (id: 2, frame: CGRect(x: 100, y: 200, width: 600, height: 400))    // top at 600
        let front = (id: 1, frame: CGRect(x: 400, y: 300, width: 500, height: 400))   // covers 400…900 at y 600
        let ledges = PetSurfaceLogic.ledges(floorY: 64, screen: screen, windows: [front, back], petSize: 96)
        let backPieces = ledges.filter { $0.id == 2 }
        #expect(backPieces.count == 1)
        #expect(backPieces.first?.minX == 100 && backPieces.first?.maxX == 400)
        #expect(ledges.contains { $0.id == 1 && $0.y == 700 })
        #expect(ledges.contains { $0.isFloor })
    }

    @Test func noLedgeWithoutRoomUnderTheMenuBar() {
        // A maximised window's top is right under the menu bar: no room for him on it.
        let full = (id: 3, frame: CGRect(x: 0, y: 64, width: 1470, height: 859))
        let ledges = PetSurfaceLogic.ledges(floorY: 64, screen: screen, windows: [full], petSize: 96)
        #expect(!ledges.contains { $0.id == 3 })
    }

    @Test func heStandsOnTheHighestLedgeUnderHim() {
        let ledges = [
            PetLedge(id: 0, minX: 0, maxX: 1470, y: 64),
            PetLedge(id: 5, minX: 200, maxX: 500, y: 600),
        ]
        #expect(PetSurfaceLogic.support(x: 300, y: 600, in: ledges)?.id == 5)
        #expect(PetSurfaceLogic.support(x: 300, y: 400, in: ledges)?.id == 0)     // below it: the floor
        #expect(PetSurfaceLogic.support(x: 700, y: 600, in: ledges)?.id == 0)     // off its end: the floor
    }

    @Test func heJumpsOnlyToTopsWithinReach() {
        let ledges = [
            PetLedge(id: 0, minX: 0, maxX: 1470, y: 64),
            PetLedge(id: 6, minX: 300, maxX: 600, y: 200),     // 136 up: reachable
            PetLedge(id: 7, minX: 300, maxX: 600, y: 500),     // far too high
        ]
        #expect(PetSurfaceLogic.jumpTarget(x: 250, y: 64, in: ledges, petSize: 96)?.id == 6)
        #expect(PetSurfaceLogic.jumpTarget(x: 1200, y: 64, in: ledges, petSize: 96) == nil)
    }
}
