import EventKit
import Foundation

/// The next event, as Ada shows it.
struct UpcomingEvent: Equatable, Sendable {
    let title: String
    let start: Date
    let end: Date
}

/// Pure rules for which event is "next", so they can be tested.
enum CalendarLogic {
    /// How far ahead Ada looks.
    static let horizon: TimeInterval = 12 * 3600

    /// The event going on now, else the next to start, within the horizon. All-day events
    /// are left out: they'd always win and say little.
    static func next(_ events: [(title: String, start: Date, end: Date, allDay: Bool)], now: Date) -> UpcomingEvent? {
        events
            .filter { !$0.allDay && $0.end > now && $0.start < now.addingTimeInterval(horizon) }
            .min { $0.start < $1.start }
            .map { UpcomingEvent(title: $0.title, start: $0.start, end: $0.end) }
    }
}

/// Reads the next calendar event for Ada. Asks for access only when you press the button.
@MainActor
@Observable
final class CalendarStore {
    enum Access: Equatable { case notAsked, granted, denied }

    private(set) var access: Access
    private(set) var next: UpcomingEvent?

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var timer: Timer?

    init() {
        access = Self.currentAccess()
        // Also while not allowed: a minute later it notices access given in System Settings.
        startWatching()
    }

    func requestAccess() {
        Task {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .granted : .denied
            if granted { startWatching() }
        }
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    private func startWatching() {
        refresh()
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refresh() {
        #if DEBUG
        // Screenshots: `-debugEvent "<title>"` shows a sample event instead of the real calendar;
        // `-debugEvent ""` shows no calendar at all.
        if let title = UserDefaults.standard.string(forKey: "debugEvent") {
            if title.isEmpty {
                access = .notAsked
                next = nil
            } else {
                access = .granted
                let start = Calendar.current.date(bySetting: .minute, value: 0, of: Date().addingTimeInterval(3600)) ?? Date()
                next = UpcomingEvent(title: title, start: start, end: start.addingTimeInterval(1800))
            }
            return
        }
        #endif
        // Access can be taken away (or given) in System Settings at any time.
        let current = Self.currentAccess()
        if current != access { access = current }
        guard current == .granted else {
            next = nil
            return
        }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-6 * 3600), end: now.addingTimeInterval(CalendarLogic.horizon), calendars: nil)
        let events = store.events(matching: predicate).map {
            (title: $0.title ?? "", start: $0.startDate ?? now, end: $0.endDate ?? now, allDay: $0.isAllDay)
        }
        let found = CalendarLogic.next(events, now: now)
        if found != next { next = found }
    }
}
