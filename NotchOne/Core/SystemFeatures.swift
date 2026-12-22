import SwiftUI

/// What NotchOne does through macOS features Apple doesn't document. A new macOS can drop one:
/// the rest keeps working, and Settings → Integrations says what doesn't.
enum SystemFeature: String, CaseIterable, Identifiable, Sendable {
    case brightness
    case keyboardLight
    case displayConnection
    case lock
    case lockScreenCard
    case nowPlayingEverywhere

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .brightness: "Brightness of the Mac's own screen"
        case .keyboardLight: "Keyboard light"
        case .displayConnection: "Disconnecting a display"
        case .lock: "Lock button"
        case .lockScreenCard: "Now Playing on the lock screen"
        case .nowPlayingEverywhere: "Now Playing from other apps"
        }
    }

    /// What happens instead, when something does.
    var fallback: LocalizedStringKey? {
        switch self {
        case .lock: "Turns the screen off instead."
        case .nowPlayingEverywhere: "Music and Spotify still work."
        default: nil
        }
    }
}

@MainActor
@Observable
final class SystemFeatures {
    static let shared = SystemFeatures()

    /// MediaRemote is loaded by a helper, which says when it can't (see `SystemNowPlaying`).
    var hasMediaRemote = true

    /// Whether macOS has it at all; a Mac with its lid closed still has its screen's brightness.
    func has(_ feature: SystemFeature) -> Bool {
        #if DEBUG
        // -debugMissingFeatures lock,brightness shows them as missing.
        if LayoutLogic.contains(feature.rawValue, in: UserDefaults.standard.string(forKey: "debugMissingFeatures") ?? "") { return false }
        #endif
        return switch feature {
        case .brightness: DisplayBrightness.isAvailable
        case .keyboardLight: KeyboardBacklight.isAvailable
        case .displayConnection: DisplayConnection.isAvailable
        case .lock: MacLock.isAvailable
        case .lockScreenCard: SkyLightSpace.isAvailable
        case .nowPlayingEverywhere: hasMediaRemote
        }
    }

    var missing: [SystemFeature] { SystemFeature.allCases.filter { !has($0) } }
}
