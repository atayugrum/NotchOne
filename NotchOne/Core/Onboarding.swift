import Foundation

/// The bottom-bar item a tour step points at. The rest of the bar dims.
enum SpotlightTarget: Equatable, Sendable {
    case tabBar
    case actions
}

/// One page of the first-launch tour (and of the `?` tutorial).
enum OnboardingStep: String, CaseIterable, Identifiable, Sendable {
    case welcome
    case newLook
    case look
    case screens
    case monitors
    case tabs
    case tabList
    case pasha
    case drop
    case shortcuts
    case permissions
    case features
    case done

    var id: String { rawValue }

    /// The onboarding version that added this step. A later version shows only its new
    /// steps to people who saw an older one ("what's new").
    var since: Int {
        switch self {
        case .welcome, .tabs, .drop, .shortcuts, .done: 1
        // Version 2: every permission is asked from its own button.
        case .permissions: 2
        // Version 3: things that start off, so nobody has to find them in Settings.
        case .features: 3
        // Version 4: the Ada design (tab icons, Home's today and quick actions, sound bars).
        case .newLook: 4
        // Version 5: set everything up here, so nobody has to go into Settings afterwards.
        case .look, .screens, .monitors, .tabList, .pasha: 5
        }
    }

    var target: SpotlightTarget? {
        switch self {
        case .welcome: nil
        case .newLook, .tabs: .tabBar
        case .done: .actions
        case .tabList: .tabBar
        case .look, .screens, .monitors, .pasha, .drop, .shortcuts, .permissions, .features: nil
        }
    }

    var symbol: String {
        switch self {
        case .welcome: "sparkles"
        case .newLook: "wand.and.stars"
        case .look: "paintpalette"
        case .screens: "macwindow.on.rectangle"
        case .monitors: "display.2"
        case .tabList: "list.bullet"
        case .pasha: "pawprint.fill"
        case .tabs: "square.grid.2x2"
        case .drop: "tray.and.arrow.down"
        case .shortcuts: "command"
        case .permissions: "hand.raised"
        case .features: "switch.2"
        case .done: "checkmark"
        }
    }

    var title: String {
        switch self {
        case .welcome: String(localized: "Welcome to NotchOne")
        case .newLook: String(localized: "A new look")
        case .look: String(localized: "Make it yours")
        case .screens: String(localized: "Size and screens")
        case .monitors: String(localized: "Your monitors")
        case .tabList: String(localized: "Pick your tabs")
        case .pasha: String(localized: "Meet Pasha")
        case .tabs: String(localized: "Everything has a tab")
        case .drop: String(localized: "Drop files on the notch")
        case .shortcuts: String(localized: "Keyboard shortcuts")
        case .permissions: String(localized: "Optional permissions")
        case .features: String(localized: "Turn on what you want")
        case .done: String(localized: "You're all set")
        }
    }

    var message: String {
        switch self {
        case .welcome:
            String(localized: "Your notch now shows what's playing, your next event, the weather, your devices and running jobs. Open it and Home puts what matters right now up front.")
        case .newLook:
            String(localized: "No more boxes: with nothing playing, Home shows today and big buttons for what you use most. The sound bars beside the closed notch move with your music, and Settings → Displays can control your external monitors.")
        case .look:
            String(localized: "Choose how the notch looks: solid black or glass, how much glass, and its colour. Every change shows on the notch right away.")
        case .screens:
            String(localized: "Full shows every tab; Compact opens a small notch with one row. Pick the size, and which displays get a notch, including ones without a real notch.")
        case .monitors:
            String(localized: "NotchOne can set the brightness, volume and input of external monitors over their cable. Turn it on, name each input after what's plugged into it and mark the one this Mac is on.")
        case .tabList:
            String(localized: "Turn off the tabs you won't use and put the ones you will in your order. The bar below follows as you go.")
        case .pasha:
            String(localized: "A golden retriever who lives on your screen or in the notch. He naps when you step away, plays fetch and carries new files to the Shelf. Turn him off if you'd rather work alone.")
        case .tabs:
            String(localized: "Each icon at the bottom is a page. Click one, swipe sideways or turn the mouse wheel to move between them. Next, choose which pages to keep.")
        case .drop:
            String(localized: "Drag files onto the notch to keep them on the Shelf, send them with AirDrop, or convert and compress images and PDFs.")
        case .shortcuts:
            String(localized: "These work from any app, even while the notch is closed.")
        case .permissions:
            String(localized: "NotchOne asks for nothing until you press a button here. Each one is only for the feature next to it; skip any, and turn them on later in Settings → Privacy.")
        case .features:
            String(localized: "These start off. You can change them any time in Settings.")
        case .done:
            String(localized: "Settings are behind the gear at the bottom right, and the tour is in Settings → About if you want to see it again.")
        }
    }
}

enum OnboardingLogic {
    /// Bump when steps are added; give the new steps this `since`.
    static let currentVersion = 5

    static func steps(seenVersion: Int) -> [OnboardingStep] {
        OnboardingStep.allCases.filter { $0.since > seenVersion }
    }

    /// The first launch shows the tour; later launches show only steps added since.
    static func pendingSteps(_ defaults: UserDefaults = .standard) -> [OnboardingStep] {
        steps(seenVersion: defaults.integer(forKey: SettingsKey.onboardingVersion))
    }

    static func markSeen(_ defaults: UserDefaults = .standard) {
        defaults.set(currentVersion, forKey: SettingsKey.onboardingVersion)
    }
}
