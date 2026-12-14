import Testing
@testable import NotchOne

struct HoverLogicTests {
    @Test func enteringClosedNotchSchedulesOpen() {
        #expect(HoverLogic.decide(state: .closed, isInside: true, pending: nil) == .scheduleOpen)
    }

    @Test func openIsNotRescheduledWhileAlreadyPending() {
        #expect(HoverLogic.decide(state: .closed, isInside: true, pending: .scheduleOpen) == HoverDecision.none)
    }

    @Test func leavingBeforeOpenDelayCancelsIt() {
        #expect(HoverLogic.decide(state: .closed, isInside: false, pending: .scheduleOpen) == .cancelPending)
    }

    @Test func leavingOpenNotchSchedulesClose() {
        #expect(HoverLogic.decide(state: .open, isInside: false, pending: nil) == .scheduleClose)
    }

    @Test func comingBackCancelsClose() {
        #expect(HoverLogic.decide(state: .open, isInside: true, pending: .scheduleClose) == .cancelPending)
    }

    @Test func closedNotchWaitsBeforeTakingClicks() {
        #expect(!HoverLogic.takesClicksAtOnce(state: .closed))
        #expect(HoverLogic.takesClicksAtOnce(state: .open))
        #expect(HoverLogic.clickDwell > .zero)
    }

    @Test func earPreviewOnlyUnderAHardwareNotch() {
        #expect(HoverLogic.showsEarPreview(onEar: true, enabled: true, hasHardwareNotch: true))
        // An external display: the preview would cover the browser's tabs.
        #expect(!HoverLogic.showsEarPreview(onEar: true, enabled: true, hasHardwareNotch: false))
        #expect(!HoverLogic.showsEarPreview(onEar: true, enabled: false, hasHardwareNotch: true))
        #expect(!HoverLogic.showsEarPreview(onEar: false, enabled: true, hasHardwareNotch: true))
    }

    @Test func rightEarDoesNotPauseByDefault() {
        #expect(SettingsDefault.rightEarClick != .playPause)
        #expect(SettingsDefault.leftEarClick != .playPause)
    }

    @Test func steadyStatesDoNothing() {
        #expect(HoverLogic.decide(state: .open, isInside: true, pending: nil) == HoverDecision.none)
        #expect(HoverLogic.decide(state: .closed, isInside: false, pending: nil) == HoverDecision.none)
    }
}
