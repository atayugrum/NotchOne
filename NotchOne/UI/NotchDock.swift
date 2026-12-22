import SwiftUI

extension NotchTab {
    /// Each tab's colour, washed over the notch glass, so you know where you are at a glance.
    var tint: Color {
        switch self {
        case .home: .indigo
        case .nowPlaying: .pink
        case .weather: .blue
        case .shelf: .teal
        case .clipboard: .orange
        case .search: .gray
        case .translate: .purple
        case .system: .green
        case .notes: .yellow
        case .notifications: .red
        case .mirror: .gray
        case .displays: .mint
        case .pasha: .brown
        }
    }
}

// MARK: - Page dots

/// The way between tabs: an icon per tab, the open one a coloured pill with its name.
/// Click one, swipe sideways or turn the mouse wheel to go there.
struct PageDots: View {
    let model: NotchViewModel
    @Namespace private var namespace
    @AppStorage(SettingsKey.tintMode) private var tintMode = SettingsDefault.tintMode
    @AppStorage(SettingsKey.tintColor) private var tintColor = SettingsDefault.tintColor

    var body: some View {
        HStack(spacing: 2) {
            ForEach(model.barTabs) { tab in
                PageDot(
                    tab: tab,
                    tint: NotchTint.single(mode: tintMode, hex: tintColor)?.color ?? tab.tint,
                    isSelected: model.selectedTab == tab,
                    namespace: namespace
                ) {
                    model.selectTab(tab)
                }
            }
        }
        .frame(height: Typo.scaled(22))
    }
}

private struct PageDot: View {
    let tab: NotchTab
    let tint: Color
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.self) private var environment

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                Image(systemName: tab.symbol)
                    .font(Typo.text(11, weight: .semibold))
                    .frame(width: Typo.scaled(14))
                if isSelected {
                    Text(tab.title)
                        .font(Typo.text(11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(isSelected ? (AppearanceLogic.wantsDarkText(on: AccentColor(tint.resolve(in: environment))) ? .black.opacity(0.85) : .white) : .white.opacity(isHovering ? 1 : 0.8))
            .padding(.horizontal, isSelected ? Space.s + 1 : 4)
            .frame(height: Typo.scaled(20))
            .background {
                if isSelected {
                    Capsule()
                        .fill(tint.opacity(0.85))
                        .matchedGeometryEffect(id: "page", in: namespace)
                } else if isHovering {
                    Capsule().fill(.white.opacity(0.14))
                }
            }
            .frame(minHeight: Typo.scaled(22))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Over the icon, not beside it: the other icons stay where they are while the pointer
        // runs along the bar.
        .overlay(alignment: .top) {
            if isHovering, !isSelected {
                // No height of its own, so the name ends where the icon begins.
                Color.clear
                    .frame(height: 0)
                    .overlay(alignment: .bottom) { name }
                    .offset(y: -2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .zIndex(isHovering ? 1 : 0)
        .onHover { hovering in withAnimation(Motion.quick) { isHovering = hovering } }
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var name: some View {
        Text(tab.title)
            .font(Typo.captionStrong)
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, Space.s)
            .padding(.vertical, 3)
            .background(.black.opacity(0.82), in: Capsule())
            .fixedSize()
    }
}
