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
        .frame(height: 22)
    }
}

private struct PageDot: View {
    let tab: NotchTab
    let tint: Color
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14)
                if isSelected {
                    Text(tab.title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(.white.opacity(isSelected ? 1 : isHovering ? 0.9 : 0.5))
            .padding(.horizontal, isSelected ? Space.s + 1 : 4)
            .frame(height: 20)
            .background {
                if isSelected {
                    Capsule()
                        .fill(tint.opacity(0.7))
                        .matchedGeometryEffect(id: "page", in: namespace)
                } else if isHovering {
                    Capsule().fill(.white.opacity(0.14))
                }
            }
            .frame(minHeight: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
