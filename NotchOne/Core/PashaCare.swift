import AppKit
import Observation

/// Pasha's bowls. They empty slowly over the day and you fill them from his tab. Nothing bad
/// happens when they're empty: they just look empty.
enum PashaCareLogic {
    /// A full food bowl lasts this long.
    static let foodLasts: TimeInterval = 6 * 3600
    /// Fresh water lasts this long.
    static let waterLasts: TimeInterval = 4 * 3600

    static func isFull(filledAt: Date?, lasts: TimeInterval, now: Date) -> Bool {
        guard let filledAt else { return false }
        let age = now.timeIntervalSince(filledAt)
        return age >= 0 && age < lasts
    }
}

@MainActor
@Observable
final class PashaCare {
    enum Key {
        static let food = "pashaFoodFilledAt"
        static let water = "pashaWaterFilledAt"
        static let played = "pashaPlayedAt"
        static let wished = "pashaWishedAt"
        static let met = "pashaMetAt"
        static let celebrated = "pashaCelebratedDay"
    }

    private(set) var foodFilledAt: Date?
    private(set) var waterFilledAt: Date?
    private(set) var playedAt: Date?
    private(set) var wishedAt: Date?
    /// Since when you've been at the Mac without a five-minute break.
    @ObservationIgnored private var workingSince = Date()
    @ObservationIgnored private let defaults: UserDefaults

    /// He's napping in his bed, or inside his house, until then. Kept here so closing and
    /// opening the notch doesn't wake him or bring him out.
    @ObservationIgnored var napUntil: Date?
    @ObservationIgnored var insideUntil: Date?

    /// While his tab is open: where he stands in the middle of his garden, on screen (bottom-left
    /// origin, his full sprite square), and the bottom edge of the open notch. Pasha out on the
    /// screen comes back to exactly there, and leaves from there.
    @ObservationIgnored weak var gardenMarker: NSView?

    /// Measured when asked, so it's right wherever the notch is by then.
    var gardenSpot: CGRect? {
        guard let marker = gardenMarker, let window = marker.window, window.isVisible else { return nil }
        return window.convertToScreen(marker.convert(marker.bounds, to: nil))
    }

    /// Just under the open notch's tab bar, below his garden.
    var gardenBottom: CGFloat? { gardenSpot.map { $0.minY - 112 } }

    /// The day you turned him on.
    private(set) var metAt: Date?

    /// Set by Pasha while he's out on the screen: says something in his bubble.
    @ObservationIgnored var speak: ((String) -> Void)?
    /// Set by Pasha while he's out on the screen: a new screenshot or download to fetch.
    @ObservationIgnored var onNewFile: ((URL, NSImage?) -> Void)?
    /// Set by Pasha while he's out on the screen: the Mac was just plugged in.
    @ObservationIgnored var onCharging: (() -> Void)?

    /// Set by Pasha while he's out on the screen: calls him back into the notch.
    @ObservationIgnored var callHome: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        foodFilledAt = defaults.object(forKey: Key.food) as? Date
        waterFilledAt = defaults.object(forKey: Key.water) as? Date
        playedAt = defaults.object(forKey: Key.played) as? Date
        wishedAt = defaults.object(forKey: Key.wished) as? Date
        metAt = defaults.object(forKey: Key.met) as? Date
    }

    /// Remembers the day you met, the first time he's turned on.
    func meet(now: Date = Date()) {
        guard metAt == nil else { return }
        metAt = now
        defaults.set(now, forKey: Key.met)
    }

    func daysTogether(now: Date = Date()) -> Int? {
        metAt.map { PetLogic.daysTogether(since: $0, now: now) }
    }

    /// Today's day number if it's a milestone not celebrated yet; marks it celebrated.
    func milestoneToCelebrate(now: Date = Date()) -> Int? {
        guard let day = daysTogether(now: now), PetLogic.isMilestone(day: day),
              defaults.integer(forKey: Key.celebrated) != day else { return nil }
        defaults.set(day, forKey: Key.celebrated)
        return day
    }

    /// Someone played with him or petted him.
    func played(now: Date = Date()) {
        playedAt = now
        defaults.set(now, forKey: Key.played)
    }

    /// What he'd like to say now, if anything; saying it starts the wait for the next one.
    /// `idleSeconds` is how long the Mac has had no input.
    func nextWish(idleSeconds: TimeInterval, now: Date = Date()) -> PetLogic.Wish? {
        if idleSeconds >= 5 * 60 { workingSince = now }
        // Never played with yet: counts from now, so he doesn't ask to play on day one.
        let played = playedAt ?? now
        let wish = PetLogic.wish(
            hasFood: hasFood(now: now),
            hasWater: hasWater(now: now),
            sincePlay: now.timeIntervalSince(played),
            workingFor: now.timeIntervalSince(workingSince),
            sinceLastWish: wishedAt.map { now.timeIntervalSince($0) } ?? PetLogic.wishGap
        )
        if wish != nil {
            wishedAt = now
            defaults.set(now, forKey: Key.wished)
            if wish == .rest { workingSince = now }
        }
        return wish
    }

    func hasFood(now: Date = Date()) -> Bool {
        PashaCareLogic.isFull(filledAt: foodFilledAt, lasts: PashaCareLogic.foodLasts, now: now)
    }

    func hasWater(now: Date = Date()) -> Bool {
        PashaCareLogic.isFull(filledAt: waterFilledAt, lasts: PashaCareLogic.waterLasts, now: now)
    }

    func fillFood(now: Date = Date()) {
        foodFilledAt = now
        defaults.set(now, forKey: Key.food)
    }

    func fillWater(now: Date = Date()) {
        waterFilledAt = now
        defaults.set(now, forKey: Key.water)
    }
}

extension ActivityState {
    /// What Pasha wears right now (see `PetLogic.outfit`).
    var pashaOutfit: PetOutfit? { pashaOutfit(forTheWeather: true) }

    /// The same, or with the weather outside left out.
    func pashaOutfit(forTheWeather: Bool) -> PetOutfit? {
        let now = weather.snapshot
        let defaults = UserDefaults.standard
        #if DEBUG
        if let sky = defaults.string(forKey: "debugPashaSky") {
            return sky == "party" ? .partyHat : sky == "rain" ? .raincoat : sky == "snow" ? .winter : .sunglasses
        }
        #endif
        return PetLogic.outfit(
            condition: now?.condition,
            temperature: now?.temperature,
            isDay: now?.isDay ?? true,
            celebrating: PetLogic.isCelebrating(daysTogether: pasha.daysTogether()),
            dressForWeather: forTheWeather && defaults.bool(forKey: SettingsKey.petDressForWeather, default: SettingsDefault.petDressForWeather),
            accessory: defaults.value(forKey: SettingsKey.petAccessory, default: SettingsDefault.petAccessory)
        )
    }

    /// The weather in Pasha's garden.
    var pashaSky: PetSky {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "debugPashaSky") {
        case "rain": return .rain
        case "snow": return .snow
        default: break
        }
        #endif
        return PetLogic.sky(weather.snapshot?.condition)
    }
}
