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
        let ears = isOpen ? nil : model.activity.ears(on: model.displayID)
        let drop = ears == nil ? 0 : model.earDrop
        let notch = model.notchSize
        let closedNotch = model.closedNotch
        let topRadius = isPill ? 0 : (isOpen ? NotchRadius.openTop : (model.hasHardwareNotch ? 0 : NotchRadius.drawnTop))
        let bottomRadius = isPill
            ? (isOpen ? Radius.xl : min(closedNotch.height / 2 + drop, Radius.l))
            : (isOpen ? NotchRadius.openBottom : (drop > 0 ? NotchRadius.droppedBottom : NotchRadius.closedBottom))
        let shape = NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius, isPill: isPill)
        let topGap = isPill ? NotchLayout.pillGap : 0

        let size: CGSize = isOpen
            ? CGSize(
                width: max(model.openSize.width, notch.width + topRadius * 2),
                height: model.openSize.height - topGap
            )
            : ClosedNotchLogic.closedSize(
                notch: closedNotch, hasHardwareNotch: model.hasHardwareNotch, isPill: isPill, drop: drop, swell: model.swell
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
                    Group {
                        if let run = model.pashaRun {
                            PashaRunScene(run: run, activity: model.activity)
                                .id(ObjectIdentifier(run))
                        } else {
                            PashaGarden(activity: model.activity)
                        }
                    }
                    .accessibilityHidden(true)
                    .transition(.opacity.animation(.easeOut(duration: 0.25)))
                }

                OpenNotchContent(model: model, accent: accent)
                    .padding(.top, NotchLayout.contentTopInset(outline: model.outline, notchHeight: notch.height))
                    .padding(.horizontal, topRadius + 18)
                    .padding(.bottom, Space.l)
                    .transition(.islandContent)

                // The way out for VoiceOver, which has no pointer to move away.
                Color.clear
                    .frame(height: notch.height)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel("Close the notch")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { model.close() }
            } else if let ears {
                EarsView(content: ears, activity: model.activity, notchHeight: closedNotch.height)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .closedNotchButton(model.pressedByVoiceOver)
                    .transition(.islandEvent)
            } else {
                // Nothing drawn: its name for VoiceOver.
                Color.clear
                    .closedNotchButton(model.pressedByVoiceOver)
                    .accessibilityLabel(Text(verbatim: "NotchOne"))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .contentShape(shape)
        // Closed: a press gives a little and a release opens it, like a button. The click is a
        // tap (a press that slides away to drag a new file out isn't one); the give rides along
        // beside it in global space, since the shape it's on changes size as it gives. Only on
        // the closed notch, so the open notch's own controls and drags are left alone.
        .onTapGesture { model.clickClosed() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { _ in model.pressClosed(true) }
                .onEnded { _ in model.pressClosed(false) },
            including: isOpen ? .subviews : .all
        )
        // Files dropped outside the drop zones go to the shelf.
        .dropDestination(for: URL.self) { urls, _ in
            model.activity.shelf.add(urls)
            model.show(.shelf)
            model.dragChanged([])
            return !urls.isEmpty
        }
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

/// How content comes and goes with the notch, like the Dynamic Island's: it arrives a moment
/// after the shape starts to grow, out of a blur and a little small, settling down into place;
/// it leaves shrinking and blurring inside the closing shape, which crops it.
private struct IslandLook: ViewModifier {
    var away: Bool
    var blur: CGFloat
    var scale: CGFloat
    var y: CGFloat

    func body(content: Content) -> some View {
        // With Reduce Motion it only fades.
        let moves = away && !Motion.isReduced
        content
            .opacity(away ? 0 : 1)
            .blur(radius: moves ? blur : 0)
            .scaleEffect(moves ? scale : 1, anchor: .top)
            .offset(y: moves ? y : 0)
    }
}

extension AnyTransition {
    /// The open notch's content.
    static var islandContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: IslandLook(away: true, blur: 4, scale: 0.9, y: -8),
                identity: IslandLook(away: false, blur: 4, scale: 0.9, y: -8)
            ).animation(Motion.contentIn),
            removal: .modifier(
                active: IslandLook(away: true, blur: 4, scale: 0.55, y: -12),
                identity: IslandLook(away: false, blur: 4, scale: 0.55, y: -12)
            ).animation(Motion.contentOut)
        )
    }

    /// An event under the closed notch: the same, smaller.
    static var islandEvent: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: IslandLook(away: true, blur: 4, scale: 0.9, y: -4),
                identity: IslandLook(away: false, blur: 4, scale: 0.9, y: -4)
            ).animation(Motion.contentIn),
            removal: .modifier(
                active: IslandLook(away: true, blur: 4, scale: 0.85, y: -2),
                identity: IslandLook(away: false, blur: 4, scale: 0.85, y: -2)
            ).animation(Motion.contentOut)
        )
    }
}

private extension View {
    /// The closed notch for VoiceOver: a button that opens it, named after the event it shows.
    func closedNotchButton(_ open: @escaping () -> Void) -> some View {
        accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Open the notch")
            .accessibilityAction { open() }
    }
}
