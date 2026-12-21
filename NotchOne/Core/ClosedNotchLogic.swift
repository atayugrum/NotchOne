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
    static func closedSize(notch: CGSize, hasHardwareNotch: Bool, isPill: Bool, drop: CGFloat) -> CGSize {
        guard hasHardwareNotch, !isPill else {
            return CGSize(width: notch.width, height: notch.height + max(0, drop))
        }
        return CGSize(
            width: max(0, notch.width - restInset * 2),
            height: drop > 0 ? notch.height + drop : max(0, notch.height - restInset)
        )
    }

    /// A notification brings its app forward; any other click opens the notch.
    static func click(ears: EarContent?) -> ClosedNotchClick {
        if case .live(let item) = ears, item.source == .notification, item.appPID != nil {
            return .activateNotification(item)
        }
        return .open
    }
}
