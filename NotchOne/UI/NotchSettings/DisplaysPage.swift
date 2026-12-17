import AppKit
import ApplicationServices
import SwiftUI

/// Settings → Displays: the switch for monitor control, then monitor shortcuts, input
/// names, which input is the Mac's and where the quick switch goes.
struct DisplaysPage: View {
    private let controller = DisplayController.shared
    private let shortcuts = DisplayShortcuts.shared
    @AppStorage(ShortcutLogic.targetKey) private var target = ""
    @AppStorage(DisplayControl.enabledKey) private var enabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            NotchDisplaysGroup()
            MonitorControlGroup()
            if enabled {
                shortcutsGroup
                MonitorInputsGroups()
            }
        }
        .onAppear { shortcuts.registerAll() }
    }

    private var shortcutsGroup: some View {
        SettingsGroup(
            title: "Shortcuts",
            footer: "Work in any app. Press a combination with ⌃, ⌥ or ⌘; Delete clears it, Esc keeps the old one."
        ) {
            SettingsRow(
                title: quickSwitchTitle,
                detail: controller.hasQuickSwitch ? takenDetail(.consoleToggle) : "Choose an input under “Quick switch goes to” first."
            ) {
                ShortcutRecorder(hotKey: shortcuts.hotKey(for: .consoleToggle)) { shortcuts.set($0, for: .consoleToggle) }
            }
            RowDivider()
            shortcutRow(.connectionToggle, title: "Disconnect or connect the display")
            if let display = shortcuts.inputTarget() {
                ForEach(controller.inputPorts(of: display)) { port in
                    RowDivider()
                    shortcutRow(.input(port.code), title: "Switch to \(port.name)")
                }
            }
            RowDivider()
            SettingsRow(title: "Display for these", detail: "The one the disconnect and input shortcuts act on.") {
                PillMenu(
                    value: controller.displays.first { $0.uuid == target }?.name ?? String(localized: "Under the pointer"),
                    options: controller.displays.map { (id: $0.uuid, name: $0.name) },
                    extra: (id: "", name: String(localized: "Under the pointer"))
                ) { target = $0; shortcuts.registerAll() }
            }
        }
    }

    private var quickSwitchTitle: LocalizedStringKey {
        guard let display = controller.displays.first(where: { controller.consoleInput(of: $0) != nil }),
              let other = controller.consoleInput(of: display) else { return "Quick switch and back" }
        let mac = controller.inputPorts(of: display).first { $0.code == controller.macInput(of: display) }?.name ?? "Mac"
        return "Switch to \(other.name) / back to \(mac)"
    }

    private func takenDetail(_ action: DisplayAction) -> LocalizedStringKey? {
        shortcuts.taken.contains(action) ? "Another app already uses this combination." : nil
    }

    private func shortcutRow(_ action: DisplayAction, title: LocalizedStringKey) -> some View {
        SettingsRow(title: title, detail: takenDetail(action)) {
            ShortcutRecorder(hotKey: shortcuts.hotKey(for: action)) { shortcuts.set($0, for: action) }
        }
    }
}

/// Names of a monitor's inputs, which ones show, which one is this Mac's and where the
/// quick switch goes.
struct InputsGroup: View {
    let display: ManagedDisplay
    let controller: DisplayController
    @State private var names: [UInt8: String] = [:]

    var body: some View {
        let all = controller.allInputPorts(of: display)
        let shown = controller.inputPorts(of: display)
        SettingsGroup(title: "Inputs: \(display.name)", footer: "Name each input after what's plugged into it. Hide the ones you don't use.") {
            ForEach(all) { port in
                let hidden = controller.isHidden(port, of: display)
                SettingsRow(title: .verbatim(InputPortLabel.code(port.code))) {
                    TextField("Name", text: binding(for: port))
                        .textFieldStyle(.plain)
                        .font(Typo.body)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 130)
                        .foregroundStyle(hidden ? .tertiary : .primary)
                        .onSubmit { save(port) }
                    Button {
                        controller.setHidden(!hidden, port: port, of: display)
                    } label: {
                        Image(systemName: hidden ? "eye.slash" : "eye")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(hidden ? .tertiary : .secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(hidden ? String(localized: "Show this input") : String(localized: "Hide this input"))
                }
                RowDivider()
            }
            let missing = InputPortLabel.standardCodes.filter { code in !all.contains { $0.code == code } }
            if !missing.isEmpty {
                SettingsRow(title: "Add an input", detail: "For one the monitor didn't list.") {
                    PillMenu(value: String(localized: "Choose…"), options: missing.map { (id: String($0), name: InputPortLabel.code($0)) }) { id in
                        if let code = UInt8(id) { controller.addInput(code, to: display) }
                    }
                }
                RowDivider()
            }
            SettingsRow(title: "This Mac is on") {
                PillMenu(
                    value: shown.first { $0.code == controller.macInput(of: display) }?.name ?? "–",
                    options: shown.map { (id: String($0.code), name: $0.name) }
                ) { id in
                    if let code = UInt8(id) { controller.setMacInput(code, of: display) }
                }
            }
            RowDivider()
            SettingsRow(title: "Quick switch goes to", detail: "One click or ⌃⌥P hands the monitor to that input, and back.") {
                PillMenu(
                    value: controller.consoleInput(of: display)?.name ?? String(localized: "None"),
                    options: shown.filter { $0.code != controller.macInput(of: display) }.map { (id: String($0.code), name: $0.name) },
                    extra: (id: "none", name: String(localized: "None"))
                ) { id in
                    controller.setConsoleInput(UInt8(id), of: display)
                }
            }
        }
        .onDisappear { all.forEach(save) }
    }

    private func binding(for port: InputPort) -> Binding<String> {
        Binding(get: { names[port.code] ?? port.name }, set: { names[port.code] = $0 })
    }

    private func save(_ port: InputPort) {
        guard let name = names[port.code], name != port.name else { return }
        controller.store.setPortName(name, code: port.code, uuid: display.uuid)
        controller.portsChanged()
    }
}

/// Click, then press the combination. Delete clears it; Esc cancels.
private struct ShortcutRecorder: View {
    let hotKey: HotKey?
    let onChange: (HotKey?) -> Void
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? String(localized: "Press keys…") : hotKey?.display ?? String(localized: "None"))
                .font(Typo.captionStrong)
                .foregroundStyle(recording ? .white : hotKey == nil ? .secondary : .primary)
                .padding(.horizontal, Space.s + 2)
                .frame(minWidth: 70)
                .frame(height: 26)
                .background(recording ? Color.accentColor.opacity(0.5) : Palette.control, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        DisplayShortcuts.shared.suspend(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = Int(event.keyCode)
            switch code {
            case 53: // Esc
                stop()
            case 51, 117: // Delete, Forward Delete
                onChange(nil)
                stop()
            default:
                let modifiers = ShortcutLogic.carbonModifiers(event.modifierFlags)
                guard let key = ShortcutLogic.hotKey(keyCode: code, modifiers: modifiers, characters: event.charactersIgnoringModifiers) else {
                    NSSound.beep()
                    return nil
                }
                onChange(key)
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard recording else { return }
        recording = false
        DisplayShortcuts.shared.suspend(false)
    }
}

/// Which displays show the notch: in Settings → Displays and the tour.
struct NotchDisplaysGroup: View {
    @AppStorage(NotchDisplays.key) private var notchDisplays = NotchDisplays.fallback
    @AppStorage(SettingsKey.showOnDisplaysWithoutNotch)
    private var showOnDisplaysWithoutNotch = SettingsDefault.showOnDisplaysWithoutNotch

    var body: some View {
        SettingsGroup(title: "Notch") {
            ChoiceRow(title: "Show the notch on", options: NotchDisplays.allCases, selection: $notchDisplays) { $0.title }
            // Off with no notched display connected, NotchOne would have nowhere to show (and
            // no way back to this switch), so it's only offered when there is one.
            if notchDisplays == .main, NSScreen.screens.contains(where: \.hasHardwareNotch) {
                RowDivider()
                ToggleRow(title: "Show a notch on displays without one", isOn: $showOnDisplaysWithoutNotch)
            }
        }
    }
}

/// The switch for monitor control, and the keys' Accessibility once it's on: in Settings →
/// Displays and the tour.
struct MonitorControlGroup: View {
    @AppStorage(DisplayControl.enabledKey) private var enabled = false
    /// Rechecked below: the row goes once Accessibility is allowed in System Settings.
    @State private var keysAllowed = DisplayControl.keysAllowed

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            SettingsGroup(title: "Monitors", footer: footer) {
                ToggleRow(
                    title: "Control external displays",
                    detail: "Brightness, volume and inputs of your monitors, from the notch and the keyboard.",
                    isOn: Binding(get: { enabled }, set: { DisplayControl.setEnabled($0) })
                )
            }
            if enabled, !keysAllowed {
                SettingsGroup {
                    SettingsRow(title: "Brightness and volume keys", detail: "Need Accessibility to reach the monitor under the pointer.") {
                        // The prompt puts NotchOne in the Accessibility list and links to it,
                        // the same as the other pages.
                        PillButton(title: "Allow…") {
                            SystemPromptWatcher.expectPrompt()
                            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                            _ = AXIsProcessTrustedWithOptions(options)
                            keysAllowed = DisplayControl.keysAllowed
                        }
                    }
                }
            }
        }
        .task {
            // Picks up Accessibility once it's granted in System Settings.
            while !Task.isCancelled, !keysAllowed {
                try? await Task.sleep(for: .seconds(2))
                keysAllowed = DisplayControl.keysAllowed
            }
        }
    }

    private var footer: LocalizedStringKey {
        DDCChannel.isSupported
            ? "Uses DDC/CI. A monitor that doesn't answer it is dimmed in software instead."
            : "This Mac can't talk to monitors over DDC, so brightness dims the picture instead."
    }
}

/// Each monitor's inputs (names, which is the Mac's, the quick switch), for the monitors that
/// answer DDC: in Settings → Displays and the tour.
struct MonitorInputsGroups: View {
    private let controller = DisplayController.shared

    var body: some View {
        ForEach(controller.displays.filter(\.hasDDC)) { display in
            InputsGroup(display: display, controller: controller)
        }
    }
}
