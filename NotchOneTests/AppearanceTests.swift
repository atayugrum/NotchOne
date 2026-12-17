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
