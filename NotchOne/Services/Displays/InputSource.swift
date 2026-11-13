import Foundation

/// A monitor input (VCP 0x60 value) and what's plugged into it.
struct InputPort: Identifiable, Equatable, Sendable {
    let code: UInt8
    var name: String

    var id: UInt8 { code }
}

/// Which inputs a monitor has, what they're called, and which ones the Mac and the
/// console use. Pure; the stored form is a `[String: Any]` per display UUID.
enum InputLogic {
    /// MCCS input source values.
    static let displayPort1: UInt8 = 0x0F
    static let displayPort2: UInt8 = 0x10
    static let hdmi1: UInt8 = 0x11
    static let hdmi2: UInt8 = 0x12

    /// Lenovo Legion 27U-10: HDMI 1 = PS5, HDMI 2 = this Mac, DisplayPort = the PC.
    static let lenovo27U10 = (vendor: UInt32(12462), model: UInt32(26577))

    /// Many monitors put flags in the high byte of 0x60; the input is the low byte.
    static func input(from value: UInt16) -> UInt8 {
        UInt8(value & 0xFF)
    }

    static func defaultPorts(vendor: UInt32, model: UInt32) -> [InputPort] {
        if (vendor, model) == lenovo27U10 {
            return [
                InputPort(code: hdmi1, name: "PS5"),
                InputPort(code: hdmi2, name: "Mac"),
                InputPort(code: displayPort1, name: "PC"),
            ]
        }
        return [
            InputPort(code: hdmi1, name: "HDMI 1"),
            InputPort(code: hdmi2, name: "HDMI 2"),
            InputPort(code: displayPort1, name: "DisplayPort"),
        ]
    }

    /// The input "Switch to the console" goes to: the one named PS5 (or another console),
    /// else none.
    static func defaultConsole(in ports: [InputPort]) -> UInt8? {
        let consoles = ["ps5", "ps4", "playstation", "xbox", "switch", "console"]
        return ports.first { port in consoles.contains { port.name.lowercased().contains($0) } }?.code
    }

    /// Saved names over the defaults; ports the user named that aren't defaults are kept.
    static func ports(defaults: [InputPort], names: [String: String]) -> [InputPort] {
        var ports = defaults.map { port in
            InputPort(code: port.code, name: names[String(port.code)].flatMap(nonEmpty) ?? port.name)
        }
        let extra = names.compactMap { key, value -> InputPort? in
            guard let code = UInt8(key), !ports.contains(where: { $0.code == code }), let name = nonEmpty(value) else { return nil }
            return InputPort(code: code, name: name)
        }
        ports += extra.sorted { $0.code < $1.code }
        return ports
    }

    private static func nonEmpty(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
