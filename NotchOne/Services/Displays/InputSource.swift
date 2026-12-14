import Foundation

/// A monitor input (VCP 0x60 value) and what's plugged into it.
struct InputPort: Identifiable, Equatable, Sendable {
    let code: UInt8
    var name: String

    var id: UInt8 { code }
}

/// Which inputs a monitor has, what they're called, and which ones the Mac and the
/// quick switch use. Pure; stored per display UUID by `DisplayStore`.
enum InputLogic {
    /// MCCS input source values.
    static let displayPort1: UInt8 = 0x0F
    static let hdmi1: UInt8 = 0x11
    static let hdmi2: UInt8 = 0x12

    /// Most monitors have these; the list when a monitor doesn't say what it has.
    static let commonInputs: [UInt8] = [hdmi1, hdmi2, displayPort1]

    /// Many monitors put flags in the high byte of 0x60; the input is the low byte.
    static func input(from value: UInt16) -> UInt8 {
        UInt8(value & 0xFF)
    }

    /// The input codes in a capabilities string: the values of `60(…)` inside `vcp(…)`,
    /// in the monitor's order, without repeats.
    static func inputs(fromCapabilities text: String) -> [UInt8] {
        let chars = Array(text.lowercased())
        guard let vcpStart = vcpListStart(in: chars) else { return [] }
        var depth = 1
        var index = vcpStart
        var token = ""
        while index < chars.count, depth > 0 {
            let char = chars[index]
            switch char {
            case "(":
                if depth == 1, token == "60" {
                    return values(in: chars, from: index + 1)
                }
                depth += 1
                token = ""
            case ")":
                depth -= 1
                token = ""
            case " ", "\t", "\n", "\r":
                token = ""
            default:
                token.append(char)
            }
            index += 1
        }
        return []
    }

    /// Just after `vcp(`; `vcpname(` doesn't count.
    private static func vcpListStart(in chars: [Character]) -> Int? {
        let needle = Array("vcp(")
        guard chars.count >= needle.count else { return nil }
        for start in 0...(chars.count - needle.count) where Array(chars[start..<(start + needle.count)]) == needle {
            let previous = start > 0 ? chars[start - 1] : "("
            if previous == "(" || previous == ")" || previous == " " { return start + needle.count }
        }
        return nil
    }

    /// Hex bytes up to the closing parenthesis, spaced or packed ("0F1112").
    private static func values(in chars: [Character], from start: Int) -> [UInt8] {
        guard let end = chars[start...].firstIndex(of: ")") else { return [] }
        var codes: [UInt8] = []
        for word in String(chars[start..<end]).split(whereSeparator: \.isWhitespace) {
            let hex = Array(word)
            guard hex.count.isMultiple(of: 2) else { continue }
            for pair in stride(from: 0, to: hex.count, by: 2) {
                // 00 and FF aren't inputs (some monitors list them anyway).
                if let code = UInt8(String(hex[pair..<(pair + 2)]), radix: 16), code != 0x00, code != 0xFF, !codes.contains(code) {
                    codes.append(code)
                }
            }
        }
        return codes
    }

    /// The inputs the monitor reported, else the common ones; the current input is always
    /// there. Named the way the monitor's own menu would.
    static func defaultPorts(capabilities: [UInt8]?, current: UInt8?) -> [InputPort] {
        var codes = capabilities.flatMap { $0.isEmpty ? nil : $0 } ?? commonInputs
        if let current, !codes.contains(current) { codes.append(current) }
        return codes.map { InputPort(code: $0, name: InputPortLabel.code($0)) }
    }

    /// The input the quick switch goes to when none is chosen: one named after a console,
    /// else none.
    static func defaultConsole(in ports: [InputPort]) -> UInt8? {
        let consoles = ["ps5", "ps4", "playstation", "xbox", "switch", "console", "konsol"]
        return ports.first { port in consoles.contains { port.name.lowercased().contains($0) } }?.code
    }

    /// Saved names over the defaults; ports the user named that aren't defaults are kept;
    /// hidden ones are left out.
    static func ports(defaults: [InputPort], names: [String: String], hidden: Set<UInt8> = []) -> [InputPort] {
        var ports = defaults.map { port in
            InputPort(code: port.code, name: names[String(port.code)].flatMap(nonEmpty) ?? port.name)
        }
        let extra = names.compactMap { key, value -> InputPort? in
            guard let code = UInt8(key), !ports.contains(where: { $0.code == code }), let name = nonEmpty(value) else { return nil }
            return InputPort(code: code, name: name)
        }
        ports += extra.sorted { $0.code < $1.code }
        return ports.filter { !hidden.contains($0.code) }
    }

    private static func nonEmpty(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// What a monitor calls its inputs, and a symbol for what's plugged in.
enum InputPortLabel {
    /// Inputs that can be added by hand, for monitors that don't report them.
    static let standardCodes: [UInt8] = [0x11, 0x12, 0x13, 0x0F, 0x10, 0x1B, 0x03, 0x04, 0x01, 0x02]

    /// A symbol for what's plugged into an input, guessed from the name you gave it.
    static func symbol(for name: String) -> String {
        let name = name.lowercased()
        if ["ps", "xbox", "switch", "konsol", "console", "steam"].contains(where: name.contains) { return "gamecontroller.fill" }
        if ["mac", "laptop", "notebook"].contains(where: name.contains) { return "laptopcomputer" }
        if ["pc", "windows", "desktop", "bilgisayar"].contains(where: name.contains) { return "desktopcomputer" }
        if ["tv", "apple tv", "chromecast", "fire"].contains(where: name.contains) { return "appletv.fill" }
        return "rectangle.on.rectangle"
    }

    /// "HDMI 1" for input 0x11: what the monitor itself calls the port.
    static func code(_ code: UInt8) -> String {
        switch code {
        case 0x01: "VGA 1"
        case 0x02: "VGA 2"
        case 0x03: "DVI 1"
        case 0x04: "DVI 2"
        case 0x0F: "DisplayPort 1"
        case 0x10: "DisplayPort 2"
        case 0x11: "HDMI 1"
        case 0x12: "HDMI 2"
        case 0x13: "HDMI 3"
        case 0x1B: "USB-C"
        default: String(format: "Input 0x%02X", code)
        }
    }
}
