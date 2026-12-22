import CoreGraphics
import Foundation
import SwiftUI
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

    @Test func calledHomeFromTheOpenNotchHeShowsOnceItCloses() async throws {
        let activity = ActivityState()
        activity.notchIsOpen = true
        activity.petInNotch = true
        defer { activity.petInNotch = false }
        try await Task.sleep(for: .seconds(ActivityState.petArrivalDelay + 0.5))
        // In his garden: not under the notch as well.
        #expect(!activity.isPetPeeking)
        activity.notchIsOpen = false
        try await Task.sleep(for: .seconds(0.7))
        #expect(activity.ears == .pet)
    }

    @Test func seenComingHomeHeStaysLongerThanAPeek() {
        #expect(ActivityState.petFirstStay(arriving: true) == ActivityState.petArrivalSeconds)
        #expect(ActivityState.petFirstStay(arriving: false) == ActivityState.petPeekSeconds)
        #expect(ActivityState.petArrivalSeconds > ActivityState.petPeekSeconds)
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
        let frames = try #require(PetSheet.cut(image2, columns: 4, rows: 6))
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
        let step = PetSheet.duration(of: .music) / 36
        let index = { PetSheet.frameIndex(elapsed: $0, animation: .music, loops: $1, count: 36) }
        #expect(index(0, true) == 0)
        #expect(index(37.5 * step, true) == 1)
        #expect(index(37.5 * step, false) == 35)
        #expect(index(-1, true) == 0)
    }

    @Test func aMovementPicksItsFrameFromStartToEnd() {
        #expect(PetSheet.frameIndex(phase: 0, count: 31) == 0)
        #expect(PetSheet.frameIndex(phase: 0.5, count: 31) == 15)
        #expect(PetSheet.frameIndex(phase: 1, count: 31) == 30)
        #expect(PetSheet.frameIndex(phase: 7, count: 31) == 30)
        #expect(PetSheet.frameIndex(phase: -1, count: 31) == 0)
    }
}

struct PashaPlayTests {
    private func blank(width: Int, height: Int) -> CGImage? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }

    @Test func missingArtFallsBackToWhatThereIs() throws {
        let strip = try #require(blank(width: 1024, height: 256))
        #expect(PetSheet(strips: [.walk: strip]) == nil)
        let one = try #require(PetSheet(strips: [.idle: strip, .walk: strip, .held: strip]))
        #expect(one.has(.walk))
        #expect(!one.has(.run))
        #expect(one.resolved(.run) == .walk)
        #expect(one.resolved(.carry) == .walk)
        #expect(one.resolved(.jump) == .held)
        #expect(one.resolved(.happy) == .idle)
        #expect(one.count(.run) == 4)
        let two = try #require(PetSheet(strips: [.idle: strip, .run: strip]))
        #expect(two.resolved(.run) == .run)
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
        let phases = stride(from: CGFloat(500), through: -500, by: -50).map { PetLogic.leapPhase(speed: $0, launch: 500) }
        // Forward all the way, never back a picture, and off the crouches at both ends.
        #expect(zip(phases, phases.dropFirst()).allSatisfy { $0 < $1 })
        #expect(phases.first! > 0.1 && phases.last! < 1)
        // Falling faster than he took off (down past where he started) holds the last of them.
        #expect(PetLogic.leapPhase(speed: -900, launch: 500) == phases.last)
        #expect(PetLogic.leapPhase(speed: 10, launch: 0) == 0)
    }

    @Test func pawsKeepUpWithTheGround() {
        for (gait, speed, height) in [(PetAnimation.walk, 70.0, 96.0), (.run, 230, 96), (.run, 180, 60), (.carry, 42, 88)] {
            let rate = PetLogic.gaitRate(gait, speed: speed, height: height)
            // One cycle at that rate covers exactly one stride.
            let covered = speed * PetSheet.duration(of: gait) / rate
            #expect(abs(covered - Double(gait.stride!) * height) < 0.001)
        }
        #expect(PetLogic.gaitRate(.idle, speed: 70, height: 96) == 1)
        #expect(PetLogic.gaitRate(.walk, speed: 0, height: 96) == 1)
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

@MainActor
struct PetArtTests {
    @Test func everyAnimationIsDrawnSmoothly() throws {
        let sheet = try #require(PetSheet.golden)
        for animation in PetAnimation.allCases {
            #expect(sheet.has(animation), "\(animation)")
            // At least 11 pictures a second, 30 where he runs.
            let rate = Double(sheet.count(animation)) / animation.cycleSeconds
            #expect(rate >= (animation == .run ? 30 : 11), "\(animation): \(rate)")
            let last = try #require(sheet.frame(animation, sheet.count(animation) - 1), "\(animation)")
            #expect(last.width == last.height)
        }
        // Coming back to one that was let go in between.
        #expect(sheet.frame(.idle, 0) != nil)
    }

    /// The lowest row of `image` with him in it.
    private func lowestRow(_ image: CGImage) throws -> Int {
        let width = image.width, height = image.height
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try #require(context.data).bindMemory(to: UInt8.self, capacity: width * height * 4)
        return (0..<height).last { y in (0..<width).contains { pixels[(y * width + $0) * 4 + 3] > 128 } } ?? 0
    }

    @Test func heStandsOnTheSameGroundInEveryPose() throws {
        let sheet = try #require(PetSheet.golden)
        for animation in PetAnimation.allCases where animation.stance != .inTheAir {
            let rows = try (0..<sheet.count(animation)).map { try lowestRow(#require(sheet.frame(animation, $0))) }
            // Most of a run too; only its leap is off the ground.
            #expect(abs(rows.max()! - 246) <= 2, "\(animation): \(rows.max()!)")
            #expect(rows.sorted()[rows.count / 2] >= 243, "\(animation): \(rows)")
            if animation != .run { #expect(rows.min()! >= 243, "\(animation): \(rows.min()!)") }
        }
    }

    @Test func moreFramesPlayTheSameCycleMoreSmoothly() {
        let half = PetSheet.duration(of: .walk) / 2
        #expect(PetSheet.frameIndex(elapsed: half, animation: .walk, loops: true, count: 4) == 2)
        #expect(PetSheet.frameIndex(elapsed: half, animation: .walk, loops: true, count: 24) == 12)
        #expect(PetSheet.frameIndex(elapsed: 10, animation: .walk, loops: false, count: 24) == 23)
    }

    @Test func stoppingOutOfARunHeStandsOnAllFours() {
        let look = RoamingPetLook()
        look.show(.run, rate: 1.3)
        look.pause()
        #expect(look.animation == .stretch && !look.isPlaying && look.loops)
        // The ball stays in his mouth, and a held Pasha keeps dangling.
        look.show(.carry)
        look.pause()
        #expect(look.animation == .carry && !look.isPlaying)
        look.show(.held)
        look.isHeld = true
        look.pause()
        #expect(look.animation == .held && look.isPlaying)
    }

    @Test func framesInAStripComeFromItsShape() {
        #expect(PetSheet.frameCount(width: 6144, height: 256) == 24)
        #expect(PetSheet.frameCount(width: 100, height: 256) == 1)
        #expect(PetSheet.frameCount(width: 100, height: 0) == 1)
    }
}

@MainActor
struct PetDressTests {
    @Test func everyAnimationHasItsHeadMarkedInEveryFrame() throws {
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
        #expect(dress.placement(PetDress.bowTie, animation: .spin, index: 18) == nil)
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

struct PetFilmTests {
    /// Every animation he has makes a film with all its pictures, bare and dressed, and
    /// nothing of him (or his hat) is cut off at the edge of the part that's kept.
    @Test(arguments: PetAnimation.allCases)
    @MainActor func everyAnimationMakesAFilm(_ animation: PetAnimation) throws {
        let sheet = try #require(PetSheet.golden)
        guard sheet.has(animation) else { return }
        for outfit in [nil, PetOutfit.partyHat] {
            let film = sheet.film(animation, pixels: 64, outfit: outfit, dress: PetDress.shared)
            #expect(film.pictures.count == sheet.count(animation))
            #expect(film.part.width > 0.2 && film.part.height > 0.2)
            let first = try #require(film.pictures.first)
            #expect(film.pictures.allSatisfy { $0.width == first.width && $0.height == first.height })
            // The room round the frame is 3/16 of it: reaching its edge would mean a cut.
            #expect(film.part.minX > -0.1875 && film.part.maxX < 1.1875)
            #expect(film.part.maxY < 1.1875)
        }
    }

    @Test @MainActor func aFilmIsThereOnceItIsMade() throws {
        let sheet = try #require(PetSheet.golden)
        let made = sheet.film(.walk, pixels: 51, outfit: nil, dress: nil)
        #expect(sheet.keptFilm(.walk, pixels: 51, outfit: nil, dress: nil)?.pictures.count == made.pictures.count)
        #expect(sheet.keptFilm(.walk, pixels: 52, outfit: nil, dress: nil) == nil)
    }

    /// The balloon and the garden make a new view for him: he's there from its first moment, even
    /// when his film isn't made yet, and keeps his pose while the next one is.
    @Test @MainActor func aNewViewIsNeverEmpty() throws {
        let sheet = try #require(PetSheet.golden)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 77, height: 77), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = PetFilmView(sheet: sheet)
        view.frame = CGRect(x: 0, y: 0, width: 77, height: 77)
        window.contentView = view
        let pixels = Int((77 * window.backingScaleFactor).rounded())
        var reel = PetReel(animation: .held, started: Date(), isPlaying: true, loops: true, phase: nil, rate: 1, flipped: false, outfit: nil)
        try #require(sheet.keptFilm(.held, pixels: pixels, outfit: nil, dress: PetDress.shared) == nil)
        view.show(reel)
        let film = try #require(view.layer?.sublayers?.first)
        #expect(film.contents != nil)
        reel.animation = .sleep
        view.show(reel)
        #expect(film.contents != nil)
    }

    @Test func aStoppedReelHoldsAPicture() {
        let start = Date(timeIntervalSince1970: 0)
        var reel = PetReel(animation: .walk, started: start, isPlaying: true, loops: true, phase: nil, rate: 1, flipped: false, outfit: nil)
        #expect(reel.stillFrame(count: 24, at: start.addingTimeInterval(1)) == nil)
        reel.isPlaying = false
        #expect(reel.stillFrame(count: 24, at: start.addingTimeInterval(1)) == 0)
        reel.isPlaying = true
        reel.loops = false
        // A single cycle plays, then holds its last picture.
        #expect(reel.stillFrame(count: 24, at: start) == nil)
        #expect(reel.stillFrame(count: 24, at: start.addingTimeInterval(60)) == 23)
        reel.phase = 0.5
        #expect(reel.stillFrame(count: 31, at: start) == 15)
    }
}

struct ReduceMotionTests {
    /// He stays where he is, whatever he had in mind.
    @Test func heStaysWhereHeIs() {
        for move in PetLogic.Move.allCases {
            #expect([.sit, .fidget, .snooze].contains(PetLogic.calm(move)))
        }
        #expect(PetLogic.calm(.snooze) == .snooze)
    }

    @Test func nothingBounces() {
        #expect(Motion.spring(duration: 0.5, bounce: 0.4, reduced: true) == Motion.still)
        #expect(Motion.spring(duration: 0.5, bounce: 0.4, reduced: false) == .spring(duration: 0.5, bounce: 0.4))
    }
}
