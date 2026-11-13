import CoreGraphics
import Testing
@testable import NotchOne

struct WheelPageTests {
    @Test func wheelDownIsTheNextPage() {
        #expect(SwipeLogic.wheelPage(tab: .home, isOpen: true, hasPhase: false, dy: -3, inverted: false, overBar: false) == .nextTab)
        #expect(SwipeLogic.wheelPage(tab: .home, isOpen: true, hasPhase: false, dy: 3, inverted: false, overBar: false) == .previousTab)
    }

    @Test func naturalScrollingStillMeansTheWheelsOwnDirection() {
        #expect(SwipeLogic.wheelPage(tab: .home, isOpen: true, hasPhase: false, dy: 3, inverted: true, overBar: false) == .nextTab)
    }

    @Test func listsScrollUnlessThePointerIsOnTheDots() {
        #expect(SwipeLogic.wheelPage(tab: .clipboard, isOpen: true, hasPhase: false, dy: -3, inverted: false, overBar: false) == nil)
        #expect(SwipeLogic.wheelPage(tab: .clipboard, isOpen: true, hasPhase: false, dy: -3, inverted: false, overBar: true) == .nextTab)
    }

    @Test func trackpadsAndAClosedNotchAreLeftAlone() {
        #expect(SwipeLogic.wheelPage(tab: .home, isOpen: true, hasPhase: true, dy: -3, inverted: false, overBar: false) == nil)
        #expect(SwipeLogic.wheelPage(tab: .home, isOpen: false, hasPhase: false, dy: -3, inverted: false, overBar: false) == nil)
    }
}
