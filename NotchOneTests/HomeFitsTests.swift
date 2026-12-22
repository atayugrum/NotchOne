import AppKit
import SwiftUI
import Testing
@testable import NotchOne

/// Home has no scrolling: if it grows past its room, the page dots end up off the notch.
@MainActor
struct HomeFitsTests {
    /// Room for a tab in the open notch: the size, less the margins and the bottom bar
    /// (see NotchRootView and OpenNotchContent).
    private func room(_ size: PanelSize) -> CGFloat {
        NotchLayout.size(for: .home, base: size.openSize).height
            - NotchLayout.pillGap - NotchLayout.pillTopInset - Space.l   // shape margins
            - Space.s - 22                                                 // bottom bar
    }

    private func homeHeight(_ activity: ActivityState, width: CGFloat) -> CGFloat {
        let metrics = NotchMetrics(notchRect: CGRect(x: 865, y: 1050, width: 190, height: 30), hasHardwareNotch: false)
        let model = NotchViewModel(activity: activity, metrics: metrics, panelFrame: CGRect(x: 576, y: 600, width: 768, height: 480))
        return NSHostingView(rootView: IslandHome(model: model).frame(width: width)).fittingSize.height
    }

    @Test func homeWithASongFitsTheSmallestSize() {
        let activity = ActivityState()
        activity.battery = BatteryStatus(percent: 84, isPluggedIn: true, isCharging: true, isCharged: false)
        activity.nowPlaying = NowPlayingInfo(
            source: .spotify, title: "A song", artist: "An artist", album: "",
            duration: 200, position: 50, isPlaying: true, updatedAt: Date()
        )
        // The narrowest content: Compact on a notch (19 pt corners and 18 pt margins a side).
        let width = PanelSize.compact.openSize.width - 2 * (19 + 18)
        #expect(homeHeight(activity, width: width) <= room(.compact))

        // Larger text, in the notch that grows with it.
        TypeScale.shared.size = .large
        defer { TypeScale.shared.size = .regular }
        let factor = TextSize.large.scale
        let large = NotchLayout.scaled(NotchLayout.size(for: .home, base: PanelSize.compact.openSize), by: factor)
        let margins = NotchLayout.pillGap + NotchLayout.pillTopInset + Space.l + Space.s + 22 * factor
        #expect(homeHeight(activity, width: large.width - 2 * (19 + 18)) <= large.height - margins)
    }
}
