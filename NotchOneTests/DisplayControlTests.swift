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

    @Test func capabilitiesRequestMatchesTheSpec() {
        let body: [UInt8] = [0x83, 0xF3, 0x01, 0x20]
        #expect(DDCPacket.capabilitiesRequest(offset: 0x0120) == body + [body.reduce(UInt8(0x6E ^ 0x51), ^)])
    }

    @Test func parsesACapabilitiesFragment() {
        let data = Array("(vcp(10".utf8)
        var reply: [UInt8] = [0x6E, 0x80 | UInt8(3 + data.count), 0xE3, 0x00, 0x20] + data
        reply.append(reply.reduce(0x50, ^))
        reply += [UInt8](repeating: 0, count: DDCPacket.capabilitiesReplyLength - reply.count)
        #expect(DDCPacket.parseCapabilitiesReply(reply, offset: 0x20) == data)
        // Wrong offset or a broken checksum: no fragment.
        #expect(DDCPacket.parseCapabilitiesReply(reply, offset: 0) == nil)
        var broken = reply
        broken[5] ^= 0xFF
        #expect(DDCPacket.parseCapabilitiesReply(broken, offset: 0x20) == nil)
    }

    @Test func anEmptyFragmentEndsTheCapabilities() {
        var reply: [UInt8] = [0x6E, 0x83, 0xE3, 0x00, 0x40]
        reply.append(reply.reduce(0x50, ^))
        reply += [UInt8](repeating: 0, count: DDCPacket.capabilitiesReplyLength - reply.count)
        #expect(DDCPacket.parseCapabilitiesReply(reply, offset: 0x40) == [])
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

    static let dell = "(prot(monitor)type(LCD)model(U2720Q)cmds(01 02 03 07 0C E3 F3)vcp(02 04 05 08 10 12 14(01 04 05 06 08 09 0B 0C) 16 18 1A 52 60( 0F 11 12 1B) AA(01 02 04) AC AE B2 B6 C6 C8 C9 D6(01 04 05) DC(00 03 05) DF E0 E1 E2(00 1D 02 04 0E 12 14 23 24 27) F0(0C) F1 F2 FD)mswhql(1)asset_eep(40)mccs_ver(2.1))"
    static let lg = "(prot(monitor)type(LCD)model(27GL850)cmds(01 02 03 0C E3 F3)vcp(02 04 05 08 10 12 14(05 06 08 0B) 16 18 1A 52 60(11 12 0F 10) AC AE B2 B6 C0 C6 C8 C9 D6(01 04) DF 62 8D)mccs_ver(2.1)mswhql(1))"

    @Test func readsTheInputsFromCapabilities() {
        #expect(InputLogic.inputs(fromCapabilities: Self.dell) == [0x0F, 0x11, 0x12, 0x1B])
        #expect(InputLogic.inputs(fromCapabilities: Self.lg) == [0x11, 0x12, 0x0F, 0x10])
    }

    @Test func readsPackedAndLowercaseCapabilities() {
        #expect(InputLogic.inputs(fromCapabilities: "(vcp(10 12 60(0f1112) 62))") == [0x0F, 0x11, 0x12])
        #expect(InputLogic.inputs(fromCapabilities: "(VCP(10 60(11 11 12)))") == [0x11, 0x12])
        // The Lenovo 27U-10 lists FF; it isn't an input.
        #expect(InputLogic.inputs(fromCapabilities: "(vcp(60(11 12 0F FF 31)))") == [0x11, 0x12, 0x0F, 0x31])
    }

    @Test func ignoresSixtyOutsideTheVCPList() {
        // 60 inside another code's values, or in vcpname, isn't the input list.
        #expect(InputLogic.inputs(fromCapabilities: "(vcpname(60(Input))vcp(10 14(60 61) 62))").isEmpty)
        #expect(InputLogic.inputs(fromCapabilities: "").isEmpty)
        #expect(InputLogic.inputs(fromCapabilities: "(vcp(10 60(").isEmpty)
    }

    @Test func portsComeFromCapabilitiesWithTheMonitorsNames() {
        let ports = InputLogic.defaultPorts(capabilities: [0x0F, 0x11, 0x1B], current: 0x11)
        #expect(ports.map(\.code) == [0x0F, 0x11, 0x1B])
        #expect(ports.map(\.name) == ["DisplayPort 1", "HDMI 1", "USB-C"])
    }

    @Test func withoutCapabilitiesTheCommonInputsAndTheCurrentOne() {
        #expect(InputLogic.defaultPorts(capabilities: nil, current: nil).map(\.code) == [0x11, 0x12, 0x0F])
        #expect(InputLogic.defaultPorts(capabilities: [], current: 0x1B).map(\.code) == [0x11, 0x12, 0x0F, 0x1B])
        #expect(InputLogic.defaultPorts(capabilities: nil, current: 0x12).map(\.code) == [0x11, 0x12, 0x0F])
    }

    @Test func noMonitorGetsAConsoleByDefault() {
        let ports = InputLogic.defaultPorts(capabilities: [0x11, 0x12, 0x0F], current: nil)
        #expect(InputLogic.defaultConsole(in: ports) == nil)
    }

    @Test func savedNamesWinAndBlankOnesAreIgnored() {
        let ports = InputLogic.ports(
            defaults: InputLogic.defaultPorts(capabilities: nil, current: nil),
            names: ["17": "Xbox", "18": "  ", "27": "USB-C"]
        )
        #expect(ports.map(\.name) == ["Xbox", "HDMI 2", "DisplayPort 1", "USB-C"])
        #expect(InputLogic.defaultConsole(in: ports) == 0x11)
    }

    @Test func hiddenInputsAreLeftOut() {
        let ports = InputLogic.ports(
            defaults: InputLogic.defaultPorts(capabilities: [0x0F, 0x11, 0x12], current: nil),
            names: [:],
            hidden: [0x0F]
        )
        #expect(ports.map(\.code) == [0x11, 0x12])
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

    @Test func noneIsAQuickSwitchChoiceOfItsOwn() {
        let store = makeStore()
        #expect(!store.consoleInputIsNone("A"))
        store.setConsoleInput(nil, uuid: "A")
        #expect(store.consoleInputIsNone("A"))
        #expect(store.consoleInput("A") == nil)
        store.setConsoleInput(0x11, uuid: "A")
        #expect(!store.consoleInputIsNone("A"))
        #expect(store.consoleInput("A") == 0x11)
    }

    @Test func keepsCapabilitiesAndHiddenInputsPerDisplay() {
        let store = makeStore()
        #expect(store.capabilityInputs("A") == nil)
        store.setCapabilityInputs([0x0F, 0x11], uuid: "A")
        #expect(store.capabilityInputs("A") == [0x0F, 0x11])
        store.setHidden(true, code: 0x0F, uuid: "A")
        #expect(store.hiddenInputs("A") == [0x0F])
        store.setHidden(false, code: 0x0F, uuid: "A")
        #expect(store.hiddenInputs("A").isEmpty)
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

    @Test func theQuickSwitchShortcutWaitsForAnInput() {
        #expect(ShortcutLogic.registered(.consoleToggle, saved: [:], hasQuickSwitch: false) == nil)
        #expect(ShortcutLogic.registered(.consoleToggle, saved: [:], hasQuickSwitch: true)?.display == "⌃⌥P")
        let key = HotKey(keyCode: 18, modifiers: 4096 | 2048, display: "⌃⌥1")
        let saved = ShortcutLogic.decode(["input-17": ShortcutLogic.encode(key)])
        #expect(ShortcutLogic.registered(.input(0x11), saved: saved, hasQuickSwitch: false) == key)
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

@MainActor
struct MonitorLevelTests {
    @Test func aMonitorsLevelShowsUnderTheClosedNotch() {
        let activity = ActivityState()
        activity.showsClosedNotch = { $0 == nil || $0 == 7 }
        MonitorHUD.show(.brightness, level: 0.5, on: 7, activity: activity)
        #expect(activity.ears == .peek(.brightness(level: 0.5)))
        // Its own notch only, not the one on another display.
        #expect(activity.ears(on: 7) == .peek(.brightness(level: 0.5)))
        #expect(activity.ears(on: 9) == nil)
        #expect(activity.earDrop(on: 9) == 0)
        // Sound isn't tied to a monitor: any closed notch shows it.
        MonitorHUD.show(.volume, level: 0.25, on: 9, activity: activity)
        #expect(activity.ears == .peek(.volume(level: 0.25, muted: false)))
        #expect(activity.ears(on: 7) == activity.ears)
        MonitorHUD.show(.muted, level: 0.25, on: 9, activity: activity)
        #expect(activity.ears == .peek(.volume(level: 0.25, muted: true)))
    }

    @Test func withoutANotchOnThatMonitorTheNotchSaysNothing() {
        let activity = ActivityState()
        activity.showsClosedNotch = { $0 == 7 }
        // No such display either, so no HUD comes up in the test.
        MonitorHUD.show(.brightness, level: 0.5, on: 0xFFFF_FFF0, activity: activity)
        #expect(activity.ears == nil)
    }
}
