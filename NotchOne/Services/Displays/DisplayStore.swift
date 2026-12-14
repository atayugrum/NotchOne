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
    static let capabilitiesKey = "displayCapabilityInputs"
    static let hiddenInputsKey = "displayHiddenInputs"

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
    /// The input the quick switch goes to, as chosen; nil when not chosen or chosen None.
    func consoleInput(_ uuid: String) -> UInt8? {
        guard let raw = rawInput(Self.consoleInputKey, uuid), raw >= 0 else { return nil }
        return UInt8(truncatingIfNeeded: raw)
    }
    /// None was chosen for the quick switch (so no guess from the input names either).
    func consoleInputIsNone(_ uuid: String) -> Bool { rawInput(Self.consoleInputKey, uuid).map { $0 < 0 } ?? false }
    func setConsoleInput(_ code: UInt8?, uuid: String) {
        var all = defaults.dictionary(forKey: Self.consoleInputKey) ?? [:]
        all[uuid] = code.map(Int.init) ?? -1
        defaults.set(all, forKey: Self.consoleInputKey)
    }

    private func input(_ key: String, _ uuid: String) -> UInt8? {
        rawInput(key, uuid).map { UInt8(truncatingIfNeeded: $0) }
    }

    private func rawInput(_ key: String, _ uuid: String) -> Int? {
        (defaults.dictionary(forKey: key)?[uuid] as? NSNumber)?.intValue
    }

    private func setInput(_ code: UInt8, _ key: String, _ uuid: String) {
        var all = defaults.dictionary(forKey: key) ?? [:]
        all[uuid] = Int(code)
        defaults.set(all, forKey: key)
    }

    // MARK: Capabilities and hidden inputs

    /// The inputs the monitor reported in its capabilities; nil until it was asked.
    func capabilityInputs(_ uuid: String) -> [UInt8]? {
        (defaults.dictionary(forKey: Self.capabilitiesKey)?[uuid] as? [NSNumber])?.map { UInt8(truncatingIfNeeded: $0.intValue) }
    }

    func setCapabilityInputs(_ codes: [UInt8], uuid: String) {
        var all = defaults.dictionary(forKey: Self.capabilitiesKey) ?? [:]
        all[uuid] = codes.map { NSNumber(value: $0) }
        defaults.set(all, forKey: Self.capabilitiesKey)
    }

    func hiddenInputs(_ uuid: String) -> Set<UInt8> {
        Set((defaults.dictionary(forKey: Self.hiddenInputsKey)?[uuid] as? [NSNumber])?.map { UInt8(truncatingIfNeeded: $0.intValue) } ?? [])
    }

    func setHidden(_ hidden: Bool, code: UInt8, uuid: String) {
        var codes = hiddenInputs(uuid)
        if hidden { codes.insert(code) } else { codes.remove(code) }
        var all = defaults.dictionary(forKey: Self.hiddenInputsKey) ?? [:]
        all[uuid] = codes.sorted().map { NSNumber(value: $0) }
        defaults.set(all, forKey: Self.hiddenInputsKey)
    }
}
