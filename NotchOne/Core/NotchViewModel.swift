import SwiftUI

enum NotchTab: String, CaseIterable, Identifiable {
    case home
    case nowPlaying
    case weather
    case shelf
    case clipboard
    case search
    case translate
    case system
    case notes
    case notifications
    case mirror
    /// External monitors (DDC); only while `DisplayControl` is on.
    case displays
    /// Pasha's corner: his house and bowls; only while Pasha is on.
    case pasha

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .home: "square.grid.2x2"
        case .nowPlaying: "music.note"
        case .weather: "cloud.sun"
        case .shelf: "tray.full"
        case .clipboard: "doc.on.clipboard"
        case .search: "magnifyingglass"
        case .translate: "character.bubble"
        case .system: "gauge.with.dots.needle.33percent"
        case .notes: "note.text"
        case .notifications: "bell"
        case .mirror: "person.crop.square"
        case .displays: "display.2"
        case .pasha: "pawprint.fill"
        }
    }

    var title: String {
        switch self {
        case .home: String(localized: "Home")
        case .nowPlaying: String(localized: "Now Playing")
        case .weather: String(localized: "Weather")
        case .shelf: String(localized: "Shelf")
        case .clipboard: String(localized: "Clipboard")
        case .search: String(localized: "Search")
        case .translate: String(localized: "Translate")
        case .system: String(localized: "System")
        case .notes: String(localized: "Notes")
        case .notifications: String(localized: "Notifications")
        case .mirror: String(localized: "Mirror")
        case .displays: String(localized: "Displays")
        case .pasha: RoamingPet.name
        }
    }

    /// Search opens from its button next to Settings (and ⌃⌥K), not from the tab bar.
    var inTabBar: Bool { self != .search }

    /// Tabs you type into; only these let the notch take the keyboard.
    var takesTyping: Bool {
        self == .search || self == .translate || self == .notes
    }
}

/// UI state for one notch. Views read it; the hover controller drives it.
@MainActor
@Observable
final class NotchViewModel {
    let activity: ActivityState
    private(set) var state: NotchState = .closed {
        didSet {
            guard state != oldValue else { return }
            activity.notchIsOpen = state == .open
            onStateChange?()
        }
    }
    /// Told when the notch opens or closes, however that happened.
    @ObservationIgnored var onStateChange: (() -> Void)?
    var selectedTab: NotchTab = .home {
        didSet {
            tabMovesForward = Self.movesForward(from: oldValue, to: selectedTab, in: tabs)
            if selectedTab != .displays { isEditingDisplays = false }
            if selectedTab != .pasha { endPashaRun() }
        }
    }
    /// The Displays tab shows its settings instead of the sliders.
    var isEditingDisplays = false
    /// Pasha's run, in place of his garden; nil while he's just at home.
    private(set) var pashaRun: PashaRun?
    /// Gives the panel the keyboard; set by the window controller.
    @ObservationIgnored var takeKeyboard: (() -> Void)?
    /// The last tab change went right along the dots, so the new page slides in from the right.
    private(set) var tabMovesForward = true

    static func movesForward(from: NotchTab, to: NotchTab, in tabs: [NotchTab]) -> Bool {
        guard let from = tabs.firstIndex(of: from), let to = tabs.firstIndex(of: to) else { return true }
        return to >= from
    }

    /// Goes to a visible tab, sliding the right way: the direction is set first, so the
    /// page leaving already slides the new way, then the tab changes on the next turn.
    func selectTab(_ tab: NotchTab) {
        guard tabs.contains(tab), tab != selectedTab else { return }
        tabMovesForward = Self.movesForward(from: selectedTab, to: tab, in: tabs)
        DispatchQueue.main.async { [weak self] in
            withAnimation(Motion.tab) { self?.selectedTab = tab }
        }
    }
    /// Visible tabs in the user's order.
    private(set) var tabs: [NotchTab] = NotchTab.allCases
    /// The tabs in the tab bar (Search has its own button).
    var barTabs: [NotchTab] { tabs.filter { $0.inTabBar && ($0 != .notifications || showsNotifications) } }
    /// The Notifications tab only shows while notifications come to the notch.
    private(set) var showsNotifications = UserDefaults.standard.bool(forKey: SettingsKey.notificationsEnabled, default: SettingsDefault.notificationsEnabled)
    /// Opens Search ready to type; set by the window controller, which can give the panel
    /// the keyboard.
    @ObservationIgnored var openSearch: (() -> Void)?
    /// Open size from Settings → Appearance → Size.
    private(set) var baseOpenSize: CGSize = SettingsDefault.panelSize.openSize
    /// Compact mode is one short row; some tabs need more room than the chosen size. A
    /// notch outline also grows by its neck, so the content area matches the pill's.
    var openSize: CGSize {
        let size: CGSize
        if tourStep != nil {
            size = NotchLayout.tourSize(base: baseOpenSize)
        } else if settingsPage != nil {
            size = NotchLayout.settingsSize(base: baseOpenSize)
        } else if showsCompact {
            size = NotchLayout.compactSize
        } else {
            size = NotchLayout.size(for: selectedTab, base: baseOpenSize)
        }
        return NotchLayout.openSize(
            NotchLayout.scaled(size, by: TypeScale.shared.factor), outline: outline, notchHeight: notchSize.height
        )
    }
    /// Settings, shown in place of the tabs; nil while the tabs show.
    private(set) var settingsPage: SettingsPage?
    /// The tour's steps, empty when no tour is showing.
    private(set) var tourSteps: [OnboardingStep] = []
    private(set) var tourIndex = 0
    /// Where finishing the tour is recorded (tests use their own).
    @ObservationIgnored var tourDefaults: UserDefaults = .standard
    var tourStep: OnboardingStep? { tourSteps.indices.contains(tourIndex) ? tourSteps[tourIndex] : nil }
    /// Files dropped on Convert, waiting for a format.
    var convertURLs: [URL] = []
    /// A pop-up menu (a picker, More tabs) is open; it may reach past the notch's edge.
    var isMenuOpen = false
    /// Full or compact (Settings → Appearance).
    private(set) var mode: NotchMode = SettingsDefault.notchMode
    /// Compact mode only: the full notch was asked for, until the notch closes.
    private(set) var isExpanded = false
    /// The compact row shows instead of the tabs. File drags always get the full notch.
    var showsCompact: Bool {
        mode == .compact && !isExpanded && !isDropTargeted && convertURLs.isEmpty && settingsPage == nil && tourStep == nil
    }
    /// The panel has keyboard focus (a click in Settings or a tab you type into).
    var isKeyFocused = false
    /// A text field in the notch is being edited. Only this keeps the notch open after the
    /// pointer leaves: a click on a Settings toggle gives the panel focus too, but no reason
    /// to stay.
    var isTyping = false
    /// The panel may take keyboard focus: Settings (city search) or a tab you type into.
    var wantsKeyboard: Bool {
        // The monitors' editor has name fields too.
        isOpen && (settingsPage != nil || tourStep == .monitors
            || (!showsCompact && (selectedTab.takesTyping || pashaRun != nil || (selectedTab == .displays && isEditingDisplays))))
    }
    /// Bumped to put the cursor in the showing tab's text field (after a hotkey).
    private(set) var focusRequest = 0
    private(set) var outline: NotchOutline = .notch
    /// True while the cursor is over the closed notch (it swells, see `swell`).
    private(set) var isHovering = false
    /// The closed notch answering the pointer: it swells a little a moment after the pointer
    /// rests on it, and gives a little while pressed (see `ClosedNotchLogic.Swell`).
    private(set) var swell: ClosedNotchLogic.Swell = .none
    /// Replaced in tests, so they don't depend on the Mac's own setting.
    @ObservationIgnored var reducesMotion: () -> Bool = { Motion.isReduced }
    @ObservationIgnored private var swellTask: Task<Void, Never>?
    @ObservationIgnored private var isPressed = false
    /// Opened by a hotkey or an action rather than by hovering: stays open until the
    /// cursor has visited the notch and left again.
    private(set) var isHeld = false
    @ObservationIgnored var heldWasHovered = false
    /// Kept open regardless of hover while held, typing in a field, in a menu or in the middle of
    /// Pasha's run (played on the keyboard, the pointer can be anywhere). A menu only keeps an
    /// open notch open: the menu bar's own menu mustn't open it.
    var isPinnedOpen: Bool { isHeld || isTyping || (isMenuOpen && isOpen) || (isOpen && pashaRun?.isRunning == true) }
    /// Files being dragged over the notch (empty when there's no drag).
    private(set) var dragURLs: [URL] = []
    var isDropTargeted: Bool { !dragURLs.isEmpty }
    /// Size of the hardware (or fallback) notch, in points.
    private(set) var notchSize: CGSize
    private(set) var hasHardwareNotch: Bool
    /// The display this notch is on.
    var displayID: CGDirectDisplayID?
    /// Notch center minus window center. Non-zero only when the window had to be
    /// clamped to stay on screen.
    private(set) var horizontalOffset: CGFloat

    init(activity: ActivityState, metrics: NotchMetrics, panelFrame: CGRect) {
        self.activity = activity
        notchSize = metrics.notchRect.size
        hasHardwareNotch = metrics.hasHardwareNotch
        horizontalOffset = metrics.notchRect.midX - panelFrame.midX
        applySettings()
    }

    var isOpen: Bool { state == .open }

    /// The closed shape at rest: the notch, or on a display without one, a pill that fits
    /// inside the menu bar.
    var closedNotch: CGSize {
        outline == .pill && !hasHardwareNotch ? ClosedNotchLogic.pillSize(notch: notchSize) : notchSize
    }

    /// How far an event reaches below the closed notch on this display; 0 without one.
    var earDrop: CGFloat {
        guard activity.ears(on: displayID) != nil else { return 0 }
        // Over a hardware notch the shape is drawn just inside its sides.
        let inset = hasHardwareNotch && outline != .pill ? ClosedNotchLogic.restInset * 2 : 0
        return activity.earDrop(on: displayID, width: closedNotch.width - inset)
    }


    func update(metrics: NotchMetrics, panelFrame: CGRect) {
        notchSize = metrics.notchRect.size
        hasHardwareNotch = metrics.hasHardwareNotch
        horizontalOffset = metrics.notchRect.midX - panelFrame.midX
        applySettings()
    }

    /// Re-reads the settings that change layout. Cheap; called when defaults change.
    func applySettings(_ defaults: UserDefaults = .standard) {
        showsNotifications = defaults.bool(forKey: SettingsKey.notificationsEnabled, default: SettingsDefault.notificationsEnabled)
        let tabs = AppearanceLogic.tabs(
            order: defaults.string(forKey: SettingsKey.tabOrder) ?? SettingsDefault.tabOrder,
            hidden: defaults.string(forKey: SettingsKey.hiddenTabs) ?? SettingsDefault.hiddenTabs
        )
        let size = defaults.value(forKey: SettingsKey.panelSize, default: SettingsDefault.panelSize).openSize
        let outline = AppearanceLogic.outline(
            setting: defaults.value(forKey: SettingsKey.notchOutline, default: SettingsDefault.notchOutline),
            hasHardwareNotch: hasHardwareNotch
        )
        let mode = defaults.value(forKey: SettingsKey.notchMode, default: SettingsDefault.notchMode)
        if tabs != self.tabs { self.tabs = tabs }
        if size != baseOpenSize { baseOpenSize = size }
        if outline != self.outline { self.outline = outline }
        if mode != self.mode {
            withAnimation(Motion.open) {
                self.mode = mode
                isExpanded = false
            }
        }
        if !tabs.contains(selectedTab) { selectedTab = tabs[0] }
    }

    /// Opens the notch and keeps it open until the cursor has been on it and left.
    func hold() {
        if !isHeld { heldWasHovered = false }
        isHeld = true
        open()
    }

    func release() {
        isHeld = false
    }

    func requestFocus() {
        focusRequest += 1
    }

    /// Pasha's run, ready to start with the next key or click.
    func startPashaRun(_ run: PashaRun = PashaRun()) {
        guard selectedTab == .pasha, pashaRun == nil else { return }
        // Its end shows the score even when the pointer isn't on the notch: it stays until the
        // pointer has been there, as after a hotkey.
        run.onEnd = { [weak self] in self?.hold() }
        withAnimation(Motion.tab) { pashaRun = run }
        takeKeyboard?()
    }

    func endPashaRun() {
        guard let pashaRun else { return }
        // It's on screen a moment longer: he mustn't bump into something meanwhile.
        pashaRun.pause()
        withAnimation(Motion.tab) { self.pashaRun = nil }
        // Its end may have been what kept the notch open.
        release()
    }

    /// Another app got the keyboard: a run waits, and nothing keeps the notch open for it.
    func lostKeyboard() {
        guard let pashaRun else { return }
        pashaRun.pause()
        release()
    }

    /// Shows Settings in the notch, on `page`.
    func openSettings(_ page: SettingsPage = .general) {
        pashaRun?.pause()
        withAnimation(Motion.open) { settingsPage = page }
        hold()
    }

    func showSettingsPage(_ page: SettingsPage) {
        withAnimation(Motion.tab) { settingsPage = page }
    }

    func closeSettings() {
        guard settingsPage != nil else { return }
        withAnimation(Motion.open) { settingsPage = nil }
    }

    /// Shows the tour in the notch. Like anything held it closes once the cursor has visited and
    /// left, and hovering brings the tour back at the same step.
    func startTour(_ steps: [OnboardingStep] = OnboardingLogic.fullTour, at index: Int = 0) {
        guard !steps.isEmpty else { return }
        withAnimation(Motion.open) {
            settingsPage = nil
            tourSteps = steps
            tourIndex = min(max(0, index), steps.count - 1)
        }
        rememberTour()
        hold()
    }

    func nextTourStep() {
        guard tourIndex + 1 < tourSteps.count else { return endTour() }
        withAnimation(Motion.tab) { tourIndex += 1 }
        rememberTour()
    }

    func previousTourStep() {
        guard tourIndex > 0 else { return }
        withAnimation(Motion.tab) { tourIndex -= 1 }
        rememberTour()
    }

    private func rememberTour() {
        activity.tourInProgress = tourSteps.isEmpty ? nil : (tourSteps, tourIndex)
    }

    /// Finished or skipped: either way it isn't shown again on launch.
    func endTour() {
        guard !tourSteps.isEmpty else { return }
        OnboardingLogic.markSeen(tourDefaults)
        withAnimation(Motion.open) {
            tourSteps = []
            tourIndex = 0
        }
        rememberTour()
    }

    func dragChanged(_ urls: [URL]) {
        guard urls != dragURLs else { return }
        withAnimation(Motion.quick) { dragURLs = urls }
    }

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        withAnimation(Motion.hover) { isHovering = hovering }
        swellTask?.cancel()
        if hovering, !isOpen {
            armSwell()
        } else if !hovering {
            isPressed = false
            setSwell(.none, animation: Motion.close)
        }
    }

    /// Swells once the pointer has rested on the closed notch a moment.
    private func armSwell() {
        swellTask?.cancel()
        guard !reducesMotion() else { return }
        swellTask = Task { [weak self] in
            try? await Task.sleep(for: ClosedNotchLogic.swellDelay)
            guard !Task.isCancelled, let self, self.isHovering, !self.isOpen else { return }
            self.setSwell(self.isPressed ? .pressed : .resting, animation: Motion.swell)
        }
    }

    /// A press on the closed notch: it gives a little now, and opens on release.
    func pressClosed(_ pressed: Bool) {
        guard !isOpen, pressed != isPressed else { return }
        isPressed = pressed
        swellTask?.cancel()
        setSwell(pressed ? .pressed : (isHovering && !reducesMotion() ? .resting : .none), animation: Motion.press)
    }

    private func setSwell(_ new: ClosedNotchLogic.Swell, animation: Animation) {
        guard new != swell else { return }
        withAnimation(animation) { swell = new }
    }

    /// A click on the closed notch.
    func clickClosed() {
        isPressed = false
        guard !isOpen else { return }
        switch ClosedNotchLogic.click(ears: activity.ears(on: displayID)) {
        case .activateNotification(let item): activity.live.activate(item)
        case .open: open()   // click-to-open; also skips the hover delay
        }
    }

    /// VoiceOver pressed the closed notch: the pointer may be anywhere, so it stays open until
    /// it's closed, instead of closing because the pointer isn't on it.
    func pressedByVoiceOver() {
        clickClosed()
        if isOpen { hold() }
    }

    /// Switches to `tab` if it's visible (e.g. the shelf when files are dragged in).
    func show(_ tab: NotchTab) {
        if tabs.contains(tab) { selectedTab = tab }
    }

    /// Compact mode: show the full notch (on `tab`, if given) until it closes.
    func expand(to tab: NotchTab? = nil) {
        if let tab { show(tab) }
        guard mode == .compact, !isExpanded else { return }
        withAnimation(Motion.open) { isExpanded = true }
    }

    /// Compact mode: back to the single row.
    func collapse() {
        guard isExpanded else { return }
        withAnimation(Motion.open) { isExpanded = false }
    }

    func open() {
        guard state != .open else { return }
        activity.player?.refreshPosition()
        activity.weather.refreshIfNeeded()
        activity.updates.checkIfDue()
        activity.devices.refreshIfNeeded()
        swellTask?.cancel()
        isPressed = false
        withAnimation(Motion.open) {
            state = .open
            swell = .none
        }
    }

    func close() {
        guard state != .closed else { return }
        isHeld = false
        // A run waits for the notch to open again; before one starts or once it's over, his
        // garden comes back.
        pashaRun?.pause()
        if pashaRun?.phase != .paused { pashaRun = nil }
        // Closed with the pointer still on it (a hotkey): it swells again, ready to open.
        if isHovering { armSwell() }
        withAnimation(Motion.close) {
            state = .closed
            isExpanded = false
            settingsPage = nil
            convertURLs = []
        }
    }
}
