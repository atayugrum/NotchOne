import CoreGraphics

/// Software brightness for displays without DDC: scales the display's gamma table.
/// macOS resets the tables on any display change, and when NotchOne quits or crashes,
/// so nothing is left dimmed behind.
@MainActor
enum GammaDimmer {
    private struct Table {
        var red: [CGGammaValue]
        var green: [CGGammaValue]
        var blue: [CGGammaValue]
    }

    /// The display's own tables, read once before NotchOne first changes them.
    private static var originals: [CGDirectDisplayID: Table] = [:]

    static func apply(_ level: Float, to display: CGDirectDisplayID) {
        guard let original = original(of: display) else { return }
        let factor = GammaMath.factor(for: level)
        let red = GammaMath.scaled(original.red, by: factor)
        let green = GammaMath.scaled(original.green, by: factor)
        let blue = GammaMath.scaled(original.blue, by: factor)
        CGSetDisplayTransferByTable(display, UInt32(red.count), red, green, blue)
    }

    /// Puts every display back on its ColorSync profile and forgets the saved tables, so
    /// the next `apply` starts from a clean profile (after a display change or wake, when
    /// macOS may or may not have reset them itself).
    static func resetAll() {
        CGDisplayRestoreColorSyncSettings()
        originals.removeAll()
    }

    private static func original(of display: CGDirectDisplayID) -> Table? {
        if let table = originals[display] { return table }
        let capacity = CGDisplayGammaTableCapacity(display)
        guard capacity > 0 else { return nil }
        var table = Table(
            red: .init(repeating: 0, count: Int(capacity)),
            green: .init(repeating: 0, count: Int(capacity)),
            blue: .init(repeating: 0, count: Int(capacity))
        )
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &table.red, &table.green, &table.blue, &count) == .success,
              count > 0 else { return nil }
        table.red.removeSubrange(Int(count)...)
        table.green.removeSubrange(Int(count)...)
        table.blue.removeSubrange(Int(count)...)
        originals[display] = table
        return table
    }
}

enum GammaMath {
    /// Never fully black: at 0 the screen keeps a sliver of light, so it can't look off.
    static let floor: Float = 0.12

    static func factor(for level: Float) -> Float {
        let clamped = min(1, max(0, level.isFinite ? level : 1))
        return floor + (1 - floor) * clamped
    }

    static func scaled(_ table: [CGGammaValue], by factor: Float) -> [CGGammaValue] {
        table.map { $0 * factor }
    }
}
