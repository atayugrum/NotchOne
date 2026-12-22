import AppKit

/// Where the notch shows when there's more than one display.
enum NotchDisplays: String, CaseIterable, Identifiable, Sendable {
    /// One notch: on the built-in notch, else on the main display.
    case main
    /// A notch of its own on every display.
    case all
    /// One notch that moves to the display the pointer is on.
    case pointer

    static let key = "notchDisplays"
    static let fallback = NotchDisplays.main

    var id: String { rawValue }

    var title: String {
        switch self {
        case .main: String(localized: "Main display")
        case .all: String(localized: "Every display")
        case .pointer: String(localized: "Follows the pointer")
        }
    }

    static var current: NotchDisplays {
        UserDefaults.standard.string(forKey: key).flatMap(NotchDisplays.init(rawValue:)) ?? fallback
    }
}

/// Pure rules for which notch windows should exist, so they can be tested.
enum NotchScreensLogic {
    /// The display whose notch runs the app-wide parts (tour, menu bar and camera watchers):
    /// the built-in notch, else the main display.
    static func primary(displays: [CGDirectDisplayID], notched: CGDirectDisplayID?) -> CGDirectDisplayID? {
        notched.flatMap { displays.contains($0) ? $0 : nil } ?? displays.first
    }
}

/// Creates and removes the notch windows: one, one per display, or one that follows the
/// pointer (Settings → General → Show the notch on).
@MainActor
final class NotchScreens {
    private let activity: ActivityState
    private var controllers: [String: NotchWindowController] = [:]
    private var mode = NotchDisplays.current
    /// Displays and primary the `.all` windows were made for; a change remakes them.
    private var layout: [CGDirectDisplayID] = []
    private var observers: [NSObjectProtocol] = []
    private var pointerTimer: Timer?
    /// Display the `.pointer` notch is on.
    private var pointerDisplay: CGDirectDisplayID?

    init(activity: ActivityState) {
        self.activity = activity
    }

    func start() {
        activity.showsClosedNotch = { [weak self] display in
            self?.controllers.values.contains {
                $0.showsClosedNotch && (display == nil || $0.displayID == display)
            } ?? false
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconcile() }
        })
        observers.append(center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NotchDisplays.current != self.mode else { return }
                // After the Settings click that changed it has finished: that click's window
                // is about to go.
                DispatchQueue.main.async { self.switchMode() }
            }
        })
        reconcile()
    }

    private func switchMode() {
        guard NotchDisplays.current != mode else { return }
        removeAll()
        mode = NotchDisplays.current
        reconcile()
        // The choice was made in Settings, which went with the old windows; in the tour, the
        // new notch picks the tour up where it was instead.
        if activity.tourInProgress == nil { active?.openSettings(.displays) }
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        removeAll()
    }

    /// The notch a shortcut or Settings link goes to: the one on the pointer's display,
    /// else the primary one.
    var active: NotchWindowController? {
        let pointer = Self.displayUnderPointer()
        return controllers.values.first { $0.displayID == pointer && $0.isOnScreen }
            ?? controllers.values.first(where: \.isPrimary)
            ?? controllers.values.first
    }

    // MARK: - Private

    private func reconcile() {
        switch mode {
        case .main:
            if controllers["main"] == nil {
                add("main", NotchWindowController(activity: activity, isPrimary: true))
            }
        case .pointer:
            if controllers["pointer"] == nil {
                pointerDisplay = Self.displayUnderPointer()
                add("pointer", NotchWindowController(activity: activity, isPrimary: true) { [weak self] in
                    Self.screen(self?.pointerDisplay) ?? NSScreen.main ?? NSScreen.screens.first
                })
                startFollowingPointer()
            }
        case .all:
            let displays = NSScreen.screens.compactMap(\.displayID)
            let notched = NSScreen.screens.first(where: \.hasHardwareNotch)?.displayID
            guard let primary = NotchScreensLogic.primary(displays: displays, notched: notched) else {
                removeAll()
                return
            }
            // Primary first, so a change of primary also remakes the windows.
            let wanted = [primary] + displays.filter { $0 != primary }
            guard wanted != layout else { return }
            if layout.first != primary { removeAll() }
            // Only the displays that came or went change; the others (and an open notch
            // on them) are left alone.
            for display in layout where !wanted.contains(display) {
                controllers.removeValue(forKey: "display-\(display)")?.stop()
            }
            for display in wanted where controllers["display-\(display)"] == nil {
                add("display-\(display)", NotchWindowController(activity: activity, isPrimary: display == primary) {
                    Self.screen(display)
                })
            }
            layout = wanted
        }
    }

    private func add(_ key: String, _ controller: NotchWindowController) {
        controllers[key] = controller
        controller.start()
    }

    private func removeAll() {
        pointerTimer?.invalidate()
        pointerTimer = nil
        controllers.values.forEach { $0.stop() }
        controllers.removeAll()
        layout = []
    }

    /// Moves the `.pointer` notch when the pointer goes to another display, but never
    /// while it's open (the pointer is in it then, or on its way out of it), nor while Pasha
    /// is floating up into it.
    private func startFollowingPointer() {
        pointerTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let controller = self.controllers["pointer"], !controller.isOpen,
                      !self.activity.petIsArriving,
                      let display = Self.displayUnderPointer(), display != self.pointerDisplay
                else { return }
                self.pointerDisplay = display
                controller.rebuild()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    private static func displayUnderPointer() -> CGDirectDisplayID? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(location, $0.frame, false) }?.displayID
    }

    private static func screen(_ display: CGDirectDisplayID?) -> NSScreen? {
        guard let display else { return nil }
        return NSScreen.screens.first { $0.displayID == display }
    }
}
