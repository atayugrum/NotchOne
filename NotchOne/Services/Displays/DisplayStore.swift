import CoreGraphics
import Foundation

/// A display NotchOne took out of the layout, remembered so it stays in the list (greyed)
/// and is put back on quit, or on the next launch after a crash.
struct DisconnectedDisplay: Equatable, Sendable {
    let uuid: String
    let id: CGDirectDisplayID
    let name: String
    let vendor: UInt32
    let model: UInt32
    /// Taken out by "Switch to the console", so the way back also switches the input back.
    let forConsole: Bool
}

/// Monitor settings and state in UserDefaults, keyed by display UUID (display IDs can
/// change after sleep or replugging; the UUID doesn't).
struct DisplayStore {
    static let disconnectedKey = "displayDisconnected"
    static let portNamesKey = "displayPortNames"
    static let macInputKey = "displayMacInput"
    static let consoleInputKey = "displayConsoleInput"

    var defaults: UserDefaults = .standard

    // MARK: Disconnected displays

    var disconnected: [DisconnectedDisplay] {
        let saved = defaults.dictionary(forKey: Self.disconnectedKey) as? [String: [String: Any]] ?? [:]
        return saved.compactMap { uuid, value in
            guard let id = (value["id"] as? NSNumber)?.uint32Value else { return nil }
            return DisconnectedDisplay(
                uuid: uuid,
                id: id,
                name: value["name"] as? String ?? "",
                vendor: (value["vendor"] as? NSNumber)?.uint32Value ?? 0,
                model: (value["model"] as? NSNumber)?.uint32Value ?? 0,
                forConsole: value["forConsole"] as? Bool ?? false
            )
        }
        .sorted { $0.name < $1.name }
    }

    func addDisconnected(_ display: DisconnectedDisplay) {
        var saved = defaults.dictionary(forKey: Self.disconnectedKey) as? [String: [String: Any]] ?? [:]
        saved[display.uuid] = [
            "id": NSNumber(value: display.id),
            "name": display.name,
            "vendor": NSNumber(value: display.vendor),
            "model": NSNumber(value: display.model),
            "forConsole": display.forConsole,
        ]
        defaults.set(saved, forKey: Self.disconnectedKey)
    }

    func removeDisconnected(_ uuid: String) {
        var saved = defaults.dictionary(forKey: Self.disconnectedKey) as? [String: [String: Any]] ?? [:]
        guard saved.removeValue(forKey: uuid) != nil else { return }
        defaults.set(saved, forKey: Self.disconnectedKey)
    }

    // MARK: Inputs

    func portNames(_ uuid: String) -> [String: String] {
        (defaults.dictionary(forKey: Self.portNamesKey)?[uuid] as? [String: String]) ?? [:]
    }

    func setPortName(_ name: String, code: UInt8, uuid: String) {
        var all = defaults.dictionary(forKey: Self.portNamesKey) as? [String: [String: String]] ?? [:]
        var names = all[uuid] ?? [:]
        names[String(code)] = name
        all[uuid] = names
        defaults.set(all, forKey: Self.portNamesKey)
    }

    static let chosenMacInputKey = "displayMacInputChosen"

    /// The input the Mac was first seen on (detected).
    func macInput(_ uuid: String) -> UInt8? { input(Self.macInputKey, uuid) }
    /// The input picked in Settings → Displays.
    func chosenMacInput(_ uuid: String) -> UInt8? { input(Self.chosenMacInputKey, uuid) }
    func setChosenMacInput(_ code: UInt8, uuid: String) { setInput(code, Self.chosenMacInputKey, uuid) }
    func setMacInput(_ code: UInt8, uuid: String) { setInput(code, Self.macInputKey, uuid) }
    func consoleInput(_ uuid: String) -> UInt8? { input(Self.consoleInputKey, uuid) }
    func setConsoleInput(_ code: UInt8, uuid: String) { setInput(code, Self.consoleInputKey, uuid) }

    private func input(_ key: String, _ uuid: String) -> UInt8? {
        (defaults.dictionary(forKey: key)?[uuid] as? NSNumber).map { UInt8(truncatingIfNeeded: $0.intValue) }
    }

    private func setInput(_ code: UInt8, _ key: String, _ uuid: String) {
        var all = defaults.dictionary(forKey: key) ?? [:]
        all[uuid] = Int(code)
        defaults.set(all, forKey: key)
    }
}
