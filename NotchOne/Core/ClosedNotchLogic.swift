import CoreGraphics
import Foundation

enum ClosedNotchClick: Equatable {
    case open
    case activateNotification(LiveActivity)
}

/// Pure rules for the closed notch.
enum ClosedNotchLogic {
    /// How far the resting shape sits inside the hardware notch, in points.
    static let restInset: CGFloat = 1

    /// Size of the closed shape. It never widens: an event only adds `drop` below the notch.
    /// Over a hardware notch it sits a point inside the notch's sides, and at rest inside its
    /// bottom too, with no flares: the screen's black never matches the notch, which has no
    /// pixels, and in scaled display modes the edge falls between panel pixels, so any black
    /// outside the notch shows as a grey rim.
    static func closedSize(
        notch: CGSize,
        hasHardwareNotch: Bool,
        isPill: Bool,
        drop: CGFloat,
        swell: Swell = .none
    ) -> CGSize {
        let base: CGSize
        if hasHardwareNotch, !isPill {
            base = CGSize(
                width: max(0, notch.width - restInset * 2),
                height: drop > 0 ? notch.height + drop : max(0, notch.height - restInset)
            )
        } else {
            base = CGSize(width: notch.width, height: notch.height + max(0, drop))
        }
        // The swell is measured from the notch itself, so it shows past the hardware notch.
        let grow = swell.growth
        guard grow != .zero else { return base }
        return CGSize(
            width: max(base.width, notch.width + grow.width),
            height: max(base.height, notch.height + grow.height) + (drop > 0 ? grow.height : 0)
        )
    }

    /// The closed notch answering the pointer: a small swell while it rests there, a little
    /// less while pressed.
    enum Swell: Equatable {
        case none, resting, pressed

        var growth: CGSize {
            switch self {
            case .none: .zero
            case .resting: CGSize(width: 13, height: 4)
            case .pressed: CGSize(width: 5, height: 1.5)
            }
        }
    }

    /// The pill on a display without a notch sits inside the menu bar, `NotchLayout.pillGap`
    /// clear above and below, and a little narrower than a notch. `notch` is the menu bar's
    /// height and the drawn notch's width.
    static func pillSize(notch: CGSize) -> CGSize {
        CGSize(
            width: min(notch.width, pillWidth),
            height: max(minimumPillHeight, notch.height - NotchLayout.pillGap * 2)
        )
    }

    static let pillWidth: CGFloat = 160
    static let minimumPillHeight: CGFloat = 16

    /// How long the pointer rests on the closed notch before it swells.
    static let swellDelay: Duration = .milliseconds(150)

    /// A notification brings its app forward; any other click opens the notch.
    static func click(ears: EarContent?) -> ClosedNotchClick {
        if case .live(let item) = ears, item.source == .notification, item.appPID != nil {
            return .activateNotification(item)
        }
        return .open
    }
}
