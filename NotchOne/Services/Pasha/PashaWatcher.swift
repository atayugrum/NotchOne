import Foundation

/// Keeps an eye on a few things for Pasha while he's on: a meeting about to start, the
/// battery running low or the Mac being plugged in, and a day worth celebrating. He says
/// each once, in his bubble when he's out on the screen, under the notch otherwise.
@MainActor
final class PashaWatcher {
    private let activity: ActivityState
    private var timer: Timer?
    private var announcedMeeting: String?
    private var saidTired = false
    private var wasPluggedIn: Bool?

    init(activity: ActivityState) {
        self.activity = activity
    }

    func start() {
        activity.pasha.meet()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer?.tolerance = 5
        check()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func check(now: Date = Date()) {
        // A visit of his own is over: clearing it brings him back out (settings change).
        let visitUntil = UserDefaults.standard.double(forKey: SettingsKey.petVisitUntil)
        if visitUntil > 0, !PetLogic.isVisiting(until: visitUntil, now: now) {
            UserDefaults.standard.removeObject(forKey: SettingsKey.petVisitUntil)
        }

        if let event = activity.calendar.next, PetLogic.meetingSoon(start: event.start, now: now) {
            let key = "\(event.title)|\(event.start.timeIntervalSince1970)"
            if key != announcedMeeting {
                announcedMeeting = key
                say(String(localized: "Your meeting starts soon: \(event.title)"))
            }
        }

        let battery = activity.battery
        if PetLogic.isTired(percent: battery?.percent, pluggedIn: battery?.isPluggedIn) {
            if !saidTired {
                saidTired = true
                say(String(localized: "I'm getting sleepy… my battery's low."))
            }
        } else if battery?.isPluggedIn == true {
            saidTired = false
        }
        if let plugged = battery?.isPluggedIn {
            if wasPluggedIn == false, plugged { activity.pasha.onCharging?() }
            wasPluggedIn = plugged
        }

        if let day = activity.pasha.milestoneToCelebrate(now: now) {
            say(String(localized: "Today is our day \(day) together! 🎉"))
        }
    }

    private func say(_ text: String) {
        if let speak = activity.pasha.speak {
            speak(text)
        } else {
            activity.live.handle(.say(text: "\(RoamingPet.name): \(text)"))
        }
    }
}
