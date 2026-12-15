import Foundation
import Testing
@testable import NotchOne

struct NotchTintTests {
    @Test func hexReadsAndWritesTheSameColour() throws {
        let colour = try #require(NotchTint.parse("#FF8000"))
        #expect(abs(colour.red - 1) < 0.001)
        #expect(abs(colour.green - 128.0 / 255) < 0.001)
        #expect(colour.blue == 0)
        #expect(NotchTint.hex(colour) == "#FF8000")
        // Lower case and no # are fine too.
        #expect(NotchTint.parse("ff8000") == colour)
    }

    @Test func badHexIsIgnored() {
        #expect(NotchTint.parse("") == nil)
        #expect(NotchTint.parse("#12345") == nil)
        #expect(NotchTint.parse("#GGGGGG") == nil)
    }

    @Test func everyPresetIsAValidColour() {
        #expect(NotchTint.presets.count >= 8)
        for preset in NotchTint.presets {
            #expect(NotchTint.parse(preset) != nil, "\(preset)")
        }
        #expect(Set(NotchTint.presets).count == NotchTint.presets.count)
    }

    @Test func hueSliderRoundTrips() {
        for hue in stride(from: 0.0, to: 1.0, by: 0.1) {
            let colour = NotchTint.colour(hue: hue)
            #expect(abs(NotchTint.hue(of: colour) - hue) < 0.01, "\(hue)")
        }
    }

    @Test func perTabKeepsEachTabsColour() {
        #expect(NotchTint.single(mode: .byTab, hex: "#FF8000") == nil)
    }

    @Test func oneColourIsUsedForEveryTab() {
        #expect(NotchTint.single(mode: .single, hex: "#FF8000") == NotchTint.parse("#FF8000"))
        // A broken saved value falls back to each tab's own colour.
        #expect(NotchTint.single(mode: .single, hex: "nope") == nil)
    }

    @Test func defaultsKeepTodaysLook() {
        #expect(SettingsDefault.tintMode == .byTab)
        #expect(NotchTint.parse(SettingsDefault.tintColor) != nil)
    }
}
