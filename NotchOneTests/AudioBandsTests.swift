import Foundation
import Testing
@testable import NotchOne

struct AudioBandsTests {
    private func sine(_ frequency: Double, amplitude: Float = 0.5, count: Int = AudioBands.fftSize) -> [Float] {
        (0..<count).map { amplitude * Float(sin(2 * .pi * frequency * Double($0) / 48_000)) }
    }

    @Test func aBassToneLightsTheLeftBar() {
        var bands = AudioBands()
        let levels = sine(100).withUnsafeBufferPointer { bands.add($0) }
        let result = try! #require(levels)
        #expect(result[0] == result.max())
    }

    @Test func aHighToneLightsTheRightSide() {
        var bands = AudioBands()
        let levels = sine(8000).withUnsafeBufferPointer { bands.add($0) }
        let result = try! #require(levels)
        #expect(result[4] == result.max())
    }

    @Test func silenceStaysDown() {
        var bands = AudioBands()
        let levels = [Float](repeating: 0, count: AudioBands.fftSize).withUnsafeBufferPointer { bands.add($0) }
        #expect(levels?.max() == 0)
    }

    @Test func barsRiseFastAndFallSlowly() {
        let up = AudioBands.smooth([0], toward: [1])[0]
        let down = AudioBands.smooth([1], toward: [0])[0]
        #expect(up > 0.5)
        #expect(down > 0.5)
    }
}
