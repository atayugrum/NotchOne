import Foundation
import Testing
@testable import NotchOne

struct CalendarLogicTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func event(_ title: String, from start: Double, to end: Double, allDay: Bool = false) -> (title: String, start: Date, end: Date, allDay: Bool) {
        (title, now.addingTimeInterval(start * 60), now.addingTimeInterval(end * 60), allDay)
    }

    @Test func anEventOnNowComesFirst() {
        let next = CalendarLogic.next([event("Later", from: 30, to: 60), event("Now", from: -10, to: 20)], now: now)
        #expect(next?.title == "Now")
    }

    @Test func finishedAllDayAndFarEventsAreLeftOut() {
        let events = [
            event("Done", from: -60, to: -5),
            event("Holiday", from: -600, to: 900, allDay: true),
            event("Tomorrow", from: 13 * 60, to: 14 * 60),
        ]
        #expect(CalendarLogic.next(events, now: now) == nil)
    }
}
