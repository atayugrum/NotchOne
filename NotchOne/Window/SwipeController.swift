import AppKit
import SwiftUI

/// What a two-finger swipe on the notch does.
enum SwipeAction: Equatable, Sendable {
    case previousTab
    case nextTab
    case previousTrack
    case nextTrack
    case open
    /// Let the view handle it (horizontal lists in Shelf and Clipboard scroll).
    case none
}

/// Pure swipe rules, so they can be tested.
enum SwipeLogic {
    /// Points of finger travel before a swipe counts.
    static let threshold: CGFloat = 36

    enum Direction: Equatable, Sendable {
        case left, right, up, down
    }

    /// Direction the fingers moved, regardless of the "natural scrolling" setting.
    static func direction(dx: CGFloat, dy: CGFloat, inverted: Bool) -> Direction? {
        // Natural scrolling (inverted) reports deltas that follow the fingers.
        let fingerX = inverted ? dx : -dx
        let fingerY = inverted ? dy : -dy
        if abs(fingerX) >= threshold, abs(fingerX) > abs(fingerY) * 1.5 {
            return fingerX > 0 ? .right : .left
        }
        if abs(fingerY) >= threshold, abs(fingerY) > abs(fingerX) * 1.5 {
            return fingerY > 0 ? .down : .up
        }
        return nil
    }

    /// - Parameters:
    ///   - inHeader: the swipe started on the tab bar row.
    ///   - hasMusic: something is playing or paused, so a closed notch can skip tracks.
    static func action(direction: Direction, isOpen: Bool, tab: NotchTab, inHeader: Bool, hasMusic: Bool = false) -> SwipeAction {
        guard isOpen else {
            switch direction {
            case .down: return .open
            case .right where hasMusic: return .previousTrack
            case .left where hasMusic: return .nextTrack
            default: return .none
            }
        }
        let horizontal: (SwipeAction, SwipeAction)
        switch (tab, inHeader) {
        case (_, true), (.home, _), (.weather, _), (.system, _), (.mirror, _), (.pasha, _):
            horizontal = (.previousTab, .nextTab)
        case (.nowPlaying, false):
            horizontal = (.previousTrack, .nextTrack)
        case (.shelf, false), (.clipboard, false), (.search, false), (.translate, false), (.notes, false), (.notifications, false), (.displays, false):
            return .none
        }
        switch direction {
        // Fingers moving right reveal what's on the left, like pages.
        case .right: return horizontal.0
        case .left: return horizontal.1
        case .up, .down: return .none
        }
    }

    /// Tabs with nothing of their own to scroll, where a mouse wheel turns the page.
    static let wheelPagedTabs: Set<NotchTab> = [.home, .nowPlaying, .weather, .system, .mirror, .displays, .pasha]

    /// A mouse wheel turn on the open notch: down for the next page, up for the previous.
    /// Over the page dots it always turns the page; elsewhere only on tabs that don't
    /// scroll themselves. Trackpads (with a phase) swipe instead.
    static func wheelPage(tab: NotchTab, isOpen: Bool, hasPhase: Bool, dy: CGFloat, inverted: Bool, overBar: Bool) -> SwipeAction? {
        guard isOpen, !hasPhase, dy != 0, overBar || wheelPagedTabs.contains(tab) else { return nil }
        // Natural scrolling flips the reported delta; undo it to get the wheel's own turn.
        let wheelDown = inverted ? dy > 0 : dy < 0
        return wheelDown ? .nextTab : .previousTab
    }

    /// Wheel notches closer together than this turn one page, not several.
    static let wheelPageInterval: TimeInterval = 0.35

    /// A mouse wheel only turns up and down, so over a sideways list it has to scroll
    /// sideways. Trackpads report a phase and can already move in both directions.
    static func wheelScrollsSideways(tab: NotchTab, isOpen: Bool, hasPhase: Bool, dx: CGFloat, dy: CGFloat) -> Bool {
        guard isOpen, !hasPhase, dx == 0, dy != 0 else { return false }
        return tab == .clipboard || tab == .shelf
    }

    /// The same scroll event with its vertical movement moved to the horizontal axis.
    static func sideways(_ event: CGEvent) -> CGEvent? {
        guard let copy = event.copy() else { return nil }
        let integers: [(CGEventField, CGEventField)] = [
            (.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2),
            (.scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2),
        ]
        for (vertical, horizontal) in integers {
            copy.setIntegerValueField(horizontal, value: event.getIntegerValueField(vertical))
            copy.setIntegerValueField(vertical, value: 0)
        }
        copy.setDoubleValueField(
            .scrollWheelEventFixedPtDeltaAxis2,
            value: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        )
        copy.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 0)
        return copy
    }

    static func neighbour(of tab: NotchTab, in tabs: [NotchTab], forward: Bool) -> NotchTab? {
        guard let index = tabs.firstIndex(of: tab) else { return tabs.first }
        let next = index + (forward ? 1 : -1)
        return tabs.indices.contains(next) ? tabs[next] : nil
    }
}

/// Watches trackpad scroll gestures over the notch window and turns them into swipes:
/// switch tabs, skip tracks, or open the closed notch with a swipe down.
@MainActor
final class SwipeController {
    private let model: NotchViewModel
    /// The notch panel and the drop catcher over the closed notch.
    private let windows: () -> [NSWindow]
    /// Screen y below which the open notch's page dots row is.
    private let barTop: () -> CGFloat
    private var lastWheelPage: Date?
    private var monitor: Any?
    private var accumulated = CGSize.zero
    private var startedInHeader = false
    private var fired = false

    init(
        model: NotchViewModel,
        windows: @escaping () -> [NSWindow],
        barTop: @escaping () -> CGFloat = { -.greatestFiniteMagnitude }
    ) {
        self.model = model
        self.windows = windows
        self.barTop = barTop
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            // Local monitors run on the main thread; NSEvent can't be returned across isolation.
            nonisolated(unsafe) var result: NSEvent? = event
            MainActor.assumeIsolated {
                guard let self else { return }
                result = self.handle(event) || self.wheelPage(event) ? nil : self.sidewaysWheel(event) ?? event
            }
            return result
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// A mouse wheel turn that turns the page; true when it did (or was swallowed as part
    /// of a turn that just did).
    private func wheelPage(_ event: NSEvent) -> Bool {
        guard let window = event.window, windows().contains(where: { $0 === window }),
              model.settingsPage == nil, model.tourStep == nil, !model.showsCompact,
              model.pashaRun?.isRunning != true,
              // The Displays tab's settings scroll.
              !(model.selectedTab == .displays && model.isEditingDisplays),
              !event.hasPreciseScrollingDeltas,
              let action = SwipeLogic.wheelPage(
                  tab: model.selectedTab,
                  isOpen: model.isOpen,
                  hasPhase: !event.phase.isEmpty || !event.momentumPhase.isEmpty,
                  dy: event.scrollingDeltaY,
                  inverted: event.isDirectionInvertedFromDevice,
                  overBar: NSEvent.mouseLocation.y <= barTop()
              )
        else { return false }
        if let last = lastWheelPage, Date().timeIntervalSince(last) < SwipeLogic.wheelPageInterval { return true }
        lastWheelPage = Date()
        perform(action)
        return true
    }

    /// A mouse wheel event turned sideways, when it's over a sideways list.
    private func sidewaysWheel(_ event: NSEvent) -> NSEvent? {
        guard let window = event.window, windows().contains(where: { $0 === window }),
              model.settingsPage == nil,
              SwipeLogic.wheelScrollsSideways(
                  tab: model.selectedTab,
                  isOpen: model.isOpen,
                  hasPhase: !event.phase.isEmpty || !event.momentumPhase.isEmpty,
                  dx: event.scrollingDeltaX,
                  dy: event.scrollingDeltaY
              )
        else { return nil }
        return event.cgEvent.flatMap(SwipeLogic.sideways).flatMap(NSEvent.init(cgEvent:))
    }

    /// Returns true when the event was used as a swipe and shouldn't scroll anything.
    private func handle(_ event: NSEvent) -> Bool {
        guard let window = event.window, windows().contains(where: { $0 === window }),
              UserDefaults.standard.bool(forKey: SettingsKey.gesturesEnabled, default: SettingsDefault.gesturesEnabled),
              event.hasPreciseScrollingDeltas,
              event.momentumPhase.isEmpty,
              // Settings scrolls; its swipes aren't tab switches.
              model.settingsPage == nil,
              // A finger on the trackpad in the middle of a run doesn't end it.
              model.pashaRun?.isRunning != true
        else { return false }

        if event.phase.contains(.began) {
            accumulated = .zero
            fired = false
            // The page dots row: a swipe there always turns the page.
            startedInHeader = NSEvent.mouseLocation.y <= barTop()
        }
        guard !event.phase.contains(.ended), !event.phase.contains(.cancelled) else {
            accumulated = .zero
            return false
        }
        accumulated.width += event.scrollingDeltaX
        accumulated.height += event.scrollingDeltaY
        guard !fired, let direction = SwipeLogic.direction(
            dx: accumulated.width, dy: accumulated.height, inverted: event.isDirectionInvertedFromDevice
        ) else { return false }

        let action = SwipeLogic.action(
            direction: direction, isOpen: model.isOpen, tab: model.selectedTab, inHeader: startedInHeader,
            hasMusic: model.activity.nowPlaying != nil
        )
        guard action != .none else { return false }
        fired = true
        perform(action)
        return true
    }

    private func perform(_ action: SwipeAction) {
        switch action {
        case .previousTab, .nextTab:
            if let tab = SwipeLogic.neighbour(of: model.selectedTab, in: model.barTabs, forward: action == .nextTab) {
                model.selectTab(tab)
            }
        case .previousTrack:
            model.activity.player?.perform(.previous)
        case .nextTrack:
            model.activity.player?.perform(.next)
        case .open:
            model.open()
        case .none:
            break
        }
    }
}
