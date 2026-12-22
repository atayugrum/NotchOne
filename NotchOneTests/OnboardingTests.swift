import Foundation
import Testing
@testable import NotchOne

struct OnboardingLogicTests {
    @Test func firstLaunchShowsEveryStepButWhatsNew() {
        #expect(OnboardingLogic.steps(seenVersion: 0) == OnboardingStep.allCases.filter { $0 != .newLook && $0 != .whatsNew })
        #expect(OnboardingLogic.fullTour.first == .welcome)
        #expect(OnboardingLogic.fullTour.last == .done)
    }

    @Test func noSettingIsAskedTwice() {
        // The tour once asked for the mode in two steps and the sound bars in two.
        #expect(Set(OnboardingLogic.fullTour).count == OnboardingLogic.fullTour.count)
        #expect(!OnboardingLogic.fullTour.contains(.newLook))
    }

    @Test func seenTourShowsNothing() {
        #expect(OnboardingLogic.steps(seenVersion: OnboardingLogic.currentVersion).isEmpty)
    }

    @Test func everyStepBelongsToAShippedVersion() {
        #expect(OnboardingStep.allCases.allSatisfy { (1...OnboardingLogic.currentVersion).contains($0.since) })
    }

    @Test func pendingStepsReadTheSavedVersion() {
        let name = "notchone-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(OnboardingLogic.pendingSteps(defaults) == OnboardingLogic.fullTour)
        OnboardingLogic.markSeen(defaults)
        #expect(OnboardingLogic.pendingSteps(defaults).isEmpty)
    }

    @Test func turningOnMirrorUnhidesOnlyMirror() {
        #expect(AppearanceLogic.showing(.mirror, hidden: "mirror") == "")
        #expect(AppearanceLogic.showing(.mirror, hidden: "clipboard,mirror,timer") == "clipboard,timer")
        #expect(AppearanceLogic.showing(.mirror, hidden: "timer") == "timer")
    }
}

@MainActor
struct TourInNotchTests {
    private func makeModel(mode: NotchMode = .full) -> (NotchViewModel, UserDefaults, String) {
        let metrics = NotchMetrics(notchRect: CGRect(x: 865, y: 1050, width: 190, height: 30), hasHardwareNotch: false)
        let model = NotchViewModel(activity: ActivityState(), metrics: metrics, panelFrame: CGRect(x: 576, y: 600, width: 768, height: 480))
        let name = "notchone-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.set(NotchOutline.pill.rawValue, forKey: SettingsKey.notchOutline)
        defaults.set(mode.rawValue, forKey: SettingsKey.notchMode)
        model.applySettings(defaults)
        model.tourDefaults = defaults
        return (model, defaults, name)
    }

    @Test func tourProgressOutlivesTheNotchWindow() {
        let (model, defaults, name) = makeModel()
        defer { defaults.removePersistentDomain(forName: name) }
        model.startTour([.welcome, .screens, .done])
        model.nextTourStep()
        let kept = try? #require(model.activity.tourInProgress)
        #expect(kept?.steps == [.welcome, .screens, .done])
        #expect(kept?.index == 1)
        // A notch window remade mid-tour starts from what was kept.
        let (other, otherDefaults, otherName) = makeModel()
        defer { otherDefaults.removePersistentDomain(forName: otherName) }
        other.startTour(kept?.steps ?? [], at: kept?.index ?? 0)
        #expect(other.tourStep == .screens)
        other.endTour()
        #expect(other.activity.tourInProgress == nil)
    }

    @Test func monitorsStepTakesTypingForInputNames() {
        let (model, defaults, name) = makeModel()
        defer { defaults.removePersistentDomain(forName: name) }
        model.startTour([.look, .monitors])
        #expect(!model.wantsKeyboard)
        model.nextTourStep()
        #expect(model.tourStep == .monitors)
        #expect(model.wantsKeyboard)
    }

    @Test func tourOpensButCanBeClosed() {
        let (model, defaults, name) = makeModel()
        defer { defaults.removePersistentDomain(forName: name) }
        model.startTour()
        #expect(model.isOpen)
        #expect(model.tourStep == .welcome)
        #expect(model.isPinnedOpen)
        model.release()
        #expect(!model.isPinnedOpen)
        model.close()
        #expect(model.tourStep == .welcome)
    }

    @Test func tourUsesTheFullNotchInCompactMode() {
        let (model, defaults, name) = makeModel(mode: .compact)
        defer { defaults.removePersistentDomain(forName: name) }
        model.open()
        #expect(model.showsCompact)
        model.startTour()
        #expect(!model.showsCompact)
        #expect(model.openSize == NotchLayout.tourSize(base: model.baseOpenSize))
    }

    @Test func stepsMoveAndTheLastOneFinishes() {
        let (model, defaults, name) = makeModel()
        defer { defaults.removePersistentDomain(forName: name) }
        model.startTour([.welcome, .done])
        model.previousTourStep()
        #expect(model.tourStep == .welcome)
        model.nextTourStep()
        #expect(model.tourStep == .done)
        #expect(defaults.integer(forKey: SettingsKey.onboardingVersion) == 0)
        model.nextTourStep()
        #expect(model.tourStep == nil)
        #expect(defaults.integer(forKey: SettingsKey.onboardingVersion) == OnboardingLogic.currentVersion)
    }

    @Test func closingKeepsTheTourForNextTime() {
        let (model, defaults, name) = makeModel()
        defer { defaults.removePersistentDomain(forName: name) }
        model.startTour()
        model.nextTourStep()
        let step = model.tourStep
        model.close()
        model.open()
        #expect(model.tourStep == step)
        #expect(defaults.integer(forKey: SettingsKey.onboardingVersion) == 0)
    }

    @Test func tourReplacesSettings() {
        let (model, defaults, name) = makeModel()
        defer { defaults.removePersistentDomain(forName: name) }
        model.openSettings(.about)
        model.startTour()
        #expect(model.settingsPage == nil)
        #expect(model.tourStep == .welcome)
    }
}

struct PermissionGateTests {
    @Test func nothingIsRequestedOnAFreshInstall() {
        let name = "notchone-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(PermissionGate.requested(defaults).isEmpty)
        // Folders can't be checked without touching them, so they wait for the button.
        #expect(!PermissionGate.allows(.folders, defaults))
    }

    @Test func aButtonPressIsRemembered() {
        let name = "notchone-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        PermissionGate.markRequested(.folders, defaults)
        PermissionGate.markRequested(.bluetooth, defaults)
        PermissionGate.markRequested(.folders, defaults)
        #expect(PermissionGate.requested(defaults) == [.folders, .bluetooth])
        #expect(defaults.string(forKey: PermissionGate.key) == "bluetooth,folders")
        #expect(PermissionGate.allows(.folders, defaults))
    }

    @Test func systemAudioWaitsForItsButton() {
        let name = "notchone-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        // System Audio Recording can't be checked without listening, so the sound bars
        // run their own loops until the button is pressed.
        #expect(!PermissionGate.allows(.systemAudio, defaults))
        PermissionGate.markRequested(.systemAudio, defaults)
        #expect(PermissionGate.allows(.systemAudio, defaults))
    }

    @Test func earlierUsersSeeOnlyTheStepsAddedSince() {
        let setUp: [OnboardingStep] = [.look, .screens, .tabs, .pasha, .monitors]
        #expect(OnboardingLogic.steps(seenVersion: 1) == [.newLook] + setUp + [.permissions, .features])
        #expect(OnboardingLogic.steps(seenVersion: 2) == [.newLook] + setUp + [.features])
        #expect(OnboardingLogic.steps(seenVersion: 3) == [.newLook] + setUp)
        #expect(OnboardingLogic.steps(seenVersion: 4) == setUp)
    }

    @Test func chosenAppsOnlyIsntTheWholeMac() {
        #expect(AccessibilityAccess.resolve(wholeMac: true, trusted: true) == .wholeMac)
        #expect(AccessibilityAccess.resolve(wholeMac: false, trusted: true) == .someApps)
        #expect(AccessibilityAccess.resolve(wholeMac: false, trusted: false) == .off)
    }

    @Test func beforeMacOS273TheOneAnswerCounts() {
        #expect(AccessibilityAccess.resolve(wholeMac: nil, trusted: true) == .wholeMac)
        #expect(AccessibilityAccess.resolve(wholeMac: nil, trusted: false) == .off)
    }

    @Test func theStepsShowOnlyWhereYouAddTheAppYourself() {
        #expect(AccessibilityAccess.steps(for: .off, addedByHand: true) != nil)
        #expect(AccessibilityAccess.steps(for: .someApps, addedByHand: true) != nil)
        #expect(AccessibilityAccess.steps(for: .wholeMac, addedByHand: true) == nil)
        #expect(AccessibilityAccess.steps(for: .off, addedByHand: false) == nil)
    }

    /// The names are looked up at run time, so a typo or a rename would go unnoticed.
    @Test func macOS273AnswersAboutTheWholeMac() {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let has = version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3)
        #expect(AccessibilityAccess.addedByHand == has)
    }

    @Test func grantingAccessibilityEndsTheFlowWithSettingsStillOpen() {
        #expect(SystemPromptWatcher.flowFinished(trustedAtStart: false, trustedNow: true, promptLevel: nil))
        #expect(!SystemPromptWatcher.flowFinished(trustedAtStart: false, trustedNow: false, promptLevel: nil))
        #expect(!SystemPromptWatcher.flowFinished(trustedAtStart: true, trustedNow: true, promptLevel: nil))
        #expect(!SystemPromptWatcher.flowFinished(trustedAtStart: false, trustedNow: true, promptLevel: 0))
    }
}

@MainActor
struct NotchLevelTests {
    private func stepsAside(prompt: Int? = nil, settings: Bool = false, flow: Bool = false, open: Bool = true, steps: Bool = false) -> Bool {
        SystemPromptWatcher.stepsAside(
            promptLevel: prompt, settingsInFront: settings, inPermissionFlow: flow, notchOpen: open, stepsInNotch: steps
        )
    }

    @Test func theNotchStaysAboveAppsAtEveryPromptLevel() {
        #expect(SystemPromptWatcher.level(promptLevel: nil) == SystemPromptWatcher.normalLevel)
        #expect(SystemPromptWatcher.level(promptLevel: 0) == SystemPromptWatcher.normalLevel)
        #expect(SystemPromptWatcher.level(promptLevel: 8) == SystemPromptWatcher.belowPrompts)
        #expect(SystemPromptWatcher.level(promptLevel: 25) == SystemPromptWatcher.belowPrompts)
    }

    @Test func theOpenNotchStepsAsideForTheAccessibilityPrompt() {
        #expect(stepsAside(prompt: 0, flow: true))
        #expect(!stepsAside(prompt: 0, flow: true, open: false))
        #expect(!stepsAside(prompt: 8, flow: true))
    }

    @Test func aWindowAlreadyOnScreenNeverHidesTheNotch() {
        #expect(!stepsAside(prompt: 0))
    }

    @Test func settingsOnlyMoveTheNotchDuringAPermissionFlow() {
        #expect(stepsAside(settings: true, flow: true))
        #expect(!stepsAside(settings: true))
        #expect(!stepsAside(settings: true, flow: true, open: false))
    }

    @Test func theStepsStayReadableNextToSettings() {
        #expect(!stepsAside(settings: true, flow: true, steps: true))
        #expect(stepsAside(prompt: 0, settings: true, flow: true, steps: true))
    }
}

@MainActor
struct PromptDetectionTests {
    @Test func theLocationPromptCounts() {
        #expect(SystemPromptWatcher.isPrompt(owner: "CoreLocationAgent", level: 25))
        #expect(SystemPromptWatcher.isPrompt(owner: "UserNotificationCenter", level: 8))
        #expect(SystemPromptWatcher.isPrompt(owner: "universalAccessAuthWarn", level: 0))
        #expect(!SystemPromptWatcher.isPrompt(owner: "Dock", level: 8))
    }

    @Test func ordinaryWindowsFromSystemAgentsArentPrompts() {
        #expect(!SystemPromptWatcher.isPrompt(owner: "CoreServicesUIAgent", level: 0))
        #expect(!SystemPromptWatcher.isPrompt(owner: "SecurityAgent", level: 0))
    }

    @Test func promptsBeatTheLoweredNotch() {
        // Levels measured on macOS 27: 8 for most prompts, 25 for location.
        #expect(SystemPromptWatcher.belowPrompts.rawValue < 8)
        #expect(SystemPromptWatcher.normalLevel.rawValue > 25)
    }
}

@MainActor
struct TabVisibilityTests {
    @Test func theLastTabCantBeHidden() {
        let available = NotchTab.allCases.filter { $0.inTabBar && !AppearanceLogic.unavailableTabs.contains($0) }
        let allButOne = available.dropFirst().map(\.rawValue).joined(separator: ",")
        #expect(TabsGroup.hidden(available[0], visible: false, in: allButOne) == nil)
        #expect(TabsGroup.hidden(available[1], visible: true, in: allButOne) != nil)
    }
}

struct TabOrderTests {
    @Test func rearrangingKeepsUnavailableTabsInPlace() {
        // Pasha is off: his tab isn't on screen, but it keeps its saved place.
        let saved = "home,pasha,weather,shelf"
        let full = AppearanceLogic.tabs(order: saved, hidden: "", unavailable: [])
        var visible = full.filter { $0 != .pasha }
        visible.swapAt(1, 2) // weather and shelf trade places
        let order = AppearanceLogic.order(saved: saved, rearranged: visible).split(separator: ",").map(String.init)
        #expect(Array(order.prefix(4)) == ["home", "pasha", "shelf", "weather"])
        #expect(order.count == full.count)
    }
}

struct WhatsNewTests {
    private let releases = [
        ReleaseNotes(version: "0.9.3", items: ["c"]),
        ReleaseNotes(version: "0.9.2", items: ["b"]),
        ReleaseNotes(version: "0.9.1", items: ["a"]),
    ]

    @Test func aFirstInstallShowsTheTourNotTheNotes() {
        #expect(WhatsNew.pending(seen: nil, current: "0.9.3", tourPending: true, releases: releases).isEmpty)
    }

    @Test func anUpdateShowsWhatCameSince() {
        let notes = WhatsNew.pending(seen: "0.9.1", current: "0.9.3", tourPending: false, releases: releases)
        #expect(notes.map(\.version) == ["0.9.3", "0.9.2"])
        #expect(WhatsNew.pending(seen: "0.9.3", current: "0.9.3", tourPending: false, releases: releases).isEmpty)
    }

    @Test func anUpdateFromBeforeTheNotesShowsTheCurrentRelease() {
        // Beta 1 didn't record what it showed: only this release's notes.
        let notes = WhatsNew.pending(seen: nil, current: "0.9.2", tourPending: false, releases: releases)
        #expect(notes.map(\.version) == ["0.9.2"])
    }

    @Test func theNotesAreNeverPartOfTheTour() {
        #expect(!OnboardingLogic.fullTour.contains(.whatsNew))
        #expect(OnboardingLogic.steps(seenVersion: 1).contains(.whatsNew) == false)
    }
}

struct LayoutAndPermissionTests {
    @Test func automationReadsBothPlayers() {
        // -600: not running, -1743: refused, -1744: not asked yet.
        #expect(AutomationCheck.state(from: [noErr, -600]) == .granted)
        #expect(AutomationCheck.state(from: [-1743, -600]) == .denied)
        #expect(AutomationCheck.state(from: [-1744, -600]) == .notAsked)
        #expect(AutomationCheck.state(from: [-600, -600]) == .unknown)
    }

    @MainActor @Test func theCoverGrowsWithTheTab() {
        #expect(NowPlayingPanel.artworkSize(for: CGSize(width: 900, height: 120)) == 132)
        #expect(NowPlayingPanel.artworkSize(for: CGSize(width: 900, height: 200)) == 184)
        #expect(NowPlayingPanel.artworkSize(for: CGSize(width: 900, height: 400)) == 220)
        #expect(NowPlayingPanel.artworkSize(for: CGSize(width: 400, height: 400)) == 136)
    }

    @Test func aHelperIsNamedAfterItsApp() {
        let helper = URL(fileURLWithPath: "/Applications/Microsoft Teams.app/Contents/Helpers/Microsoft Teams ModuleHost.app")
        #expect(AppInfo.outermostApp(helper).path == "/Applications/Microsoft Teams.app")
        let plain = URL(fileURLWithPath: "/Applications/Spotify.app")
        #expect(AppInfo.outermostApp(plain).path == "/Applications/Spotify.app")
    }
}
