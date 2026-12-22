import ApplicationServices
import AVFoundation
import CoreLocation
import SwiftUI

/// The tour's type: larger than the tabs', so a step reads at a glance.
@MainActor
private enum TourType {
    static var title: Font { Typo.text(19, weight: .semibold) }
    static var message: Font { Typo.text(13.5) }
    static var row: Font { Typo.text(13, weight: .medium) }
    static let iconSize: CGFloat = 48
}

/// One step of the tour, shown under the header in place of the tab. The step sits in the
/// middle of the card, above the controls.
struct OnboardingCard: View {
    let model: NotchViewModel
    let step: OnboardingStep

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The step takes the room above the controls, in the middle of it; a long one
            // (Turkish text, the permissions grid) scrolls there instead of pushing the controls
            // past the card's edge, where the tab's clip cut them off.
            GeometryReader { room in
                ScrollView(.vertical) {
                    stepBody
                        .frame(maxWidth: .infinity, minHeight: room.size.height, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(.bottom, Space.m)
            TourControls(model: model)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard()
    }

    private var stepBody: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: step.symbol)
                    .font(Typo.icon(21))
                    .frame(width: TourType.iconSize, height: TourType.iconSize)
                    .glassCard(radius: TourType.iconSize / 2)
                VStack(alignment: .leading, spacing: Space.xs + 1) {
                    Text(step.title).font(TourType.title)
                    Text(step.message)
                        .font(TourType.message)
                        .lineSpacing(2)
                        .foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .id(step)
            .transition(.blurReplace)

            extra
                .id("\(step.id)-extra")
                .transition(.blurReplace)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Lists use the card's full width; a single choice lines up under the text.
    @ViewBuilder private var extra: some View {
        let indent = TourType.iconSize + Space.m
        switch step {
        case .welcome: TourOpeningChoice().padding(.leading, indent)
        // The sound bars' permission, unless the permissions step comes later anyway.
        case .newLook:
            if !model.tourSteps.contains(.permissions) { TourSoundBars().padding(.leading, indent) }
        case .tabs: TourTabs()
        case .shortcuts: TourShortcuts().padding(.leading, indent)
        case .permissions: TourPermissions(weather: model.activity.weather, calendar: model.activity.calendar)
        case .features: TourFeatures()
        // The same settings as in Settings, set here once so nobody has to go looking.
        case .look: NotchStyleGroup(title: nil)
        case .screens:
            VStack(alignment: .leading, spacing: Space.m) {
                NotchSizeGroup()
                NotchDisplaysGroup()
            }
        case .monitors: TourMonitors()
        case .pasha: PashaSettingsGroup()
        case .whatsNew: WhatsNewList(notes: model.activity.whatsNewNotes)
        case .drop, .done: EmptyView()
        }
    }
}

/// Dots, Skip, Back and Next.
private struct TourControls: View {
    let model: NotchViewModel

    var body: some View {
        let isLast = model.tourIndex == model.tourSteps.count - 1
        HStack(spacing: Space.s) {
            HStack(spacing: 5) {
                ForEach(model.tourSteps.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == model.tourIndex ? Color.white : Color.white.opacity(0.25))
                        .frame(width: index == model.tourIndex ? 14 : 5, height: 5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Step \(model.tourIndex + 1) of \(model.tourSteps.count)"))
            Spacer()
            if !isLast {
                Button("Skip") { model.endTour() }
                    .buttonStyle(.plain)
                    .font(Typo.captionStrong)
                    .foregroundStyle(Palette.dim)
                    .padding(.horizontal, Space.s)
            }
            if model.tourIndex > 0 {
                PillButton(title: "Back") { model.previousTourStep() }
            }
            PillButton(title: isLast ? "Done" : "Next", symbol: isLast ? "checkmark" : "arrow.right", tint: isLast ? .green : .white) {
                model.nextTourStep()
            }
        }
    }
}

private struct TourOpeningChoice: View {
    @AppStorage(SettingsKey.openOnHover) private var openOnHover = SettingsDefault.openOnHover

    var body: some View {
        HStack(spacing: Space.s) {
            Text("Open the notch").font(TourType.row)
            SegmentedChoice(options: [true, false], selection: $openOnHover) {
                $0 ? String(localized: "On hover") : String(localized: "On click")
            }
        }
    }
}

private struct TourShortcuts: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            row(HotKey.palette.display, "Search clipboard, shelf and tabs")
            if Translator.isSupported {
                row(HotKey.translate.display, "Translate the selected text")
            }
        }
    }

    private func row(_ keys: String, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: Space.s) {
            Text(keys)
                .font(Typo.number(13, weight: .medium))
                .padding(.horizontal, Space.s)
                .frame(minWidth: 52, minHeight: 26)
                .background(Palette.control, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(title).font(TourType.row)
        }
    }
}

/// Everything that starts off. Macs ask for a permission only if its switch needs one.
private struct TourFeatures: View {
    @AppStorage(SettingsKey.notificationsEnabled) private var notifications = SettingsDefault.notificationsEnabled
    @AppStorage(SettingsKey.focusIndicatorEnabled) private var focus = SettingsDefault.focusIndicatorEnabled
    @AppStorage(SettingsKey.lockScreenWidget) private var lockScreen = SettingsDefault.lockScreenWidget
    @AppStorage(SettingsKey.hideFromCapture) private var hideFromCapture = SettingsDefault.hideFromCapture
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var accessibility = AccessibilityAccess.current

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("arrow.up.right.square", "Open at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in
                    try? LaunchAtLogin.set(enabled)
                    launchAtLogin = LaunchAtLogin.isEnabled
                }
            row("bell", "Show notifications in the notch", isOn: $notifications)
                .onChange(of: notifications) { _, enabled in
                    guard enabled, !AccessibilityAccess.isAllowed else { return }
                    AccessibilityAccess.request()
                }
            if notifications, let steps = AccessibilityAccess.steps(for: accessibility) {
                Text(steps)
                    .font(Typo.micro)
                    .foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 20 + Space.s)
                    .padding(.bottom, Space.xs)
                    .task {
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(1))
                            accessibility = .current
                        }
                    }
            }
            if FocusMonitor.isAvailable {
                row("moon", "Show when a Focus is on", isOn: $focus)
            }
            row("lock.rectangle", "Music and battery on the lock screen", isOn: $lockScreen)
            row("eye.slash", "Hide from screen sharing", isOn: $hideFromCapture)
        }
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol).font(Typo.icon(13)).frame(width: 20).foregroundStyle(Palette.dim)
            Text(title).font(TourType.row).lineLimit(1)
            Spacer(minLength: Space.s)
            Toggle(title, isOn: isOn)
                .toggleStyle(GlassSwitchStyle())
                .labelsHidden()
        }
        .frame(minHeight: 30)
    }
}

/// The release notes after an update, newest release first, and the full changelog on the site.
private struct WhatsNewList: View {
    let notes: [ReleaseNotes]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            ForEach(notes, id: \.version) { release in
                VStack(alignment: .leading, spacing: Space.xs + 2) {
                    if notes.count > 1 {
                        Text(verbatim: UpdateLogic.label(release.version))
                            .font(Typo.captionStrong)
                            .foregroundStyle(Palette.dim)
                    }
                    ForEach(release.items, id: \.self) { item in
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            Circle().fill(.secondary).frame(width: 4, height: 4).alignmentGuide(.firstTextBaseline) { $0.height + 1 }
                            Text(item).font(TourType.message).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            PillButton(title: "All changes", symbol: "arrow.up.right") {
                if let url = URL(string: "https://notchone.one/changelog.html") { NSWorkspace.shared.open(url) }
            }
        }
    }
}

/// Every tab as a tile: click to keep or drop it, drag to put it somewhere else.
struct TourTabs: View {
    @AppStorage(SettingsKey.tabOrder) private var tabOrder = SettingsDefault.tabOrder
    @AppStorage(SettingsKey.hiddenTabs) private var hiddenTabs = SettingsDefault.hiddenTabs

    var body: some View {
        let tabs = AppearanceLogic.allTabs(order: tabOrder).filter(\.inTabBar)
        VStack(alignment: .leading, spacing: Space.s) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(tabs) { tab in tile(tab, in: tabs) }
            }
            Text("Click a tab to hide or show it; drag one onto another to move it there. You can change this later in Settings → Layout.")
                .font(Typo.caption)
                .foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ tab: NotchTab, in tabs: [NotchTab]) -> some View {
        let shown = !LayoutLogic.contains(tab.rawValue, in: hiddenTabs)
        return Button {
            if let hidden = TabsGroup.hidden(tab, visible: !shown, in: hiddenTabs) {
                withAnimation(Motion.quick) { hiddenTabs = hidden }
            }
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: tab.symbol).font(Typo.icon(12)).frame(width: 18)
                Text(tab.title).font(Typo.text(12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: Space.xs)
                Image(systemName: shown ? "checkmark.circle.fill" : "circle")
                    .font(Typo.text(13))
                    .foregroundStyle(shown ? AnyShapeStyle(.green) : AnyShapeStyle(Palette.faint))
            }
            .foregroundStyle(shown ? .white : Palette.dim)
            .padding(.horizontal, Space.s + 2)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .background(Palette.control.opacity(shown ? 0.9 : 0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .draggable(tab.rawValue)
        .dropDestination(for: String.self) { names, _ in
            guard let moved = names.first.flatMap(NotchTab.init(rawValue:)), moved != tab else { return false }
            withAnimation(Motion.quick) { tabOrder = AppearanceLogic.order(saved: tabOrder, rearranged: LayoutLogic.move(moved, before: tab, in: tabs)) }
            return true
        }
        .accessibilityValue(Text(shown ? "On" : "Off"))
    }
}

/// Monitor control, then each monitor's inputs to name, once it's on.
private struct TourMonitors: View {
    @AppStorage(DisplayControl.enabledKey) private var enabled = false
    private let controller = DisplayController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            MonitorControlGroup()
            if enabled {
                if controller.displays.isEmpty {
                    Label("No external monitor is plugged in now. Connect one any time and set it up from the Displays tab.", systemImage: "display.trianglebadge.exclamationmark")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                } else if controller.displays.contains(where: \.hasDDC) {
                    MonitorInputsGroups()
                } else {
                    Label("Your monitor doesn't answer DDC over this cable, so NotchOne dims its picture instead. Inputs and volume need DDC.", systemImage: "info.circle")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear { if enabled { controller.start() } }
    }
}

/// Each permission next to the feature it's for, two to a row; macOS asks only when its
/// button is pressed.
private struct TourPermissions: View {
    let weather: WeatherStore
    let calendar: CalendarStore

    @AppStorage(SettingsKey.hiddenTabs) private var hiddenTabs = SettingsDefault.hiddenTabs
    @AppStorage(PermissionGate.key) private var requested = ""
    @State private var accessibility = AccessibilityAccess.current
    @State private var location = CLLocationManager().authorizationStatus
    @State private var camera = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var bluetooth = PermissionGate.isGranted(.bluetooth)
    @State private var automation = PermissionGate.isGranted(.automation)

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 2), alignment: .leading, spacing: 6) {
                tile("location.fill", "Weather where you are", state: location == .authorizedAlways || location == .authorized ? .granted : .off) {
                    // Once refused, macOS won't ask again: open its settings instead.
                    if location == .denied || location == .restricted {
                        PrivacyPane.open("Privacy_LocationServices")
                    } else {
                        weather.useCurrentLocation()
                    }
                }
                tile("calendar", "Show my next event", state: calendar.access == .granted ? .granted : .off) {
                    // Once refused, macOS won't ask again: open its settings instead.
                    if calendar.access == .denied { PrivacyPane.open("Privacy_Calendars") } else { calendar.requestAccess() }
                }
                tile("keyboard", "Volume keys, translating the selection", state: accessibility == .wholeMac ? .granted : .off) {
                    AccessibilityAccess.request()
                }
                tile("waveform", "Sound bars follow the music", state: isOn(.systemAudio) ? .asked : .off) {
                    SystemAudioMeter.shared.requestAccess()
                }
                tile("music.note", "Control Music and Spotify", state: automation ? .granted : isOn(.automation) ? .asked : .off) {
                    PermissionGate.markRequested(.automation)
                    // macOS can only ask while the player is running; otherwise it asks the first time one plays.
                    let running = PlayerApp.scriptable.filter { NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID).isEmpty == false }
                    Task.detached {
                        for app in running { _ = PermissionGate.automationStatus(for: app.bundleID, ask: true) }
                    }
                }
                tile("headphones", "Headphone connect alerts", state: bluetooth ? .granted : isOn(.bluetooth) ? .asked : .off) {
                    PermissionGate.markRequested(.bluetooth)
                }
                tile("photo.on.rectangle", "Screenshots and downloads", state: isOn(.folders) ? .asked : .off) {
                    PermissionGate.markRequested(.folders)
                }
                tile("person.crop.square", "Mirror tab (camera)", state: camera == .authorized ? .granted : .off) {
                    hiddenTabs = AppearanceLogic.showing(.mirror, hidden: hiddenTabs)
                    if camera == .denied || camera == .restricted { return PrivacyPane.open("Privacy_Camera") }
                    Task {
                        _ = await AVCaptureDevice.requestAccess(for: .video)
                        camera = AVCaptureDevice.authorizationStatus(for: .video)
                    }
                }
            }
            // From macOS 27.3 the button opens the list, and NotchOne has to be added to it.
            if let steps = AccessibilityAccess.steps(for: accessibility) {
                (Text("Volume keys, translating the selection").fontWeight(.semibold) + Text(verbatim: ": ") + Text(steps))
                    .font(Typo.micro)
                    .foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task {
            // Pick up answers to the prompts and permissions granted in System Settings.
            while !Task.isCancelled {
                accessibility = .current
                location = CLLocationManager().authorizationStatus
                bluetooth = PermissionGate.isGranted(.bluetooth)
                automation = PermissionGate.isGranted(.automation)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func isOn(_ kind: PermissionKind) -> Bool {
        LayoutLogic.contains(kind.rawValue, in: requested)
    }

    private func tile(_ symbol: String, _ title: LocalizedStringKey, state: TourPermissionTile.Status, allow: @escaping () -> Void) -> some View {
        TourPermissionTile(symbol: symbol, title: title, state: state) {
            SystemPromptWatcher.expectPrompt()
            allow()
        }
    }
}

/// The new look's one permission: the sound bars, for people who saw the earlier tour.
private struct TourSoundBars: View {
    @AppStorage(PermissionGate.key) private var requested = ""

    var body: some View {
        TourPermissionTile(
            symbol: "waveform",
            title: "Sound bars follow the music",
            state: LayoutLogic.contains(PermissionKind.systemAudio.rawValue, in: requested) ? .asked : .off
        ) {
            SystemPromptWatcher.expectPrompt()
            SystemAudioMeter.shared.requestAccess()
        }
        .frame(maxWidth: 300)
    }
}

/// A feature and its permission: Allow…, or a green tick once it's on.
private struct TourPermissionTile: View {
    enum Status { case off, asked, granted }

    let symbol: String
    let title: LocalizedStringKey
    let state: Status
    let allow: () -> Void

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol)
                .font(Typo.icon(13))
                .frame(width: 20)
                .foregroundStyle(Palette.dim)
            Text(title)
                .font(Typo.text(12.5, weight: .medium))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.xs)
            switch state {
            case .granted: GrantedBadge()
            case .asked: GrantedBadge(text: "On")
            case .off: PillButton(title: "Allow…", action: allow)
            }
        }
        .padding(.leading, Space.s + 2)
        .padding(.trailing, Space.xs + 2)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
        .background(Palette.control.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension View {
    /// During the tour: a glowing ring on the item a step points at, and the rest of the
    /// header dimmed. No effect outside the tour.
    func spotlight(_ target: SpotlightTarget, in model: NotchViewModel) -> some View {
        modifier(SpotlightModifier(isTour: model.tourStep != nil, isLit: model.tourStep?.target == target))
    }
}

private struct SpotlightModifier: ViewModifier {
    let isTour: Bool
    let isLit: Bool
    @State private var pulse = false

    func body(content: Content) -> some View {
        content
            .opacity(isTour && !isLit ? 0.3 : 1)
            .allowsHitTesting(!isTour)
            .overlay {
                if isLit {
                    Capsule()
                        .strokeBorder(.white.opacity(pulse ? 0.9 : 0.45), lineWidth: 1.5)
                        .shadow(color: .white.opacity(pulse ? 0.6 : 0.2), radius: pulse ? 8 : 3)
                        .padding(-4)
                        .allowsHitTesting(false)
                        .onAppear {
                            guard !Motion.isReduced else { pulse = true; return }
                            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
                        }
                        .onDisappear { pulse = false }
                        .transition(.opacity)
                }
            }
            .animation(Motion.tab, value: isLit)
    }
}
