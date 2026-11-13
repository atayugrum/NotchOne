import Foundation
import Testing
@testable import NotchOne

struct DDCPacketTests {
    @Test func setVCPMatchesTheSpec() {
        // Set brightness to 50: 84 03 10 00 32, checksum over 6E 51 + body.
        let body: [UInt8] = [0x84, 0x03, 0x10, 0x00, 0x32]
        let checksum = body.reduce(UInt8(0x6E ^ 0x51), ^)
        #expect(DDCPacket.setVCP(0x10, value: 50) == body + [checksum])
    }

    @Test func getVCPMatchesTheSpec() {
        let body: [UInt8] = [0x82, 0x01, 0x62]
        #expect(DDCPacket.getVCP(0x62) == body + [body.reduce(UInt8(0x6E ^ 0x51), ^)])
    }

    @Test func parsesAValidReply() {
        #expect(DDCPacket.parseReply(reply(code: 0x12, max: 100, current: 75), code: 0x12) == VCPValue(current: 75, maximum: 100))
    }

    @Test func parsesSixteenBitValues() {
        #expect(DDCPacket.parseReply(reply(code: 0x10, max: 0x0190, current: 0x0102), code: 0x10) == VCPValue(current: 0x0102, maximum: 0x0190))
    }

    @Test func rejectsABadChecksum() {
        var bytes = reply(code: 0x10, max: 100, current: 100)
        bytes[10] ^= 0xFF
        #expect(DDCPacket.parseReply(bytes, code: 0x10) == nil)
    }

    @Test func rejectsAnUnsupportedCode() {
        #expect(DDCPacket.parseReply(reply(code: 0x8D, max: 2, current: 1, result: 0x01), code: 0x8D) == nil)
    }

    @Test func rejectsAReplyForAnotherCode() {
        #expect(DDCPacket.parseReply(reply(code: 0x10, max: 100, current: 100), code: 0x12) == nil)
    }

    @Test func rejectsAShortReply() {
        #expect(DDCPacket.parseReply([0x6E, 0x88], code: 0x10) == nil)
    }

    @Test func levelIsAFraction() {
        #expect(VCPValue(current: 25, maximum: 100).level == 0.25)
        #expect(VCPValue(current: 5, maximum: 0).level == nil)
        #expect(VCPValue(current: 120, maximum: 100).level == 1)
    }

    private func reply(code: UInt8, max: UInt16, current: UInt16, result: UInt8 = 0) -> [UInt8] {
        let body: [UInt8] = [0x6E, 0x88, 0x02, result, code, 0x00,
                             UInt8(max >> 8), UInt8(max & 0xFF), UInt8(current >> 8), UInt8(current & 0xFF)]
        return body + [body.reduce(0x50, ^)]
    }
}

struct WriteCoalescerTests {
    @Test func keepsOnlyTheNewestValuePerCode() {
        var coalescer = WriteCoalescer()
        coalescer.submit(0x10, value: 40)
        coalescer.submit(0x10, value: 45)
        coalescer.submit(0x10, value: 50)
        let batch = coalescer.take()
        #expect(batch.map(\.code) == [0x10])
        #expect(batch.map(\.value) == [50])
        #expect(!coalescer.hasPending)
    }

    @Test func skipsAValueTheMonitorAlreadyHas() {
        var coalescer = WriteCoalescer()
        coalescer.remember(0x10, value: 70)
        coalescer.submit(0x10, value: 70)
        #expect(coalescer.take().isEmpty)
    }

    @Test func skipsRewritingTheLastWrittenValue() {
        var coalescer = WriteCoalescer()
        coalescer.submit(0x62, value: 30)
        _ = coalescer.take()
        coalescer.submit(0x62, value: 30)
        #expect(coalescer.take().isEmpty)
    }

    @Test func writesSeveralCodesInAStableOrder() {
        var coalescer = WriteCoalescer()
        coalescer.submit(0x62, value: 10)
        coalescer.submit(0x10, value: 20)
        #expect(coalescer.take().map(\.code) == [0x10, 0x62])
    }

    @Test func spacesWritesOut() {
        #expect(WriteCoalescer.delay(sinceLastWrite: nil, interval: 0.12) == 0)
        #expect(abs(WriteCoalescer.delay(sinceLastWrite: 0.02, interval: 0.12) - 0.10) < 0.0001)
        #expect(WriteCoalescer.delay(sinceLastWrite: 1, interval: 0.12) == 0)
    }
}

struct GammaMathTests {
    @Test func fullLevelLeavesThePictureAlone() {
        #expect(GammaMath.factor(for: 1) == 1)
    }

    @Test func zeroNeverGoesBlack() {
        #expect(GammaMath.factor(for: 0) == GammaMath.floor)
        #expect(GammaMath.factor(for: -3) == GammaMath.floor)
    }

    @Test func badInputKeepsFullBrightness() {
        #expect(GammaMath.factor(for: .nan) == 1)
    }

    @Test func scalesEveryEntry() {
        #expect(GammaMath.scaled([0, 0.5, 1], by: 0.5) == [0, 0.25, 0.5])
    }
}

struct InputLogicTests {
    @Test func inputIsTheLowByte() {
        #expect(InputLogic.input(from: 0x0012) == 0x12)
        #expect(InputLogic.input(from: 0x0111) == 0x11)
    }

    @Test func lenovoPortsAreNamedForThisSetup() {
        let ports = InputLogic.defaultPorts(vendor: 12462, model: 26577)
        #expect(ports.map(\.name) == ["PS5", "Mac", "PC"])
        #expect(ports.map(\.code) == [0x11, 0x12, 0x0F])
        #expect(InputLogic.defaultConsole(in: ports) == 0x11)
    }

    @Test func otherMonitorsGetGenericNamesAndNoConsole() {
        let ports = InputLogic.defaultPorts(vendor: 1, model: 2)
        #expect(ports.map(\.name) == ["HDMI 1", "HDMI 2", "DisplayPort"])
        #expect(InputLogic.defaultConsole(in: ports) == nil)
    }

    @Test func savedNamesWinAndBlankOnesAreIgnored() {
        let ports = InputLogic.ports(
            defaults: InputLogic.defaultPorts(vendor: 1, model: 2),
            names: ["17": "Xbox", "18": "  ", "27": "USB-C"]
        )
        #expect(ports.map(\.name) == ["Xbox", "HDMI 2", "DisplayPort", "USB-C"])
        #expect(InputLogic.defaultConsole(in: ports) == 0x11)
    }
}

struct ConnectionGuardTests {
    @Test func theLastActiveDisplayStaysConnected() {
        #expect(!ConnectionGuard.canDisconnect(2, active: [2]))
    }

    @Test func oneOfSeveralCanBeDisconnected() {
        #expect(ConnectionGuard.canDisconnect(2, active: [2, 3]))
    }

    @Test func aDisplayThatIsntActiveCantBeDisconnected() {
        #expect(!ConnectionGuard.canDisconnect(4, active: [2, 3]))
    }
}

struct DisplayStoreTests {
    private func makeStore() -> DisplayStore {
        let name = "DisplayStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return DisplayStore(defaults: defaults)
    }

    @Test func remembersAndForgetsDisconnectedDisplays() {
        let store = makeStore()
        let lenovo = DisconnectedDisplay(uuid: "A", id: 2, name: "27U-10", vendor: 12462, model: 26577, forConsole: true)
        store.addDisconnected(lenovo)
        #expect(store.disconnected == [lenovo])
        store.removeDisconnected("A")
        #expect(store.disconnected.isEmpty)
    }

    @Test func keepsPortNamesAndInputsPerDisplay() {
        let store = makeStore()
        store.setPortName("PS5", code: 0x11, uuid: "A")
        store.setMacInput(0x12, uuid: "A")
        store.setConsoleInput(0x11, uuid: "A")
        #expect(store.portNames("A") == ["17": "PS5"])
        #expect(store.portNames("B").isEmpty)
        #expect(store.macInput("A") == 0x12)
        #expect(store.consoleInput("A") == 0x11)
        #expect(store.macInput("B") == nil)
    }
}

struct ShortcutLogicTests {
    @Test func actionsRoundTripThroughTheirKeys() {
        for action in [DisplayAction.consoleToggle, .connectionToggle, .input(0x11)] {
            #expect(DisplayAction(key: action.key) == action)
        }
        #expect(DisplayAction(key: "input-x") == nil)
        #expect(DisplayAction(key: "bogus") == nil)
    }

    @Test func needsControlOptionOrCommandUnlessItsAnFKey() {
        #expect(ShortcutLogic.hotKey(keyCode: 35, modifiers: 0, characters: "p") == nil)
        #expect(ShortcutLogic.hotKey(keyCode: 35, modifiers: 512, characters: "p") == nil)   // ⇧ only
        #expect(ShortcutLogic.hotKey(keyCode: 35, modifiers: 4096 | 2048, characters: "p")?.display == "⌃⌥P")
        #expect(ShortcutLogic.hotKey(keyCode: 111, modifiers: 0, characters: nil)?.display == "F12")
    }

    @Test func consoleToggleDefaultsToControlOptionP() {
        #expect(ShortcutLogic.resolve(.consoleToggle, saved: [:])?.display == "⌃⌥P")
        #expect(ShortcutLogic.resolve(.connectionToggle, saved: [:]) == nil)
    }

    @Test func aClearedShortcutStaysCleared() {
        let saved = ShortcutLogic.decode(["console": ShortcutLogic.encode(nil)])
        #expect(ShortcutLogic.resolve(.consoleToggle, saved: saved) == nil)
    }

    @Test func aSavedShortcutRoundTrips() {
        let key = HotKey(keyCode: 18, modifiers: 4096 | 2048, display: "⌃⌥1")
        let saved = ShortcutLogic.decode(["input-17": ShortcutLogic.encode(key)])
        #expect(ShortcutLogic.resolve(.input(0x11), saved: saved) == key)
    }
}

struct InputSymbolTests {
    @Test func symbolsFollowTheNamesYouGive() {
        #expect(InputPortLabel.symbol(for: "PS5") == "gamecontroller.fill")
        #expect(InputPortLabel.symbol(for: "PC") == "desktopcomputer")
        #expect(InputPortLabel.symbol(for: "Mac") == "laptopcomputer")
        #expect(InputPortLabel.symbol(for: "HDMI 1") == "rectangle.on.rectangle")
    }
}
