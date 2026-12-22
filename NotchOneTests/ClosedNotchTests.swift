import Foundation
import Testing
@testable import NotchOne

struct EarIslandTests {
    @Test func airPodsShowEachPart() throws {
        let devices = [DeviceBattery(name: "AirPods Pro", symbol: "airpodspro", levels: [.left: 80, .right: 78, .case: 100])]
        let content = EarContent.peek(.bluetooth(symbol: "airpodspro", connected: true, battery: 78, name: "AirPods Pro"))
        let island = try #require(EarIsland.make(for: content, devices: devices))
        #expect(island.title == "AirPods Pro")
        #expect(island.gauges.map(\.value) == [80, 78, 100])
    }

    @Test func aDeviceWithoutLevelsStillShows() throws {
        let content = EarContent.peek(.bluetooth(symbol: "headphones", connected: true, battery: nil, name: "Headset"))
        let island = try #require(EarIsland.make(for: content, devices: []))
        #expect(island.gauges.isEmpty)
        #expect(island.detail != nil)
    }

    @Test func aDisconnectShowsNoLevels() throws {
        let devices = [DeviceBattery(name: "Headset", symbol: "headphones", levels: [.single: 50])]
        let content = EarContent.peek(.bluetooth(symbol: "headphones", connected: false, battery: nil, name: "Headset"))
        #expect(try #require(EarIsland.make(for: content, devices: devices)).gauges.isEmpty)
    }

    @Test func levelsAreNotIslands() {
        #expect(EarIsland.make(for: .peek(.volume(level: 0.5, muted: false)), devices: []) == nil)
        #expect(EarIsland.make(for: nil, devices: []) == nil)
    }

    @Test func everyEventOpensDownward() {
        #expect(EarLayout.drop(for: .peek(.lowBattery(percent: 9))) == EarLayout.islandDrop)
        #expect(EarLayout.drop(for: .peek(.volume(level: 0.5, muted: false))) == EarLayout.levelDrop)
        #expect(EarLayout.drop(for: nil) == 0)
    }

    @Test func gaugesGetARowOfTheirOwn() {
        let devices = [DeviceBattery(name: "AirPods Pro", symbol: "airpodspro", levels: [.left: 80, .right: 78, .case: 100])]
        let content = EarContent.peek(.bluetooth(symbol: "airpodspro", connected: true, battery: 78, name: "AirPods Pro"))
        #expect(EarLayout.drop(for: content, devices: devices) == EarLayout.islandGaugesDrop)
    }
}

struct ClosedNotchLogicTests {
    @Test func aNotificationBringsItsAppForward() {
        let item = LiveActivity(id: "n", source: .notification, title: "Ada", status: .info, startedAt: .now, appPID: 42)
        #expect(ClosedNotchLogic.click(ears: .live(item)) == .activateNotification(item))
    }

    @Test func everythingElseOpensTheNotch() {
        #expect(ClosedNotchLogic.click(ears: nil) == .open)
        let orphan = LiveActivity(id: "n", source: .notification, title: "Ada", status: .info, startedAt: .now)
        #expect(ClosedNotchLogic.click(ears: .live(orphan)) == .open)
        #expect(ClosedNotchLogic.click(ears: .peek(.focus(on: true))) == .open)
    }
}

struct ClosedNotchSizeTests {
    private let notch = CGSize(width: 179, height: 32)

    @Test func atRestItSitsInsideTheHardwareNotch() {
        let size = ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: false, drop: 0)
        #expect(size == CGSize(width: 177, height: 31))
    }

    @Test func anEventOnlyAddsHeight() {
        let size = ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: false, drop: 40)
        #expect(size.width < notch.width)
        #expect(size.height == notch.height + 40)
    }

    @Test func pillsAndDrawnNotchesKeepTheNotchSize() {
        #expect(ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: true, drop: 0) == notch)
        #expect(ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: false, isPill: false, drop: 0) == notch)
        #expect(ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: false, isPill: false, drop: 20).width == notch.width)
        #expect(ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: false, isPill: true, drop: 20) == CGSize(width: 179, height: 52))
    }

    @Test func thePillFitsInsideTheMenuBar() {
        let menuBar = CGSize(width: 190, height: 30)
        let pill = ClosedNotchLogic.pillSize(notch: menuBar)
        // Clear of the menu bar's edges: the gap above it, the same below.
        #expect(NotchLayout.pillGap + pill.height + NotchLayout.pillGap <= menuBar.height)
        #expect(pill.width < menuBar.width)
        // A very short menu bar still gets a usable pill.
        #expect(ClosedNotchLogic.pillSize(notch: CGSize(width: 190, height: 18)).height >= ClosedNotchLogic.minimumPillHeight)
    }

    @Test func restingThePointerSwellsItPastTheHardwareNotch() {
        let rest = ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: false, drop: 0)
        let swollen = ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: false, drop: 0, swell: .resting)
        let pressed = ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: false, drop: 0, swell: .pressed)
        // Visible: wider and taller than the notch itself, not just than the resting shape.
        #expect(swollen.width > notch.width && swollen.height > notch.height)
        // A press gives a little: smaller than the swell, still past the notch.
        #expect(pressed.width < swollen.width && pressed.width > notch.width)
        #expect(rest.width < notch.width)
        // With an event showing, the swell adds to it rather than cutting it short.
        let event = ClosedNotchLogic.closedSize(notch: notch, hasHardwareNotch: true, isPill: false, drop: 40, swell: .resting)
        #expect(event.height > notch.height + 40)
    }

    @Test func itOpensAfterTheSwellHasShown() {
        #expect(SettingsDefault.openDelayMs >= 400)
        #expect(ClosedNotchLogic.swellDelay / .milliseconds(1) < SettingsDefault.openDelayMs)
        // The swell, once it shows, takes clicks.
        #expect(HoverLogic.clickDwell <= ClosedNotchLogic.swellDelay)
    }

    @Test func onlyEventsShow() {
        let start = Date.now
        func item(_ status: LiveActivity.Status) -> LiveActivity {
            LiveActivity(id: "i", source: .job, title: "t", status: status, startedAt: start)
        }
        #expect(!EarLayout.isEvent(item(.running(fraction: 0.5))))
        #expect(!EarLayout.isEvent(item(.meeting(mic: true, camera: false, muted: false))))
        #expect(EarLayout.isEvent(item(.succeeded)))
        #expect(EarLayout.isEvent(item(.failed)))
        #expect(EarLayout.isEvent(item(.info)))
    }
}


@MainActor
struct SwellTests {
    private func makeModel(reduced: Bool = false) -> NotchViewModel {
        let metrics = NotchMetrics(notchRect: CGRect(x: 645, y: 924, width: 179, height: 32), hasHardwareNotch: true)
        let model = NotchViewModel(activity: ActivityState(), metrics: metrics, panelFrame: CGRect(x: 351, y: 450, width: 768, height: 506))
        model.reducesMotion = { reduced }
        return model
    }

    @Test func withReduceMotionItOnlyAnswersAPress() async throws {
        let model = makeModel(reduced: true)
        model.setHovering(true)
        try await rest()
        #expect(model.swell == .none)
        model.pressClosed(true)
        #expect(model.swell == .pressed)
        model.pressClosed(false)
        #expect(model.swell == .none)
    }

    private func rest() async throws {
        try await Task.sleep(for: ClosedNotchLogic.swellDelay + .milliseconds(150))
    }

    @Test func itSwellsAfterARestAndDropsItOnLeaving() async throws {
        let model = makeModel()
        model.setHovering(true)
        #expect(model.swell == .none)
        try await rest()
        #expect(model.swell == .resting)
        model.setHovering(false)
        #expect(model.swell == .none)
    }

    @Test func aPressGivesAndLeavingClearsIt() async throws {
        let model = makeModel()
        model.setHovering(true)
        try await rest()
        model.pressClosed(true)
        #expect(model.swell == .pressed)
        model.pressClosed(false)
        #expect(model.swell == .resting)
        model.pressClosed(true)
        model.setHovering(false)
        #expect(model.swell == .none)
        // Back on it: a fresh swell, not a stuck press.
        model.setHovering(true)
        try await rest()
        #expect(model.swell == .resting)
    }

    @Test func openingClearsItAndNothingSwellsWhileOpen() async throws {
        let model = makeModel()
        model.setHovering(true)
        try await rest()
        model.pressClosed(true)
        model.open()
        #expect(model.swell == .none)
        model.pressClosed(true)
        #expect(model.swell == .none)
        model.setHovering(false)
        model.setHovering(true)
        try await rest()
        #expect(model.swell == .none)
    }

    @Test func closedUnderThePointerItSwellsAgain() async throws {
        let model = makeModel()
        model.open()
        model.setHovering(true)
        model.close()
        try await rest()
        #expect(model.swell == .resting)
    }

    @Test func pressedByVoiceOverItStaysOpenUntilClosed() {
        let model = makeModel()
        model.clickClosed()
        #expect(model.isOpen && !model.isPinnedOpen)   // A click has the pointer to keep it open.
        model.close()
        model.pressedByVoiceOver()
        #expect(model.isOpen && model.isPinnedOpen)
        model.close()
        #expect(!model.isOpen && !model.isPinnedOpen)
    }
}
