import AppKit

/// Where the notch is on a screen, in AppKit screen coordinates (origin bottom-left).
struct NotchMetrics: Equatable, Sendable {
    let notchRect: CGRect
    let hasHardwareNotch: Bool
}

/// Sizes used for the open state and the window that hosts it.
enum NotchLayout {
    /// Default open size (Settings → Appearance → Size: Regular).
    static let openSize = PanelSize.regular.openSize
    /// The window is sized for the largest open size (Settings), so switching tabs
    /// or changing the size needs no rebuild.
    static let maxOpenSize = CGSize(width: PanelSize.large.openSize.width, height: 420)

    /// An open size for larger text: both ways, so every tab holds what it did.
    static func scaled(_ size: CGSize, by factor: CGFloat) -> CGSize {
        CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
    }

    /// Compact mode: one row, no tab bar.
    static let compactSize = CGSize(width: 460, height: 112)

    /// Settings: a list of pages on the left, the page on the right.
    static func settingsSize(base: CGSize) -> CGSize {
        CGSize(width: max(base.width, 680), height: maxOpenSize.height)
    }

    /// The tour: the tab bar it points at, and room for a step's text and buttons.
    static func tourSize(base: CGSize) -> CGSize {
        // Tall enough for a settings group under a step's text (the setup steps).
        CGSize(width: max(base.width, 640), height: 470)
    }

    /// Extra height every tab gets over the chosen size: room for Home's quick actions,
    /// Search's results and System's gauges, so all tabs open at one fixed size.
    static let tabsExtraHeight: CGFloat = 80

    /// The open size of every tab: one fixed size per Settings → Size, so the notch
    /// doesn't change shape from page to page.
    static func size(for tab: NotchTab, base: CGSize) -> CGSize {
        CGSize(width: base.width, height: base.height + tabsExtraHeight)
    }
    /// Gap between the screen's top edge and a pill.
    static let pillGap: CGFloat = 3
    /// Space above the header: a plain margin on a pill, or below the black neck on a notch.
    static let pillTopInset = Space.m
    static let neckGap: CGFloat = 14

    /// Open sizes are measured for the pill. A notch spends its top on the black neck,
    /// so it grows by the difference: both outlines get the same content area, and
    /// tabs lay out the same way on either.
    static func openSize(_ size: CGSize, outline: NotchOutline, notchHeight: CGFloat) -> CGSize {
        guard outline == .notch else { return size }
        let extra = max(0, contentTopInset(outline: .notch, notchHeight: notchHeight) - pillGap - pillTopInset)
        return CGSize(width: size.width, height: size.height + extra)
    }

    /// Distance from the top of the shape to the header.
    static func contentTopInset(outline: NotchOutline, notchHeight: CGFloat) -> CGFloat {
        outline == .pill ? pillTopInset : notchHeight + neckGap
    }

    /// Room around the open shape so its shadow is not clipped by the window.
    static let shadowPadding: CGFloat = 24
    /// How far the open spring (`Motion.open`, bounce 0.4) overshoots its size, as a fraction:
    /// about 9.5%, with a little to spare.
    static let bounceRoom: CGFloat = 0.11
    /// Size used to draw a notch on displays that have none.
    static let fallbackNotchWidth: CGFloat = 190
    static let fallbackNotchHeight: CGFloat = 24
}

/// Pure geometry math. Kept free of `NSScreen` so it can be unit tested.
enum ScreenGeometry {

    /// - Parameters:
    ///   - screenFrame: `NSScreen.frame`.
    ///   - safeTopInset: `NSScreen.safeAreaInsets.top` (0 when there is no notch).
    ///   - leftAuxWidth: width of `NSScreen.auxiliaryTopLeftArea`, if any.
    ///   - rightAuxWidth: width of `NSScreen.auxiliaryTopRightArea`, if any.
    ///   - menuBarHeight: height of the menu bar, used for the fallback notch.
    static func metrics(
        screenFrame: CGRect,
        safeTopInset: CGFloat,
        leftAuxWidth: CGFloat?,
        rightAuxWidth: CGFloat?,
        menuBarHeight: CGFloat
    ) -> NotchMetrics {
        if safeTopInset > 0, let left = leftAuxWidth, let right = rightAuxWidth {
            let width = screenFrame.width - left - right
            if width > 0 {
                let rect = CGRect(
                    x: screenFrame.minX + left,
                    y: screenFrame.maxY - safeTopInset,
                    width: width,
                    height: safeTopInset
                )
                return NotchMetrics(notchRect: rect, hasHardwareNotch: true)
            }
        }

        let height = menuBarHeight > 0 ? menuBarHeight : NotchLayout.fallbackNotchHeight
        let width = NotchLayout.fallbackNotchWidth
        let rect = CGRect(
            x: screenFrame.midX - width / 2,
            y: screenFrame.maxY - height,
            width: width,
            height: height
        )
        return NotchMetrics(notchRect: rect, hasHardwareNotch: false)
    }

    /// Window frame: centered on the notch, top edge on the screen's top edge,
    /// big enough for the open state plus shadow padding, clamped inside the screen.
    static func panelFrame(notchRect: CGRect, screenFrame: CGRect, textScale: CGFloat = 1) -> CGRect {
        let largest = NotchLayout.scaled(NotchLayout.maxOpenSize, by: textScale)
        let padding = NotchLayout.shadowPadding
        let contentWidth = max(largest.width, notchRect.width)
        // Room for the open spring's overshoot too, so its bounce isn't cut flat at the edge.
        let bounce = NotchLayout.bounceRoom
        let width = min(contentWidth * (1 + bounce) + padding * 2, screenFrame.width)
        // Tall enough for the largest size on either outline.
        let tallest = NotchLayout.openSize(largest, outline: .notch, notchHeight: notchRect.height)
        let height = tallest.height * (1 + bounce) + padding

        var x = notchRect.midX - width / 2
        x = min(max(x, screenFrame.minX), screenFrame.maxX - width)

        return CGRect(x: x, y: screenFrame.maxY - height, width: width, height: height)
    }

    /// Area that counts as "on the notch" for hover purposes.
    /// Extends above the screen top so a cursor pinned to the top edge still counts.
    /// `earDrop` lengthens the closed area when an event shows under the notch.
    static func hoverRect(
        notchRect: CGRect,
        isOpen: Bool,
        panelFrame: CGRect,
        earDrop: CGFloat = 0,
        openSize: CGSize = NotchLayout.openSize
    ) -> CGRect {
        if isOpen {
            let openWidth = max(openSize.width, notchRect.width)
            return CGRect(
                x: notchRect.midX - openWidth / 2,
                y: panelFrame.maxY - openSize.height,
                width: openWidth,
                height: openSize.height + 4
            )
        }
        let margin: CGFloat = 12
        return CGRect(
            x: notchRect.minX - margin,
            y: notchRect.minY - 6 - earDrop,
            width: notchRect.width + margin * 2,
            height: notchRect.height + 6 + 4 + earDrop
        )
    }
}

extension NSScreen {
    var notchMetrics: NotchMetrics {
        let notched = hasHardwareNotch
        return ScreenGeometry.metrics(
            screenFrame: frame,
            safeTopInset: notched ? safeAreaInsets.top : 0,
            leftAuxWidth: notched ? auxiliaryTopLeftArea?.width : nil,
            rightAuxWidth: notched ? auxiliaryTopRightArea?.width : nil,
            menuBarHeight: frame.maxY - visibleFrame.maxY
        )
    }

    var hasHardwareNotch: Bool { safeAreaInsets.top > 0 && !Self.ignoresNotch }

    #if DEBUG
    /// `-debugNoNotch YES` treats every display as one without a notch (pill screenshots
    /// on a MacBook).
    private static var ignoresNotch: Bool { UserDefaults.standard.bool(forKey: "debugNoNotch") }
    #else
    private static let ignoresNotch = false
    #endif
}
