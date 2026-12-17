import SwiftUI

// MARK: - General

struct GeneralPage: View {
    @AppStorage(SettingsKey.openOnHover) private var openOnHover = SettingsDefault.openOnHover
    @AppStorage(SettingsKey.openDelayMs) private var openDelayMs = SettingsDefault.openDelayMs
    @AppStorage(SettingsKey.closeDelayMs) private var closeDelayMs = SettingsDefault.closeDelayMs
    @AppStorage(SystemAudioMeter.enabledKey) private var barsFollowAudio = true
    /// Watched so the switch below turns on once System Audio Recording is allowed.
    @AppStorage(PermissionGate.key) private var requestedPermissions = ""
    /// The bars heard only silence while music played: macOS hasn't allowed it.
    @AppStorage(SystemAudioMeter.silencedKey) private var barsSilenced = false
    @AppStorage(SettingsKey.gesturesEnabled) private var gesturesEnabled = SettingsDefault.gesturesEnabled
    @AppStorage(SettingsKey.earPreview) private var earPreview = SettingsDefault.earPreview
    @AppStorage(SettingsKey.hideFromCapture) private var hideFromCapture = SettingsDefault.hideFromCapture
    @AppStorage(SettingsKey.lockScreenWidget) private var lockScreenWidget = SettingsDefault.lockScreenWidget

    @State private var launchAtLogin = LaunchAtLogin.isOn
    @State private var launchNeedsApproval = LaunchAtLogin.needsApproval
    @State private var launchError: String?
    @State private var language = AppLanguage.current()
    /// The language that's on screen now; a different choice needs a restart.
    private let runningLanguage = AppLanguage.atLaunch

    /// On only once it's allowed: turning it on is the Allow button, which is when macOS asks.
    private var barsFollowAudioBinding: Binding<Bool> {
        Binding(
            get: { barsFollowAudio && LayoutLogic.contains(PermissionKind.systemAudio.rawValue, in: requestedPermissions) },
            set: { on in
                if on { SystemAudioMeter.shared.requestAccess() } else { barsFollowAudio = false }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            SettingsGroup {
                ChoiceRow(title: "Language", options: AppLanguage.allCases, selection: $language) { $0.title }
                    .onChange(of: language) { _, newValue in AppLanguage.set(newValue) }
                if language != runningLanguage {
                    SettingsRow(title: "Restart NotchOne to switch the language") {
                        PillButton(title: "Restart", symbol: "arrow.clockwise") { AppLanguage.relaunch() }
                    }
                }
            }

            SettingsGroup {
                ToggleRow(title: "Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in updateLaunchAtLogin(newValue) }
                    .onAppear { refreshLaunchAtLogin() }
                if launchNeedsApproval {
                    SettingsRow(title: "Needs your approval") {
                        PillButton(title: "Open Login Items…") { LaunchAtLogin.openLoginItemsSettings() }
                    }
                }
                if let launchError {
                    Text(launchError).font(Typo.micro).foregroundStyle(.red).padding(.bottom, Space.s)
                }
                RowDivider()
                ToggleRow(
                    title: "Sound bars follow the music",
                    detail: "Listens to what the Mac plays to move the bars beside the notch. macOS asks once; nothing is recorded.",
                    isOn: barsFollowAudioBinding
                )
                if barsFollowAudioBinding.wrappedValue && barsSilenced {
                    SettingsRow(
                        title: "macOS isn't letting NotchOne hear the music",
                        detail: "Allow NotchOne under Screen & System Audio Recording; the bars play their own loop until then."
                    ) {
                        PillButton(title: "Open…") { PrivacyPane.open("Privacy_ScreenCapture") }
                    }
                }
                RowDivider()
                ToggleRow(
                    title: "Hide from screen sharing",
                    detail: "Asks screenshots and screen sharing to leave the notch out. Some apps may still capture it.",
                    isOn: $hideFromCapture
                )
            }

            SettingsGroup(title: "Opening") {
                ChoiceRow(title: "Open the notch", options: [true, false], selection: $openOnHover) {
                    $0 ? String(localized: "On hover") : String(localized: "On click")
                }
                if openOnHover {
                    RowDivider()
                    SliderRow(title: "Open delay", value: $openDelayMs, range: 0...600, step: 10) { "\(Int($0)) ms" }
                }
                RowDivider()
                SliderRow(title: "Close delay", value: $closeDelayMs, range: 0...1000, step: 50) { "\(Int($0)) ms" }
                RowDivider()
                ToggleRow(
                    title: "Trackpad swipes",
                    detail: "Sideways on the tabs switches tabs, on Now Playing or the closed notch skips tracks; down on the closed notch opens it.",
                    isOn: $gesturesEnabled
                )
                // Only a real notch has sides to point at; elsewhere the switch would do nothing.
                if NSScreen.screens.contains(where: \.hasHardwareNotch) {
                    RowDivider()
                    ToggleRow(
                        title: "Song name on hover",
                        detail: "Pointing at the sides of the closed notch shows what's playing.",
                        isOn: $earPreview
                    )
                }
            }

            SettingsGroup(
                title: "Shortcuts",
                footer: "Search looks through clipboard history, shelf files and tabs."
            ) {
                if Translator.isSupported {
                    shortcut("Translate the selection", HotKey.translate.display)
                }
                RowDivider()
                shortcut("Search", HotKey.palette.display)
            }

            SettingsGroup(
                footer: SkyLightSpace.isAvailable
                    ? "A small Now Playing and battery card under the notch while your Mac is locked. Uses a private macOS feature; turn it off if anything looks wrong."
                    : "Not available on this version of macOS."
            ) {
                ToggleRow(title: "Now Playing on the lock screen", detail: "Experimental", isOn: $lockScreenWidget)
                    .disabled(!SkyLightSpace.isAvailable)
            }
        }
    }

    private func shortcut(_ title: LocalizedStringKey, _ keys: String) -> some View {
        SettingsRow(title: title) {
            Text(keys)
                .font(Typo.number(12, weight: .medium))
                .padding(.horizontal, Space.s)
                .frame(height: 22)
                .background(Palette.control, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        guard enabled != LaunchAtLogin.isOn else { return refreshLaunchAtLogin() }
        do {
            try LaunchAtLogin.set(enabled)
            launchError = nil
        } catch {
            launchError = String(localized: "Couldn't change the login item: \(error.localizedDescription)")
        }
        refreshLaunchAtLogin()
    }

    /// What macOS says now: it can change in System Settings while NotchOne runs.
    private func refreshLaunchAtLogin() {
        launchAtLogin = LaunchAtLogin.isOn
        launchNeedsApproval = LaunchAtLogin.needsApproval
    }
}

// MARK: - Appearance

struct AppearancePage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            NotchSizeGroup()
            NotchStyleGroup()
            PashaSettingsGroup()
        }
    }
}

/// Mode, size and the shape on displays without a notch: in Settings → Appearance and the tour.
struct NotchSizeGroup: View {
    @AppStorage(SettingsKey.notchMode) private var notchMode = SettingsDefault.notchMode
    @AppStorage(SettingsKey.notchOutline) private var outline = SettingsDefault.notchOutline
    @AppStorage(SettingsKey.panelSize) private var panelSize = SettingsDefault.panelSize

    var body: some View {
        SettingsGroup(
            footer: "Compact opens a small notch with one row: what's playing, the weather, jobs and the battery. Click anything to see everything."
        ) {
            ChoiceRow(title: "Mode", options: NotchMode.allCases, selection: $notchMode) { $0.title }
            RowDivider()
            ChoiceRow(title: "Size", options: PanelSize.allCases, selection: $panelSize) { $0.title }
            RowDivider()
            ChoiceRow(
                title: "Shape without a notch",
                detail: "Displays with a real notch always use the notch shape.",
                options: NotchOutline.allCases,
                selection: $outline
            ) { $0.title }
        }
    }
}

/// Look, glass and colour: in Settings → Appearance and the tour.
struct NotchStyleGroup: View {
    @AppStorage(SettingsKey.notchStyle) private var style = SettingsDefault.notchStyle
    @AppStorage(SettingsKey.glassStrength) private var glassStrength = SettingsDefault.glassStrength
    @AppStorage(SettingsKey.albumTint) private var albumTint = SettingsDefault.albumTint
    @AppStorage(SettingsKey.tintMode) private var tintMode = SettingsDefault.tintMode
    @AppStorage(SettingsKey.tintColor) private var tintColor = SettingsDefault.tintColor
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var title: LocalizedStringKey? = "Style"

    var body: some View {
        SettingsGroup(
            title: title,
            footer: reduceTransparency ? "Reduce Transparency is on in Accessibility settings, so the glass is shown as a solid surface." : nil
        ) {
            ChoiceRow(title: "Look", options: NotchStyle.allCases, selection: $style) { $0.title }
            if style == .glass {
                RowDivider()
                SliderRow(title: "Glass", value: $glassStrength, range: 0...1) { $0 < 0.34 ? String(localized: "Less glass") : $0 > 0.7 ? String(localized: "More glass") : String(localized: "Balanced") }
            }
            RowDivider()
            ChoiceRow(
                title: "Colour",
                detail: tintMode == .byTab ? "Each tab has its own colour." : nil,
                options: TintMode.allCases,
                selection: $tintMode
            ) { $0.title }
            if tintMode == .single {
                RowDivider()
                SettingsRow(title: "Pick a colour") {
                    ColourSwatches(selection: $tintColor)
                }
                RowDivider()
                HueRow(hex: $tintColor)
            }
            if style == .glass {
                RowDivider()
                ToggleRow(title: "Tint with the album colour", isOn: $albumTint)
            }
        }
    }
}

/// Pasha on or off, where he lives and what he wears: in Settings → Appearance and the tour.
struct PashaSettingsGroup: View {
    @AppStorage(SettingsKey.petEnabled) private var petEnabled = SettingsDefault.petEnabled
    @AppStorage(SettingsKey.petHome) private var petHome = SettingsDefault.petHome
    @AppStorage(SettingsKey.petAccessory) private var petAccessory = SettingsDefault.petAccessory
    @AppStorage(SettingsKey.petDressForWeather) private var dressForWeather = SettingsDefault.petDressForWeather

    var body: some View {
        SettingsGroup {
            ToggleRow(
                title: "Pasha",
                detail: "Your golden retriever. He naps when you step away, dances to music, plays fetch and carries files to the Shelf.",
                isOn: $petEnabled
            )
            if petEnabled {
                RowDivider()
                ChoiceRow(
                    title: "Lives",
                    detail: petHome == .screen ? "Drag him anywhere, rub the pointer over him to pet him, right-click for treats and the ball." : nil,
                    options: PetHome.allCases,
                    selection: $petHome
                ) { $0.title }
                RowDivider()
                ChoiceRow(title: "Wears", options: PetAccessory.allCases, selection: $petAccessory) { $0.title }
                RowDivider()
                ToggleRow(
                    title: "Dress for the weather",
                    detail: "A raincoat in the rain, a beanie in the cold, sunglasses in the sun, a party hat on special days.",
                    isOn: $dressForWeather
                )
            }
        }
    }
}
