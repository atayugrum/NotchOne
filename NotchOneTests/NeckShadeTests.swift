import CoreGraphics
import Testing
@testable import NotchOne

struct NeckShadeTests {
    let width: CGFloat = 700, notchWidth: CGFloat = 185, notchHeight: CGFloat = 32

    private func alpha(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
        NeckShade.alpha(x: x, y: y, width: width, notchWidth: notchWidth, notchHeight: notchHeight)
    }

    @Test func fullyBlackAroundAndUnderTheNotch() {
        #expect(alpha(350, 0) == 1)
        #expect(alpha(350, 31) == 1)
        // Right at the notch's sides too, so its outline never shows.
        #expect(alpha(258, 10) == 1)
        #expect(alpha(442, 30) == 1)
    }

    @Test func fadesToNothingSidewaysAndDown() {
        #expect(alpha(1, 5) < 0.01)
        #expect(alpha(699, 5) < 0.01)
        #expect(alpha(350, notchHeight + NeckShade.reachDown) == 0)
        // Long to the sides, short downward.
        #expect(alpha(160, 10) > alpha(350, notchHeight + 16))
    }

    @Test func neverStepsUpMovingAway() {
        var last: CGFloat = 1
        for x in stride(from: 257, through: 0, by: -1) {
            let a = alpha(CGFloat(x), 12)
            #expect(a <= last + 1e-9)
            last = a
        }
    }

    @Test func imageCoversThePanelWidth() throws {
        let image = try #require(NeckShade.image(width: width, notchWidth: notchWidth, notchHeight: notchHeight))
        #expect(image.width == 700)
        #expect(image.height == Int(notchHeight + NeckShade.reachDown))
    }
}
