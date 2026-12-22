import ApplicationServices
import CoreBluetooth
import Foundation

/// Permissions macOS asks for the first time a feature touches them. NotchOne never touches
/// them in the background until you've pressed that permission's button (in the tour or in
/// Settings → Privacy), so nothing asks on launch. Location and Camera already ask only from
/// their own buttons, and the Focus moon only once you turn it on.
enum PermissionKind: String, CaseIterable, Sendable {
    /// Volume and brightness keys, translating the selection.
    case accessibility
    /// Headphone and other Bluetooth device alerts.
    case bluetooth
    /// Reading and controlling Music and Spotify.
    case automation
    /// Watching Desktop and Downloads for new screenshots and downloads.
    case folders
    /// System Audio Recording: the sound bars follow what the Mac plays.
    case systemAudio
}

enum PermissionGate {
    static let key = "permissionsRequested"

    static func requested(_ defaults: UserDefaults = .standard) -> Set<PermissionKind> {
        Set((defaults.string(forKey: key) ?? "").split(separator: ",").compactMap { PermissionKind(rawValue: String($0)) })
    }

    /// You pressed the button: the feature may now use it, which is when macOS asks.
    static func markRequested(_ kind: PermissionKind, _ defaults: UserDefaults = .standard) {
        var kinds = requested(defaults)
        guard kinds.insert(kind).inserted else { return }
        if defaults == .standard { SystemPromptWatcher.expectPrompt() }
        defaults.set(kinds.map(\.rawValue).sorted().joined(separator: ","), forKey: key)
    }

    /// The feature may use the permission: you asked for it, or macOS already allows it
    /// (checked without showing a prompt).
    static func allows(_ kind: PermissionKind, _ defaults: UserDefaults = .standard) -> Bool {
        requested(defaults).contains(kind) || isGranted(kind)
    }

    /// Whether macOS already allows it, without asking. Folders and system audio can't be
    /// checked without touching them, so they count as granted only once requested.
    static func isGranted(_ kind: PermissionKind) -> Bool {
        switch kind {
        case .accessibility: AccessibilityAccess.isAllowed
        case .bluetooth: CBManager.authorization == .allowedAlways
        case .automation: AutomationCheck.shared.granted()
        // Neither can be checked without touching them.
        case .folders, .systemAudio: false
        }
    }

    /// Asks macOS whether NotchOne may send Apple Events to the app. With `ask`, macOS shows
    /// its prompt if needed; the app has to be running for that.
    nonisolated static func automationStatus(for bundleID: String, ask: Bool) -> OSStatus {
        var target = AEAddressDesc()
        let id = Array(bundleID.utf8)
        guard AECreateDesc(typeApplicationBundleID, id, id.count, &target) == noErr else { return OSStatus(procNotFound) }
        defer { AEDisposeDesc(&target) }
        return AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, ask)
    }
}

/// Automation can't be checked on the main thread: `AEDeterminePermissionToAutomateTarget`
/// waits on macOS (appleeventsd/TCC) and can hang for good, freezing the notch. The check
/// runs on a background queue; callers get the last answer and a fresh check is started.
final class AutomationCheck: @unchecked Sendable {
    static let shared = AutomationCheck()

    /// What macOS says about NotchOne controlling Music and Spotify.
    enum State: String, Sendable {
        case granted, denied, notAsked
        /// Neither player is running, so macOS can't be asked; nothing known yet either.
        case unknown
    }

    /// The last answer macOS gave, kept: with both players quit there's nothing to ask.
    static let lastKnownKey = "automationLastKnown"

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.atayug.notchone.automation-check", qos: .utility)
    private var cached: State = State(rawValue: UserDefaults.standard.string(forKey: AutomationCheck.lastKnownKey) ?? "") ?? .unknown
    private var running = false

    func granted() -> Bool { state() == .granted }

    /// The last known state; starts a fresh check in the background.
    func state() -> State {
        let (value, start) = lock.withLock { () -> (State, Bool) in
            defer { running = true }
            return (cached, !running)
        }
        if start {
            let bundleIDs = PlayerApp.scriptable.map(\.bundleID)
            queue.async { [self] in
                let answers = bundleIDs.map { PermissionGate.automationStatus(for: $0, ask: false) }
                let fresh = Self.state(from: answers)
                // Saved outside the lock: writing defaults waits for the main thread's observers,
                // and the main thread may be waiting for the lock in `state()`.
                if fresh != .unknown { UserDefaults.standard.set(fresh.rawValue, forKey: Self.lastKnownKey) }
                lock.withLock {
                    if fresh != .unknown { cached = fresh }
                    running = false
                }
            }
        }
        return value
    }

    /// One answer for both players: allowed for either is enough; a player that isn't
    /// running (procNotFound) says nothing.
    static func state(from answers: [OSStatus]) -> State {
        if answers.contains(noErr) { return .granted }
        if answers.contains(OSStatus(errAEEventNotPermitted)) { return .denied }
        if answers.contains(OSStatus(errAEEventWouldRequireUserConsent)) { return .notAsked }
        return .unknown
    }
}
