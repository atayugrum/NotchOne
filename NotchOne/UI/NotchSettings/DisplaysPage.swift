import AppKit
import SwiftUI

/// Settings → Displays: monitor shortcuts, input names and which input is the Mac's and
/// the console's. Only while monitor control is on.
struct DisplaysPage: View {
    private let controller = DisplayController.shared
    private let shortcuts = DisplayShortcuts.shared
    @AppStorage(ShortcutLogic.targetKey) private var target = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            SettingsGroup(
                title: "Shortcuts",
                footer: "Work in any app. Press a combination with ⌃, ⌥ or ⌘; Delete clears it, Esc keeps the old one."
            ) {
                shortcutRow(.consoleToggle, title: consoleTitle)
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
            ForEach(controller.displays.filter(\.hasDDC)) { display in
                InputsGroup(display: display, controller: controller)
            }
        }
        .onAppear { shortcuts.registerAll() }
    }

    private var consoleTitle: LocalizedStringKey {
        guard let display = controller.displays.first(where: { controller.consoleInput(of: $0) != nil }),
              let console = controller.consoleInput(of: display) else { return "Switch to the console / back to the Mac" }
        let mac = controller.inputPorts(of: display).first { $0.code == controller.macInput(of: display) }?.name ?? "Mac"
        return "Switch to \(console.name) / back to \(mac)"
    }

    private func shortcutRow(_ action: DisplayAction, title: LocalizedStringKey) -> some View {
        SettingsRow(title: title, detail: shortcuts.taken.contains(action) ? "Another app already uses this combination." : nil) {
            ShortcutRecorder(hotKey: shortcuts.hotKey(for: action)) { shortcuts.set($0, for: action) }
        }
    }
}

/// Names of a monitor's inputs, and which one is this Mac's and the console's.
private struct InputsGroup: View {
    let display: ManagedDisplay
    let controller: DisplayController
    @State private var names: [UInt8: String] = [:]

    var body: some View {
        let ports = controller.inputPorts(of: display)
        SettingsGroup(title: "Inputs: \(display.name)", footer: "Name each input after what's plugged into it.") {
            ForEach(ports) { port in
                SettingsRow(title: .verbatim(InputPortLabel.code(port.code))) {
                    TextField("Name", text: binding(for: port))
                        .textFieldStyle(.plain)
                        .font(Typo.body)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 140)
                        .onSubmit { save(port) }
                }
                RowDivider()
            }
            SettingsRow(title: "This Mac is on") {
                PillMenu(
                    value: ports.first { $0.code == controller.macInput(of: display) }?.name ?? "–",
                    options: ports.map { (id: String($0.code), name: $0.name) }
                ) { id in
                    if let code = UInt8(id) { controller.setMacInput(code, of: display) }
                }
            }
            RowDivider()
            SettingsRow(title: "The console is on") {
                PillMenu(
                    value: controller.consoleInput(of: display)?.name ?? String(localized: "None"),
                    options: ports.map { (id: String($0.code), name: $0.name) }
                ) { id in
                    if let code = UInt8(id) { controller.setConsoleInput(code, of: display) }
                }
            }
        }
        .onDisappear { ports.forEach(save) }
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

/// "HDMI 1" for input 0x11: what the monitor itself calls the port.
enum InputPortLabel {
    /// A symbol for what's plugged into an input, guessed from the name you gave it.
    static func symbol(for name: String) -> String {
        let name = name.lowercased()
        if ["ps", "xbox", "switch", "konsol", "console", "steam"].contains(where: name.contains) { return "gamecontroller.fill" }
        if ["mac", "laptop", "notebook"].contains(where: name.contains) { return "laptopcomputer" }
        if ["pc", "windows", "desktop", "bilgisayar"].contains(where: name.contains) { return "desktopcomputer" }
        if ["tv", "apple tv", "chromecast", "fire"].contains(where: name.contains) { return "appletv.fill" }
        return "rectangle.on.rectangle"
    }

    static func code(_ code: UInt8) -> String {
        switch code {
        case 0x01: "VGA 1"
        case 0x03: "DVI 1"
        case 0x0F: "DisplayPort 1"
        case 0x10: "DisplayPort 2"
        case 0x11: "HDMI 1"
        case 0x12: "HDMI 2"
        case 0x1B: "USB-C"
        default: String(format: "Input 0x%02X", code)
        }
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
