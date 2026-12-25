import AppKit
import Testing
@testable import NotchOne

@MainActor
struct SystemIconTests {
    private let file = URL(fileURLWithPath: "/tmp/a.txt")

    nonisolated private static func dot() -> CGImage? {
        CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }

    /// macOS 26 on an Intel Mac never answered, and everything stood still with it.
    @Test func aServiceThatDoesntAnswerHoldsNothingUp() async throws {
        let answer = DispatchSemaphore(value: 0)
        let icons = SystemIcons { _, _ in
            dispatchPrecondition(condition: .notOnQueue(.main))
            answer.wait()
            return Self.dot()
        }
        let waiting = Task { await icons.icon(for: file) }
        // The main actor gets here, and goes on, while the question is still open.
        try await Task.sleep(for: .milliseconds(50))
        #expect(icons.last(file) == nil)
        answer.signal()
        #expect(await waiting.value != nil)
        #expect(icons.last(file) != nil)
    }

    @Test func theSameIconIsAskedForOnceAtATime() async {
        let asked = DispatchQueue(label: "asked")
        nonisolated(unsafe) var count = 0
        let icons = SystemIcons { _, _ in
            asked.sync { count += 1 }
            Thread.sleep(forTimeInterval: 0.05)
            return Self.dot()
        }
        async let first = icons.icon(for: file)
        async let second = icons.icon(for: file)
        _ = await (first, second)
        #expect(asked.sync { count } == 1)
    }

    @Test func macOSDrawsAnAppsIconAtTheAskedSize() async throws {
        let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        let icon = try #require(await SystemIcons().icon(for: finder, pixels: 128))
        #expect(icon.size.width >= 128)
    }

    @Test func aboutHasItsIconInTheBundle() {
        #expect(AboutPage.appIcon != nil)
    }
}

struct SliderStepTests {
    @Test func aValueGoesToTheNearestStep() {
        #expect(SliderRow.nearest(554, step: 10, in: 0...600) == 550)
        #expect(SliderRow.nearest(598, step: 10, in: 0...600) == 600)
        #expect(SliderRow.nearest(-3, step: 10, in: 0...600) == 0)
        #expect(SliderRow.nearest(0.437, step: nil, in: 0...1) == 0.437)
    }
}
