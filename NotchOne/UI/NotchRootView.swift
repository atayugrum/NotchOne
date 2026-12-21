import SwiftUI

struct NotchRootView: View {
    let model: NotchViewModel

    @AppStorage(SettingsKey.notchStyle) private var style = SettingsDefault.notchStyle
    @AppStorage(SettingsKey.glassStrength) private var glassStrength = SettingsDefault.glassStrength
    @AppStorage(SettingsKey.albumTint) private var albumTint = SettingsDefault.albumTint
    @AppStorage(SettingsKey.tintMode) private var tintMode = SettingsDefault.tintMode
    @AppStorage(SettingsKey.tintColor) private var tintColor = SettingsDefault.tintColor
    private enum NotchRadius {
        /// Flares only on a notch drawn where there's no hardware one; over the real notch
        /// they'd show screen black beside it.
        static let drawnTop: CGFloat = 6
        static let closedBottom: CGFloat = 10
        /// An event under the notch: rounder, like a card.
        static let droppedBottom: CGFloat = Radius.m
        static let openTop: CGFloat = 19
        static let openBottom: CGFloat = Radius.xl
    }

    var body: some View {
        let isOpen = model.isOpen
        let isPill = model.outline == .pill
        let ears = isOpen ? nil : model.activity.ears
        let drop = ears == nil ? 0 : model.activity.earDrop
        let notch = model.notchSize
        let topRadius = isPill ? 0 : (isOpen ? NotchRadius.openTop : (model.hasHardwareNotch ? 0 : NotchRadius.drawnTop))
        let bottomRadius = isPill
            ? (isOpen ? Radius.xl : min(notch.height / 2 + drop, Radius.l))
            : (isOpen ? NotchRadius.openBottom : (drop > 0 ? NotchRadius.droppedBottom : NotchRadius.closedBottom))
        let shape = NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius, isPill: isPill)
        let topGap = isPill ? NotchLayout.pillGap : 0

        let size: CGSize = isOpen
            ? CGSize(
                width: max(model.openSize.width, notch.width + topRadius * 2),
                height: model.openSize.height - topGap
            )
            : ClosedNotchLogic.closedSize(
                notch: notch, hasHardwareNotch: model.hasHardwareNotch, isPill: isPill, drop: drop
            ).widened(by: topRadius * 2)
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
            } else if let ears {
                EarsView(content: ears, activity: model.activity, notchHeight: notch.height)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .transition(.opacity.animation(Motion.quick))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { model.clickClosed() }
        // Files dropped outside the drop zones go to the shelf.
        .dropDestination(for: URL.self) { urls, _ in
            model.activity.shelf.add(urls)
            model.show(.shelf)
            model.dragChanged([])
            return !urls.isEmpty
        }
        // A small bump while the cursor is on the closed notch, but not one resting inside the
        // hardware notch: the bump would push screen black out past it.
        .scaleEffect(!isOpen && model.isHovering && !(model.hasHardwareNotch && !isPill && drop == 0)
                     ? CGSize(width: 1.04, height: 1.1) : CGSize(width: 1, height: 1), anchor: .top)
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

private extension CGSize {
    func widened(by amount: CGFloat) -> CGSize { CGSize(width: width + amount, height: height) }
}
