import ColorSync
import CoreGraphics
import Darwin

/// Takes an external display out of the macOS layout (and puts it back) without
/// unplugging it, the way BetterDisplay and LightsOut do.
///
/// Why `SLSConfigureDisplayEnabled`: it's the WindowServer (SkyLight) call that macOS
/// itself uses to switch a display off in a display configuration. `CGSConfigureDisplayEnabled`
/// in CoreGraphics is the older name of the same thing and only forwards to SkyLight, so
/// SkyLight is tried first and CoreGraphics is the fallback for systems that lack it.
/// Both run inside a public `CGBeginDisplayConfiguration` transaction, so macOS moves the
/// windows off the display and rearranges the others just as for a real unplug.
enum DisplayConnection {
    private typealias Configure = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> CGError

    private struct Symbols: @unchecked Sendable {
        let configure: Configure
    }

    private static let symbols: Symbols? = {
        let candidates = [
            ("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", "SLSConfigureDisplayEnabled"),
            ("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", "CGSConfigureDisplayEnabled"),
        ]
        for (path, name) in candidates {
            if let handle = dlopen(path, RTLD_LAZY), let symbol = dlsym(handle, name) {
                return Symbols(configure: unsafeBitCast(symbol, to: Configure.self))
            }
        }
        return nil
    }()

    static var isAvailable: Bool { symbols != nil }

    /// `.forSession`: stays until logout, also if NotchOne crashes. NotchOne puts every
    /// display it took out back when it quits, and on its next launch after a crash.
    @discardableResult
    static func setEnabled(_ enabled: Bool, display: CGDirectDisplayID) -> Bool {
        guard let symbols else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        guard symbols.configure(config, display, enabled) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }

    /// The display for a saved UUID, also while it's out of the layout (if still plugged in).
    static func displayID(forUUID uuid: String) -> CGDirectDisplayID? {
        guard let cfUUID = CFUUIDCreateFromString(nil, uuid as CFString) else { return nil }
        let id = CGDisplayGetDisplayIDFromUUID(cfUUID)
        return id == kCGNullDirectDisplay ? nil : id
    }

    static func activeDisplays() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }
}

enum ConnectionGuard {
    /// Never take out the last display that's showing anything.
    static func canDisconnect(_ display: CGDirectDisplayID, active: [CGDirectDisplayID]) -> Bool {
        active.contains(display) && active.count > 1
    }
}
