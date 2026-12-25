import Foundation

/// What changed in one release, as the notch shows it after an update (and the site's
/// changelog lists it).
struct ReleaseNotes: Equatable, Sendable {
    /// The version number inside, "0.9.2"; people see `UpdateLogic.label` of it.
    let version: String
    let items: [String]
}

enum WhatsNew {
    /// The last version whose notes were shown (or skipped, on a first install).
    static let seenKey = "whatsNewSeenVersion"

    /// Newest first. Add the coming release at the top when its build is made.
    static var releases: [ReleaseNotes] {
        [
            ReleaseNotes(version: "0.9.7", items: [
                String(localized: "Pasha's run, a little game in his garden: press Run on his tab and jump over what's in his way, through eight levels in eight places or on and on without end."),
                String(localized: "Balls and bones on the way earn him stars. All 24 of them bring him a superhero cape, to wear in the notch and out on the screen."),
                String(localized: "His clothes fit him from every side: the raincoat covers his back, the scarf goes round his neck and flies behind him, and hats stay on when he tilts his head."),
            ]),
            ReleaseNotes(version: "0.9.6", items: [
                String(localized: "Pasha moves like a real dog: every one of his motions is redrawn, and his paws keep up with the ground when he walks and runs."),
                String(localized: "Notifications show longer titles on two lines, and the notch grows to fit them. Rest the pointer on a tab's icon to see its name."),
                String(localized: "Easier to read: clearer text on the glass, and a Large text size in Settings → Appearance."),
                String(localized: "NotchOne follows the Mac's Reduce Motion setting, and its controls have names for VoiceOver."),
                String(localized: "Fixes: NotchOne uses far less memory when left running, the Allow buttons work on macOS 27.3, the Privacy page no longer freezes the app, volume and brightness show in the notch on external displays, and Pasha no longer vanishes after you call him home."),
            ]),
            ReleaseNotes(version: "0.9.5", items: [
                String(localized: "Fixes: a monitor NotchOne took out of the display layout always comes back now, also when NotchOne quits unexpectedly."),
            ]),
            ReleaseNotes(version: "0.9.4", items: [
                String(localized: "The notch moves like the iPhone's Dynamic Island: rest the pointer on it and it swells a little, then opens with a gentle bounce. In click mode it gives like a button when you press it."),
                String(localized: "Nothing sits beside the notch any more: it stays out of sight until something happens, then opens downward, right under the notch."),
                String(localized: "When music starts, sound bars fill the strip under the notch for a moment, in the colours of the album cover."),
                String(localized: "Pasha peeks out from under the notch now and then, and finds his way to the notch on whichever display it's on."),
                String(localized: "On displays without a notch, the pill now fits inside the menu bar. Fixes: Pasha no longer jumps to the main display when you drop him on another one."),
            ]),
            ReleaseNotes(version: "0.9.3", items: [
                String(localized: "Pasha moves more smoothly, has new moments like sniffing, yawning and chasing his tail, and wears his outfit in every pose."),
                String(localized: "Pasha stands on the Dock and on top of your windows, and rides along when you move one."),
                String(localized: "Volume and brightness right on Home, next to new, simpler buttons."),
                String(localized: "A cleaner look: the glass flows out of the notch without a frame, and Home and Now Playing use their room better."),
                String(localized: "Fixes: downloads no longer land on Pasha twice, the Privacy page shows each permission as it really is and opens the right place in System Settings, and displays without a notch now get the pill shape."),
            ]),
            ReleaseNotes(version: "0.9.2", items: [
                String(localized: "A new setup tour: pick the look, size, screens, tabs, Pasha and your monitors right in the notch."),
                String(localized: "NotchOne now speaks German and Spanish."),
                String(localized: "The glass colour shows clearly; with album tint on, the album's colour takes over while music plays."),
                String(localized: "Name your monitor's inputs right in the notch."),
                String(localized: "In Pasha's garden you can pick a toy to play with, and he wears his outfit out on the screen too."),
                String(localized: "Fixes: menus in Settings no longer close the notch, switching the language and opening at login work again, and Settings tells you when a permission is missing."),
            ]),
            ReleaseNotes(version: "0.9.1", items: [
                String(localized: "The first beta: NotchOne carries beta numbers until the 1.0 launch."),
                String(localized: "A longer tour that sets things up as you go."),
                String(localized: "Many fixes in Settings."),
            ]),
        ]
    }

    /// The notes to show at launch: releases after `seen`, up to and including `current`.
    /// Nothing on a first install (the tour shows instead). An update from a build made
    /// before these notes existed (`seen` is nil, no tour pending) shows the current release.
    static func pending(seen: String?, current: String, tourPending: Bool, releases: [ReleaseNotes]) -> [ReleaseNotes] {
        if tourPending { return [] }
        let after = seen ?? releases.first { UpdateLogic.isNewer(current, than: $0.version) }?.version ?? "0"
        return releases.filter {
            UpdateLogic.isNewer($0.version, than: after) && !UpdateLogic.isNewer($0.version, than: current)
        }
    }
}
