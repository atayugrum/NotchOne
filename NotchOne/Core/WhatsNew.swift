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
