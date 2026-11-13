import CoreGraphics
import Testing
@testable import NotchOne

struct NotchScreensTests {
    @Test func theBuiltInNotchIsPrimaryElseTheMainDisplay() {
        #expect(NotchScreensLogic.primary(displays: [1, 2], notched: 2) == 2)
        #expect(NotchScreensLogic.primary(displays: [1, 2], notched: nil) == 1)
        // The lid is closed: the notched display isn't in the list.
        #expect(NotchScreensLogic.primary(displays: [1, 2], notched: 3) == 1)
        #expect(NotchScreensLogic.primary(displays: [], notched: nil) == nil)
    }

    @Test func mainIsTheDefault() {
        #expect(NotchDisplays.fallback == .main)
        #expect(NotchDisplays(rawValue: "all") == .all)
    }
}
