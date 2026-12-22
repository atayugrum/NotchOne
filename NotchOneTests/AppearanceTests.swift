import AppKit
import Foundation
import Testing
@testable import NotchOne

struct AppearanceTests {
    @Test func defaultGlassLooksAsBefore() {
        // 0.6 is the default: about 40% dark tint and no frost.
        let look = AppearanceLogic.glass(strength: 0.6)
        #expect(abs(look.darkness - 0.42) < 0.001)
        #expect(look.frost == 0)
        #expect(look.wash == 1)
    }

    @Test func lessGlassFrostsInsteadOfDarkening() {
        let least = AppearanceLogic.glass(strength: 0)
        let some = AppearanceLogic.glass(strength: 0.3)
        // The slider's low end turns the glass into a frosted surface, not a darker glass.
        #expect(least.frost >= 0.85)
        #expect(least.frost > some.frost && some.frost > 0)
        #expect(least.darkness == AppearanceLogic.glass(strength: 0.6).darkness)
    }

    @Test func moreGlassIsClearer() {
        let most = AppearanceLogic.glass(strength: 1)
        #expect(most.frost == 0)
        #expect(most.darkness < AppearanceLogic.glass(strength: 0.6).darkness)
        #expect(most.wash < 1)
        // A chosen colour still shows clearly through the clearest glass.
        #expect(most.wash >= 0.7)
        // Still dark enough for white text.
        #expect(most.darkness >= 0.19)
    }

    @Test func glassStrengthIsClamped() {
        #expect(AppearanceLogic.glass(strength: -1) == AppearanceLogic.glass(strength: 0))
        #expect(AppearanceLogic.glass(strength: 2) == AppearanceLogic.glass(strength: 1))
    }

    @Test func realNotchIsNeverAPill() {
        #expect(AppearanceLogic.outline(setting: .pill, hasHardwareNotch: true) == .notch)
        #expect(AppearanceLogic.outline(setting: .pill, hasHardwareNotch: false) == .pill)
    }

    @Test func tabOrderIsKeptAndMissingTabsAreAppended() {
        let tabs = AppearanceLogic.tabs(order: "notes,bogus,shelf,notes", hidden: "", unavailable: [.displays, .pasha])
        #expect(tabs == [.home, .notes, .shelf, .nowPlaying, .weather, .clipboard, .search, .translate, .system, .notifications, .mirror])
    }

    @Test func hiddenTabsAreRemovedButOneAlwaysStays() {
        #expect(AppearanceLogic.tabs(order: "", hidden: "clipboard", unavailable: [.displays, .pasha]) == [.home, .nowPlaying, .weather, .shelf, .search, .translate, .system, .notes, .notifications, .mirror])
        let all = AppearanceLogic.encode(NotchTab.allCases)
        // Hiding everything keeps one tab in the bar, and Search (a button) always stays.
        #expect(AppearanceLogic.tabs(order: "shelf", hidden: all) == [.shelf, .search])
    }

    @Test func displaysTabCanBeLeftOut() {
        #expect(!AppearanceLogic.tabs(order: "", hidden: "", unavailable: [.displays]).contains(.displays))
        #expect(AppearanceLogic.tabs(order: "", hidden: "", unavailable: [.pasha]).last == .displays)
        // Pasha's tab, newest, comes last.
        #expect(AppearanceLogic.tabs(order: "", hidden: "", unavailable: []).last == .pasha)
    }

    @Test func displaysShowsWithAMonitorOrOnceTurnedOn() {
        #expect(!AppearanceLogic.showsDisplays(controlEnabled: false, hasExternalDisplay: false))
        #expect(AppearanceLogic.showsDisplays(controlEnabled: false, hasExternalDisplay: true))
        #expect(AppearanceLogic.showsDisplays(controlEnabled: true, hasExternalDisplay: false))
    }

    @Test func searchCantBeHiddenAndIsntInTheBar() {
        #expect(AppearanceLogic.tabs(order: "", hidden: "search").contains(.search))
        #expect(!NotchTab.search.inTabBar)
    }

    @Test func movingTabsSwapsNeighboursAndStopsAtTheEnds() {
        let order: [NotchTab] = [.nowPlaying, .shelf, .clipboard, .notes]
        #expect(AppearanceLogic.move(.shelf, by: -1, in: order) == [.shelf, .nowPlaying, .clipboard, .notes])
        #expect(AppearanceLogic.move(.notes, by: 1, in: order) == order)
        #expect(AppearanceLogic.move(.nowPlaying, by: -1, in: order) == order)
    }

    @Test func panelSizesGrow() {
        #expect(PanelSize.compact.openSize.width < PanelSize.regular.openSize.width)
        #expect(PanelSize.large.openSize.width == NotchLayout.maxOpenSize.width)
    }

    @Test func greyArtworkGivesGraphite() {
        #expect(AccentColor.tint(fromAverage: AccentColor(red: 0.5, green: 0.5, blue: 0.52)) == .graphite)
        #expect(AccentColor.tint(fromAverage: AccentColor(red: 0.02, green: 0.03, blue: 0.02)) == .graphite)
    }

    @Test func colourfulArtworkKeepsItsHueAndGetsVisible() {
        let tint = AccentColor.tint(fromAverage: AccentColor(red: 0.3, green: 0.05, blue: 0.05))
        #expect(tint.red > tint.green && tint.red > tint.blue)
        #expect(max(tint.red, tint.green, tint.blue) >= 0.59)
    }

    @Test func theCoversVividColourWinsOverItsDarkBackground() throws {
        let black = AccentColor(red: 0.04, green: 0.04, blue: 0.05)
        let red = AccentColor(red: 0.9, green: 0.1, blue: 0.15)
        let cover = Array(repeating: black, count: 80) + Array(repeating: red, count: 20)
        let colour = try #require(DominantColor.dominant(in: cover))
        #expect(colour.red > 0.8 && colour.green < 0.2)
    }

    @Test func theLargestHueWinsAndGreyCoversHaveNone() throws {
        let blue = AccentColor(red: 0.1, green: 0.2, blue: 0.9)
        let yellow = AccentColor(red: 0.9, green: 0.8, blue: 0.1)
        let cover = Array(repeating: blue, count: 60) + Array(repeating: yellow, count: 10)
        let colour = try #require(DominantColor.dominant(in: cover))
        #expect(colour.blue > colour.red)
        #expect(DominantColor.dominant(in: Array(repeating: AccentColor(red: 0.5, green: 0.5, blue: 0.5), count: 50)) == nil)
        #expect(DominantColor.dominant(in: []) == nil)
    }

    @Test func aTwoToneCoverGivesBothColoursBiggestFirst() {
        let blue = AccentColor(red: 0.1, green: 0.2, blue: 0.9)
        let yellow = AccentColor(red: 0.9, green: 0.8, blue: 0.1)
        let black = AccentColor(red: 0.03, green: 0.03, blue: 0.03)
        let cover = Array(repeating: blue, count: 50) + Array(repeating: yellow, count: 20) + Array(repeating: black, count: 30)
        let colours = DominantColor.palette(in: cover, limit: 4)
        #expect(colours.count == 2)
        #expect(colours.first.map { $0.blue > $0.red } == true)
        #expect(colours.last.map { $0.red > $0.blue } == true)
    }

    @Test func shadesOfOneHueAndSpecksDontCount() {
        let red = AccentColor(red: 0.9, green: 0.1, blue: 0.1)
        let darkerRed = AccentColor(red: 0.7, green: 0.12, blue: 0.08)
        let speck = AccentColor(red: 0.1, green: 0.9, blue: 0.2)
        let cover = Array(repeating: red, count: 300) + Array(repeating: darkerRed, count: 300) + [speck]
        #expect(DominantColor.palette(in: cover, limit: 4).count == 1)
        #expect(DominantColor.palette(in: Array(repeating: AccentColor(red: 0.5, green: 0.5, blue: 0.5), count: 50), limit: 4).isEmpty)
    }

    @Test func barColoursGoRoundTheWheelWithoutJumping() {
        // Hues 345°, 15°, 285°, 315°: smooth from purple through pink to orange.
        let pink = AccentColor(red: 1, green: 0, blue: 0.25)
        let orange = AccentColor(red: 1, green: 0.25, blue: 0)
        let purple = AccentColor(red: 0.75, green: 0, blue: 1)
        let magenta = AccentColor(red: 1, green: 0, blue: 0.75)
        #expect(DominantColor.inHueOrder([pink, orange, purple, magenta]) == [purple, magenta, pink, orange])
        #expect(DominantColor.inHueOrder([orange, pink]) == [orange, pink])
    }

    @Test @MainActor func soundBarsFillTheWidthAndShareTheBands() {
        #expect(AudioBarsNSView.barCount(for: 150) > 20)
        #expect(AudioBarsNSView.barCount(for: 10) == 5)
        #expect(AudioBarsNSView.barCount(for: .nan) == 5)
        #expect(AudioBarsNSView.barCount(for: .infinity) == 5)
        let bands: [Float] = [1, 0, 0, 0, 0]
        #expect(AudioBarsNSView.level(forBar: 0, of: 25, bands: bands) > 0.7)
        #expect(AudioBarsNSView.level(forBar: 24, of: 25, bands: bands) == 0)
        #expect(AudioBarsNSView.level(forBar: 3, of: 25, bands: []) == 0)
    }

    @Test @MainActor func soundBarsRunThroughThePalette() {
        let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let blue = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        let left = AudioBarsNSView.colour(at: 0, in: [red, blue]).usingColorSpace(.sRGB)
        #expect(left?.redComponent == 1 && left?.blueComponent == 0)
        // Red and blue meet in magenta, the short way round, not in a dull mix.
        let middle = AudioBarsNSView.colour(at: 0.5, in: [red, blue]).usingColorSpace(.sRGB)
        #expect(middle.map { $0.redComponent > 0.95 && $0.blueComponent > 0.95 && $0.greenComponent < 0.05 } == true)
        // Red and cyan, opposite: still a full colour, never grey.
        let cyan = NSColor(srgbRed: 0, green: 1, blue: 1, alpha: 1)
        let between = AudioBarsNSView.colour(at: 0.5, in: [red, cyan]).usingColorSpace(.sRGB)
        #expect(between.map { max($0.redComponent, $0.greenComponent, $0.blueComponent) - min($0.redComponent, $0.greenComponent, $0.blueComponent) > 0.9 } == true)
        #expect(AudioBarsNSView.colour(at: 1, in: [red, blue]).usingColorSpace(.sRGB)?.blueComponent == 1)
        // Without colours: white in sRGB, which `highlight` can read (greyscale white raised).
        let white = AudioBarsNSView.colour(at: 0.5, in: [])
        #expect(white.colorSpace == .sRGB)
        #expect(AudioBarsNSView.highlight(of: .white).alphaComponent == 1)
    }

    @Test func clickModeNeverOpensOnHover() {
        #expect(HoverLogic.decide(state: .closed, isInside: true, pending: nil, opensOnHover: false) == HoverDecision.none)
        #expect(HoverLogic.decide(state: .open, isInside: false, pending: nil, opensOnHover: false) == .scheduleClose)
    }
}

struct RemovedTabsTests {
    @Test func savedOrderWithRemovedTabsStillWorks() {
        // Saved before the Claude and Activity tabs were removed.
        let tabs = AppearanceLogic.tabs(order: "home,activity,claude,shelf", hidden: "claude")
        #expect(tabs.prefix(2) == [.home, .shelf])
        #expect(NotchTab(rawValue: "claude") == nil)
        #expect(NotchTab(rawValue: "activity") == nil)
        #expect(NotchTab(rawValue: "timer") == nil)
    }
}

struct UnavailableTabTests {
    @Test func aTabTheSystemCantRunIsNeverShown() {
        #expect(!AppearanceLogic.tabs(order: "translate,home", hidden: "", unavailable: [.translate]).contains(.translate))
        #expect(AppearanceLogic.tabs(order: "translate,home", hidden: "", unavailable: []).contains(.translate))
    }
}

struct ReadableTextTests {
    /// Colours as they come out on screen: the tabs' own and the hardest an album or the
    /// colour picker gives.
    static let washes: [AccentColor] = [
        .graphite, AccentColor(red: 1, green: 0.84, blue: 0), AccentColor(red: 0.19, green: 0.82, blue: 0.35),
        AccentColor(red: 1, green: 0.27, blue: 0.23), AccentColor(red: 0.37, green: 0.36, blue: 0.9),
        AccentColor(red: 0.39, green: 0.9, blue: 0.89), AccentColor(red: 0.9, green: 0.9, blue: 0.36),
    ]

    /// The notch's quieter text over a white desktop, at the top and the bottom of the wash.
    @Test(arguments: washes)
    func dimTextReadsOnABrightDesktop(_ accent: AccentColor) {
        for (strength, wanted) in [(0.0, 4.5), (0.3, 4.5), (0.6, 4.5), (1.0, 3.0)] {
            let look = AppearanceLogic.glass(strength: strength)
            for wash in [0.22 * look.wash, 0.44 * look.wash] {
                let shade = AppearanceLogic.shade(accent: accent, wash: wash, strength: strength)
                let background = AppearanceLogic.brightest(look, accent: accent, wash: wash, shade: shade)
                #expect(AppearanceLogic.dimContrast(on: background) >= wanted, "\(accent) at \(strength): shade \(shade)")
            }
        }
    }

    @Test func contrastIsTheUsualOne() {
        #expect(abs(AccentColor.contrast(.white(1), .white(0)) - 21) < 0.01)
        #expect(abs(AccentColor.contrast(.white(0.5), .white(0.5)) - 1) < 0.001)
    }

    @Test func aLightTabNameIsWrittenInBlack() {
        #expect(AppearanceLogic.wantsDarkText(on: AccentColor(red: 1, green: 0.84, blue: 0)))
        #expect(!AppearanceLogic.wantsDarkText(on: AccentColor(red: 0.37, green: 0.36, blue: 0.9)))
    }
}
