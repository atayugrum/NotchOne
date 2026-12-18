import SwiftUI

struct NotchRootView: View {
    let model: NotchViewModel

    @AppStorage(SettingsKey.notchStyle) private var style = SettingsDefault.notchStyle
    @AppStorage(SettingsKey.glassStrength) private var glassStrength = SettingsDefault.glassStrength
    @AppStorage(SettingsKey.albumTint) private var albumTint = SettingsDefault.albumTint
    @AppStorage(SettingsKey.tintMode) private var tintMode = SettingsDefault.tintMode
    @AppStorage(SettingsKey.tintColor) private var tintColor = SettingsDefault.tintColor

    private enum NotchRadius {
        static let closedTop: CGFloat = 6
        static let closedBottom: CGFloat = 10
        static let openTop: CGFloat = 19
        static let openBottom: CGFloat = Radius.xl
    }

    var body: some View {
        let isOpen = model.isOpen
        let isPill = model.outline == .pill
        let ears = isOpen ? nil : model.activity.ears
        let earWidth = isOpen ? 0 : model.activity.earWidth
        let notch = model.notchSize
        let topRadius = isPill ? 0 : (isOpen ? NotchRadius.openTop : NotchRadius.closedTop)
        let bottomRadius = isPill
            ? (isOpen ? Radius.xl : notch.height / 2)
            : (isOpen ? NotchRadius.openBottom : NotchRadius.closedBottom)
        let shape = NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius, isPill: isPill)
        let topGap = isPill ? NotchLayout.pillGap : 0

        let size: CGSize = isOpen
            ? CGSize(
                width: max(model.openSize.width, notch.width + topRadius * 2),
                height: model.openSize.height - topGap
            )
            : CGSize(
                width: notch.width + earWidth * 2 + topRadius * 2,
                height: notch.height + (earWidth > 0 ? model.activity.earDrop : 0)
            )
        let usesGlass = isOpen && style == .glass

        ZStack(alignment: .top) {
            // Closed: a plain black shape that blends with the hardware notch. No blur
            // while closed, so the closed notch costs nothing to draw.
            shape.fill(.black).opacity(usesGlass ? 0 : 1)

            if isOpen {
                GlassPanel(
                    shape: shape,
                    style: style,
                    strength: glassStrength,
                    neckHeight: isPill ? 0 : notch.height,
                    neckWidth: isPill ? 0 : notch.width,
                    accent: accent
                )
                .transition(.opacity)

                // Pasha's tab opens onto his garden.
                if model.selectedTab == .pasha, model.settingsPage == nil, !model.showsCompact, model.tourStep == nil {
                    PashaGarden(activity: model.activity)
                        .transition(.opacity.animation(.easeOut(duration: 0.25)))
                }

                OpenNotchContent(model: model, accent: accent)
                    .padding(.top, NotchLayout.contentTopInset(outline: model.outline, notchHeight: notch.height))
                    .padding(.horizontal, topRadius + 18)
                    .padding(.bottom, Space.l)
                    .transition(
                        .opacity
                            .combined(with: .scale(scale: 0.92, anchor: .top))
                            .animation(.easeOut(duration: 0.18))
                    )
            } else if let ears, earWidth > 0 {
                EarsView(content: ears, activity: model.activity, notchSize: notch, earWidth: earWidth)
                    .padding(.horizontal, topRadius)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)).animation(Motion.quick))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .contentShape(shape)
        .gesture(SpatialTapGesture().onEnded { tap in
            model.clickClosed(on: ClosedNotchLogic.side(x: tap.location.x, width: size.width, notchWidth: notch.width))
        })
        // Files dropped outside the drop zones go to the shelf.
        .dropDestination(for: URL.self) { urls, _ in
            model.activity.shelf.add(urls)
            model.show(.shelf)
            model.dragChanged([])
            return !urls.isEmpty
        }
        // A small bump while the cursor is on the closed notch.
        .scaleEffect(!isOpen && model.isHovering ? CGSize(width: 1.04, height: 1.1) : CGSize(width: 1, height: 1), anchor: .top)
        .shadow(color: .black.opacity(isOpen ? 0.45 : 0), radius: 14, y: 6)
        .padding(.top, topGap)
        .offset(x: model.horizontalOffset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    /// The open tab's colour (the album's on Now Playing) washed over the glass, so each
    /// tab has its own feel, or the one colour chosen in Settings for every tab. Settings
    /// and compact keep the album colour, the chosen colour or graphite. Glass style only.
    private var accent: Color? {
        guard style == .glass else { return nil }
        let album = albumTint && model.activity.nowPlaying != nil ? model.activity.accent?.color : nil
        let chosen = NotchTint.single(mode: tintMode, hex: tintColor)?.color
        return NotchTint.glassColour(
            chosen: chosen,
            album: album,
            tab: model.selectedTab.tint,
            showsTab: model.isOpen && !model.showsCompact,
            isNowPlaying: model.selectedTab == .nowPlaying,
            isPicking: model.settingsPage != nil || model.tourStep != nil,
            albumTint: albumTint,
            graphite: AccentColor.graphite.color
        )
    }
}
