import AppKit
import SwiftUI

/// Owns the notch panel: picks the screen, sizes the window, and rebuilds it
/// when displays change (lid open/close, monitor plugged in, resolution change).
@MainActor
final class NotchWindowController {
    private let activity: ActivityState
    private var panel: NotchPanel?
    private var dropCatcher: DropCatcherPanel?
    private var model: NotchViewModel?
    private var hover: HoverController?
    private var swipes: SwipeController?
    private var promptWatcher: SystemPromptWatcher?
    private var metrics: NotchMetrics?
    private var panelFrame: CGRect = .zero
    private var observers: [NSObjectProtocol] = []
    /// The menu now open was opened from the notch (a picker in Settings, say).
    private var menuFromNotch = false
    private var lastShowWithoutNotch: Bool?
    /// The text size the window was last sized for.
    private var builtTextSize = TypeScale.shared.size
    private var clickDwellTask: Task<Void, Never>?
    /// Runs the app-wide parts (tour, menu bar and camera watchers); one notch per app does.
    let isPrimary: Bool
    /// The screen to show on; nil picks the built-in notch, else the main display.
    private let target: (() -> NSScreen?)?
    /// Display the notch is on now.
    private(set) var displayID: CGDirectDisplayID?

    var isOpen: Bool { model?.isOpen ?? false }
    var isOnScreen: Bool { panel != nil }
    /// The closed notch can be seen: not open, and not stepped aside for a system prompt.
    var showsClosedNotch: Bool { !isOpen && panel?.isVisible == true }

    init(activity: ActivityState, isPrimary: Bool = true, target: (() -> NSScreen?)? = nil) {
        self.activity = activity
        self.isPrimary = isPrimary
        self.target = target
    }

    func start() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        })
        observers.append(center.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingsChanged() }
        })
        // A pop-up menu can reach past the notch; leaving the notch for it isn't leaving.
        for (name, isOpen) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.model?.isMenuOpen = isOpen
                    if isOpen {
                        self.menuFromNotch = self.model?.isOpen == true
                            && self.panel?.frame.contains(NSEvent.mouseLocation) == true
                    } else {
                        // The pointer is still where the menu was, often outside the notch: stay
                        // open until it has come back in and left again, as after a hotkey. Only
                        // for the notch's own menus, not Pasha's on the screen.
                        if self.menuFromNotch, let model = self.model, model.isOpen { model.hold() }
                        self.menuFromNotch = false
                        self.hover?.evaluate()
                    }
                }
            })
        }
        lastShowWithoutNotch = Self.showWithoutNotch
        rebuild()
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        tearDown()
    }

    // MARK: - Private

    private static var showWithoutNotch: Bool {
        UserDefaults.standard.bool(
            forKey: SettingsKey.showOnDisplaysWithoutNotch,
            default: SettingsDefault.showOnDisplaysWithoutNotch
        )
    }

    /// Screenshots and screen sharing leave the notch out, for apps that honour this.
    private func applyCaptureVisibility() {
        let hidden = UserDefaults.standard.bool(forKey: SettingsKey.hideFromCapture, default: SettingsDefault.hideFromCapture)
        panel?.sharingType = hidden ? .none : .readOnly
    }

    private func settingsChanged() {
        model?.applySettings()
        applyCaptureVisibility()
        let textSize = TextSize.stored()
        if textSize != TypeScale.shared.size { TypeScale.shared.size = textSize }
        let value = Self.showWithoutNotch
        guard value != lastShowWithoutNotch || textSize != builtTextSize else { return }
        lastShowWithoutNotch = value
        rebuild()
    }

    /// Built-in notched display first; otherwise the primary display if allowed.
    private func targetScreen() -> NSScreen? {
        if let target { return target() }
        if let notched = NSScreen.screens.first(where: \.hasHardwareNotch) {
            return notched
        }
        return Self.showWithoutNotch ? NSScreen.screens.first : nil
    }

    /// Puts the notch on its screen again (after a display change, or to follow the pointer).
    func rebuild() {
        guard let screen = targetScreen() else {
            displayID = nil
            tearDown()
            return
        }
        displayID = screen.displayID

        let metrics = screen.notchMetrics
        let frame = ScreenGeometry.panelFrame(
            notchRect: metrics.notchRect, screenFrame: screen.frame, textScale: TypeScale.shared.factor
        )
        builtTextSize = TypeScale.shared.size
        self.metrics = metrics
        self.panelFrame = frame
        if isPrimary { activity.notchRect = metrics.notchRect }

        if let panel, let model {
            model.update(metrics: metrics, panelFrame: frame)
            panel.setFrame(frame, display: true)
        } else {
            create(metrics: metrics, frame: frame)
        }
        model?.displayID = displayID
        dropCatcher?.setFrame(metrics.notchRect, display: false)
        panel?.orderFrontRegardless()
        dropCatcher?.orderFrontRegardless()
        hover?.evaluate()
    }

    private func create(metrics: NotchMetrics, frame: CGRect) {
        let model = NotchViewModel(activity: activity, metrics: metrics, panelFrame: frame)
        let panel = NotchPanel(contentRect: frame)

        let hosting = NotchHostingView(rootView: NotchRootView(model: model))
        hosting.sizingOptions = []
        hosting.frame = CGRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        hosting.onDragChange = { [weak model] urls in model?.dragChanged(urls) }
        panel.contentView = hosting

        let hover = HoverController(
            model: model,
            hoverRect: { [weak self] state in
                guard let self, let metrics = self.metrics else { return .null }
                return ScreenGeometry.hoverRect(
                    notchRect: metrics.notchRect,
                    isOpen: state == .open,
                    panelFrame: self.panelFrame,
                    earDrop: state == .open ? 0 : self.model?.earDrop ?? 0,
                    openSize: self.model?.openSize ?? NotchLayout.openSize
                )
            },
            onInsideChange: { [weak self, weak model] inside in
                // Let clicks through everywhere except the notch itself.
                self?.setTakesClicks(inside)
                model?.setHovering(inside)
                self?.promptWatcher?.refresh()
            }
        )

        let catcher = DropCatcherPanel(frame: metrics.notchRect)
        catcher.onDragEnter = { [weak self] urls in
            guard let self, let model = self.model,
                  UserDefaults.standard.bool(forKey: SettingsKey.openOnFileDrag, default: SettingsDefault.openOnFileDrag)
            else { return }
            model.dragChanged(urls)
            model.open()
            // Let the drag continue onto the open notch's drop area.
            self.panel?.ignoresMouseEvents = false
            self.hover?.evaluate()
        }
        catcher.onClick = { [weak model] in model?.clickClosed() }
        catcher.onPress = { [weak model] pressed in model?.pressClosed(pressed) }
        catcher.onDrop = { [weak self] urls in
            guard let self, let model = self.model else { return }
            self.activity.shelf.add(urls)
            model.show(.shelf)
        }

        self.model = model
        self.panel = panel
        applyCaptureVisibility()
        self.hover = hover
        self.dropCatcher = catcher
        hover.start()

        panel.onResignKey = { [weak model, weak panel] in
            model?.isKeyFocused = false
            model?.isTyping = panel?.isEditingText ?? false
            model?.lostKeyboard()
        }
        panel.onBecomeKey = { [weak model, weak panel] in
            model?.isKeyFocused = true
            model?.isTyping = panel?.isEditingText ?? false
        }
        panel.onFirstResponderChange = { [weak model, weak panel] in
            model?.isTyping = panel?.isEditingText ?? false
        }

        let swipes = SwipeController(
            model: model,
            windows: { [weak self] in [self?.panel, self?.dropCatcher].compactMap { $0 } },
            barTop: { [weak self] in
                guard let self, let model = self.model else { return -.greatestFiniteMagnitude }
                // The page dots row sits at the bottom of the open notch.
                return self.panelFrame.maxY - model.openSize.height + Space.l + 22
            }
        )
        swipes.start()
        self.swipes = swipes
        model.openSearch = { [weak self] in self?.focus(.search) }
        model.takeKeyboard = { [weak self] in
            self?.applyKeyboard()
            self?.panel?.makeKeyAndOrderFront(nil)
        }
        let promptWatcher = SystemPromptWatcher(
            windows: { [weak self] in [self?.panel].compactMap { $0 } },
            notchOpen: { [weak self] in self?.model?.isOpen == true }
        )
        promptWatcher.start()
        model.onStateChange = { [weak self] in
            if self?.model?.isOpen == true { self?.promptWatcher?.notchOpened() }
            self?.promptWatcher?.refresh()
        }
        self.promptWatcher = promptWatcher
        observeKeyboard()
        // The rest is app-wide and runs once, on the primary notch.
        guard isPrimary else { return }
        // A tour under way when the notch window was remade goes on at its step. Otherwise,
        // first launch: the tour; after an update: only the steps added since.
        if let tour = activity.tourInProgress {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                self?.startTour(tour.steps, at: tour.index)
            }
        } else {
            let steps = OnboardingLogic.pendingSteps()
            let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            let defaults = UserDefaults.standard
            let notes = WhatsNew.pending(
                seen: defaults.string(forKey: WhatsNew.seenKey), current: current,
                tourPending: !steps.isEmpty, releases: WhatsNew.releases
            )
            // Seen either way: the tour covers a first install, the card an update.
            defaults.set(current, forKey: WhatsNew.seenKey)
            if !steps.isEmpty || !notes.isEmpty {
                activity.whatsNewNotes = notes
                Task { @MainActor [weak self] in
                    // Let the panel settle on screen first.
                    try? await Task.sleep(for: .milliseconds(800))
                    self?.startTour(steps.isEmpty ? [.whatsNew] : steps)
                }
            }
        }

        #if DEBUG
        // `-debugDragPreview <file>` shows the drop zones as if that file were being dragged.
        // `-debugTab <name>` starts on that tab (with `-debugPinOpen YES`, for screenshots).
        if let name = UserDefaults.standard.string(forKey: "debugTab"), let tab = NotchTab(rawValue: name) {
            model.show(tab)
            // `-debugEditDisplays YES` with `-debugTab displays` shows the tab's settings.
            if tab == .displays, UserDefaults.standard.bool(forKey: "debugEditDisplays") { model.isEditingDisplays = true }
        }
        // `-debugNotifications YES` fills the Notifications tab with samples, for screenshots.
        if UserDefaults.standard.bool(forKey: "debugNotifications") {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2))
                let turkish = Bundle.main.preferredLocalizations.first == "tr"
                let samples = turkish ? [
                    ("c", "Takvim", "Ekip toplantısı", "10 dakika sonra başlıyor"),
                    ("b", "Anımsatıcılar", "Dişçiyi ara", "Bugün 16:00"),
                    ("a", "Mail", "Ada: Yarın öğle yemeği?", "Ofisin yanında yeni bir yer açılmış. Saat bir bana uyar."),
                ] : [
                    ("c", "Calendar", "Team sync", "Starts in 10 minutes"),
                    ("b", "Reminders", "Call the dentist", "Today at 16:00"),
                    ("a", "Mail", "Ada: Lunch tomorrow?", "There's a new place near the office. One o'clock works for me."),
                ]
                for (id, app, title, body) in samples {
                    self?.activity.live.show(NotificationBanner(id: id, app: app, title: title, body: body), appPID: nil, appBundleID: nil)
                }
            }
        }
        // `-debugSettings <page>` opens Settings in the notch on that page.
        if let name = UserDefaults.standard.string(forKey: "debugSettings"), let page = SettingsPage(rawValue: name) {
            model.openSettings(page)
        }
        // `-debugExpectPrompt YES` acts as if an Allow button was just pressed (watches for a system prompt).
        if UserDefaults.standard.bool(forKey: "debugExpectPrompt") { SystemPromptWatcher.expectPrompt() }
        // `-debugAskLocation YES` presses "Use my location" (shows the system prompt if not asked yet).
        if UserDefaults.standard.bool(forKey: "debugAskLocation") { activity.weather.useCurrentLocation() }
        // `-debugAskAccessibility YES` presses Accessibility's Allow button a few seconds after launch.
        if UserDefaults.standard.bool(forKey: "debugAskAccessibility") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(6))
                AccessibilityAccess.request()
            }
        }
        // `-debugTour <step>` shows the tour from that step.
        if let name = UserDefaults.standard.string(forKey: "debugTour"), let step = OnboardingStep(rawValue: name) {
            model.startTour(Array(OnboardingStep.allCases.drop { $0 != step }))
        }
        // `-debugDevices sample` shows sample AirPods instead of your own devices; `none` shows none.
        switch UserDefaults.standard.string(forKey: "debugDevices") {
        case "sample":
            activity.devices.debugSet([DeviceBattery(name: "AirPods Pro", symbol: "airpodspro", levels: [.left: 80, .right: 78, .case: 100])])
        case "none": activity.devices.debugSet([])
        default: break
        }
        // `-debugPeek <name>` shows a short event under the closed notch.
        switch UserDefaults.standard.string(forKey: "debugPeek") {
        case "monitorbrightness", "monitorvolume":
            // What a brightness or volume key on an external monitor shows; changes nothing.
            let kind: MonitorHUD.Kind = UserDefaults.standard.string(forKey: "debugPeek") == "monitorvolume" ? .volume : .brightness
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard let self, let display = self.displayID else { return }
                MonitorHUD.show(kind, level: 0.6, on: display, activity: self.activity)
            }
        case "airpods": activity.debugShowAirPods()
        case "charging": activity.showPeek(.power(pluggedIn: true, percent: 87), seconds: 30)
        case "low": activity.showPeek(.lowBattery(percent: 9), seconds: 30)
        case "focus": activity.showPeek(.focus(on: true), seconds: 30)
        default: break
        }
        // `-debugTranslate "<text>"` translates it in the Translate tab.
        if let text = UserDefaults.standard.string(forKey: "debugTranslate") {
            model.show(.translate)
            activity.translate.translate(text)
        }
        // `-debugConvert <file>` asks for a format as if that file was dropped on Convert.
        if let path = UserDefaults.standard.string(forKey: "debugConvert") {
            model.convertURLs = [URL(fileURLWithPath: path)]
        }
        if let path = UserDefaults.standard.string(forKey: "debugDragPreview") {
            model.dragChanged(path.split(separator: ",").map { URL(fileURLWithPath: String($0)) })
        }
        #endif
    }

    /// The pointer came onto the notch's area, or left it. The closed notch takes clicks only
    /// once the pointer has rested there, so a click on the way past reaches the app below.
    private func setTakesClicks(_ inside: Bool) {
        clickDwellTask?.cancel()
        clickDwellTask = nil
        guard let panel, let model else { return }
        guard inside else {
            panel.ignoresMouseEvents = true
            return
        }
        if HoverLogic.takesClicksAtOnce(state: model.state) {
            panel.ignoresMouseEvents = false
            return
        }
        clickDwellTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: HoverLogic.clickDwell)
            guard !Task.isCancelled, let self else { return }
            self.clickDwellTask = nil
            self.panel?.ignoresMouseEvents = false
        }
    }

    // MARK: - Hotkeys

    /// ⌃⌥T: translate the selection in the frontmost app, in the Translate tab.
    func translateSelection() {
        guard let model else { return }
        let translator = activity.translate
        model.expand(to: .translate)
        model.hold()
        translator.showReading()
        Task {
            // Let the user let go of ⌃⌥ before a ⌘C is simulated.
            try? await Task.sleep(for: .milliseconds(120))
            guard let text = await SelectionReader.selectedText(clipboard: activity.clipboard), !text.isEmpty else {
                translator.showFailure(String(localized: "Select some text first, then press \(HotKey.translate.display)."))
                return
            }
            translator.translate(text)
        }
    }

    /// ⌃⌥K: open the Search tab ready to type, or close it again.
    func toggleSearch() {
        guard let model else { return }
        if model.isOpen, model.selectedTab == .search, model.isKeyFocused {
            model.close()
        } else {
            focus(.search)
        }
    }

    /// Settings… in the menu bar, or a "Choose a city…" style link: Settings in the notch.
    func openSettings(_ page: SettingsPage) {
        guard let model, let panel else { return }
        model.openSettings(page)
        panel.ignoresMouseEvents = false
        hover?.evaluate()
    }

    /// The tour in the notch, clickable straight away.
    func startTour(_ steps: [OnboardingStep] = OnboardingLogic.fullTour, at index: Int = 0) {
        guard let model, let panel else { return }
        model.startTour(steps, at: index)
        panel.ignoresMouseEvents = false
        hover?.evaluate()
    }

    /// Opens `tab` and gives the panel the keyboard, with the cursor in its text field.
    private func focus(_ tab: NotchTab) {
        guard let model, let panel else { return }
        model.expand(to: tab)
        model.hold()
        applyKeyboard()
        panel.ignoresMouseEvents = false
        panel.makeKeyAndOrderFront(nil)
        model.requestFocus()
        hover?.evaluate()
    }

    /// The panel may take the keyboard only while a tab you type into is showing.
    private func observeKeyboard() {
        guard let model else { return }
        withObservationTracking {
            _ = model.wantsKeyboard
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.applyKeyboard()
                self?.observeKeyboard()
            }
        }
    }

    private func applyKeyboard() {
        guard let model, let panel else { return }
        let wants = model.wantsKeyboard
        guard wants != panel.allowsKey else { return }
        panel.allowsKey = wants
        if !wants, panel.isKeyWindow {
            panel.resignKey()
            panel.orderFrontRegardless()
        }
    }

    private func tearDown() {
        // Its display went while it was open: nothing else would say it's no longer open.
        if isOpen { activity.notchIsOpen = false }
        clickDwellTask?.cancel()
        clickDwellTask = nil
        hover?.stop()
        swipes?.stop()
        swipes = nil
        promptWatcher?.stop()
        promptWatcher = nil
        panel?.orderOut(nil)
        panel?.close()
        dropCatcher?.orderOut(nil)
        dropCatcher?.close()
        dropCatcher = nil
        hover = nil
        panel = nil
        model = nil
        metrics = nil
    }
}
