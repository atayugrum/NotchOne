import AppKit
import Carbon.HIToolbox

/// What a monitor shortcut does.
enum DisplayAction: Hashable, Sendable {
    /// To the quick switch input or, when the monitor is there, back to the Mac.
    case consoleToggle
    /// Disconnects the shortcut display, or connects it again.
    case connectionToggle
    /// Switches the shortcut display to this input.
    case input(UInt8)

    var key: String {
        switch self {
        case .consoleToggle: "console"
        case .connectionToggle: "connection"
        case .input(let code): "input-\(code)"
        }
    }

    init?(key: String) {
        switch key {
        case "console": self = .consoleToggle
        case "connection": self = .connectionToggle
        default:
            guard key.hasPrefix("input-"), let code = UInt8(key.dropFirst("input-".count)) else { return nil }
            self = .input(code)
        }
    }
}

enum ShortcutLogic {
    static let shortcutsKey = "displayShortcuts"
    /// UUID of the display the connection and input shortcuts act on; empty: under the pointer.
    static let targetKey = "displayShortcutTarget"

    /// ⌃⌥P for the quick switch (to the chosen input and back) until you pick another.
    static let defaults: [DisplayAction: HotKey] = [
        .consoleToggle: HotKey(keyCode: UInt32(kVK_ANSI_P), modifiers: UInt32(controlKey | optionKey), display: "⌃⌥P"),
    ]

    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    static func symbols(_ modifiers: UInt32) -> String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text
    }

    private static let namedKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥",
    ]

    private static let functionKeys: Set<Int> = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
                                                 kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]

    /// A global shortcut needs ⌃, ⌥ or ⌘ (⇧ alone would eat typing), except F-keys.
    static func isValid(keyCode: Int, modifiers: UInt32) -> Bool {
        let strong = UInt32(controlKey | optionKey | cmdKey)
        return modifiers & strong != 0 || functionKeys.contains(keyCode)
    }

    static func hotKey(keyCode: Int, modifiers: UInt32, characters: String?) -> HotKey? {
        guard isValid(keyCode: keyCode, modifiers: modifiers) else { return nil }
        let name = namedKeys[keyCode] ?? characters?.uppercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { return nil }
        return HotKey(keyCode: UInt32(keyCode), modifiers: modifiers, display: symbols(modifiers) + name)
    }

    // MARK: Stored form

    static func decode(_ stored: [String: [String: Any]]?) -> [DisplayAction: HotKey?] {
        var result: [DisplayAction: HotKey?] = [:]
        for (key, value) in stored ?? [:] {
            guard let action = DisplayAction(key: key) else { continue }
            if value["none"] as? Bool == true { result[action] = .some(nil); continue }
            guard let code = (value["keyCode"] as? NSNumber)?.uint32Value,
                  let modifiers = (value["modifiers"] as? NSNumber)?.uint32Value,
                  let display = value["display"] as? String else { continue }
            result[action] = HotKey(keyCode: code, modifiers: modifiers, display: display)
        }
        return result
    }

    static func encode(_ hotKey: HotKey?) -> [String: Any] {
        guard let hotKey else { return ["none": true] }
        return ["keyCode": NSNumber(value: hotKey.keyCode), "modifiers": NSNumber(value: hotKey.modifiers), "display": hotKey.display]
    }

    /// Saved choice (a shortcut, or cleared on purpose) over the default.
    static func resolve(_ action: DisplayAction, saved: [DisplayAction: HotKey?]) -> HotKey? {
        if let choice = saved[action] { return choice }
        return defaults[action]
    }

    /// What gets registered with macOS: the quick switch only once it has an input to go
    /// to, so ⌃⌥P isn't taken from other apps for nothing.
    static func registered(_ action: DisplayAction, saved: [DisplayAction: HotKey?], hasQuickSwitch: Bool) -> HotKey? {
        if action == .consoleToggle, !hasQuickSwitch { return nil }
        return resolve(action, saved: saved)
    }
}

/// Registers the monitor shortcuts with `HotKeyCenter` and runs them.
@MainActor
@Observable
final class DisplayShortcuts {
    static let shared = DisplayShortcuts()

    /// Shortcuts macOS wouldn't register (another app has the combo).
    private(set) var taken: Set<DisplayAction> = []
    @ObservationIgnored private var registered: [UInt32] = []
    @ObservationIgnored private var suspended = false

    private init() {}

    func hotKey(for action: DisplayAction) -> HotKey? {
        ShortcutLogic.resolve(action, saved: saved)
    }

    func set(_ hotKey: HotKey?, for action: DisplayAction) {
        var stored = UserDefaults.standard.dictionary(forKey: ShortcutLogic.shortcutsKey) as? [String: [String: Any]] ?? [:]
        stored[action.key] = ShortcutLogic.encode(hotKey)
        UserDefaults.standard.set(stored, forKey: ShortcutLogic.shortcutsKey)
        registerAll()
    }

    /// While a shortcut is being recorded, the old ones mustn't fire.
    func suspend(_ on: Bool) {
        suspended = on
        registerAll()
    }

    func registerAll() {
        registered.forEach(HotKeyCenter.shared.unregister)
        registered = []
        taken = []
        guard DisplayControl.isEnabled, !suspended else { return }
        let saved = self.saved
        let hasQuickSwitch = DisplayController.shared.hasQuickSwitch
        for action in actions() {
            guard let hotKey = ShortcutLogic.registered(action, saved: saved, hasQuickSwitch: hasQuickSwitch) else { continue }
            if let id = HotKeyCenter.shared.register(hotKey, action: { [weak self] in self?.run(action) }) {
                registered.append(id)
            } else {
                taken.insert(action)
            }
        }
    }

    /// Every action that can have a shortcut right now (inputs of the shortcut display).
    /// Saved input shortcuts count even before the monitors are found (right after launch).
    func actions() -> [DisplayAction] {
        var list: [DisplayAction] = [.consoleToggle, .connectionToggle]
        if let display = inputTarget() {
            list += DisplayController.shared.inputPorts(of: display).map { .input($0.code) }
        }
        for action in saved.keys where !list.contains(action) { list.append(action) }
        return list
    }

    // MARK: Running

    private func run(_ action: DisplayAction) {
        let controller = DisplayController.shared
        switch action {
        case .consoleToggle:
            Task { await controller.toggleConsole() }
        case .connectionToggle:
            if let display = connectionTarget() {
                if display.isConnected { controller.disconnect(display.id) } else { controller.reconnect(display.uuid) }
            }
        case .input(let code):
            if let display = inputRunTarget(), display.isConnected {
                Task { await controller.switchInput(code, on: display.id) }
            }
        }
    }

    private var saved: [DisplayAction: HotKey?] {
        ShortcutLogic.decode(UserDefaults.standard.dictionary(forKey: ShortcutLogic.shortcutsKey) as? [String: [String: Any]])
    }

    private var chosenUUID: String? {
        UserDefaults.standard.string(forKey: ShortcutLogic.targetKey).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The chosen display; with "under the pointer", a display taken out by hand comes back
    /// first, else the one under the pointer goes.
    private func connectionTarget() -> ManagedDisplay? {
        let controller = DisplayController.shared
        if let uuid = chosenUUID { return controller.displays.first { $0.uuid == uuid } }
        return controller.displays.first { !$0.isConnected && !$0.isOnConsole } ?? controller.displayUnderPointer()
    }

    /// Where an input shortcut goes: the chosen display, else the one under the pointer if
    /// it answers DDC, else the first that does.
    private func inputRunTarget() -> ManagedDisplay? {
        let controller = DisplayController.shared
        if let uuid = chosenUUID { return controller.displays.first { $0.uuid == uuid } }
        if let under = controller.displayUnderPointer(), under.hasDDC { return under }
        return controller.displays.first { $0.hasDDC }
    }

    /// The chosen display, else the first one that answers DDC (whose inputs the shortcut
    /// list shows).
    func inputTarget() -> ManagedDisplay? {
        let displays = DisplayController.shared.displays
        if let uuid = chosenUUID, let chosen = displays.first(where: { $0.uuid == uuid }) { return chosen }
        return displays.first { $0.hasDDC }
    }
}
