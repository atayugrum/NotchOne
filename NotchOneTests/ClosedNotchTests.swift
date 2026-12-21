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
