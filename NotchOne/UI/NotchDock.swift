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
        }
    }
}

// MARK: - Page dots

/// Ada's way between tabs: a dot per tab, the open one a coloured pill with its name.
/// A dot shows its icon under the pointer; click it, or swipe sideways, to go there.
struct PageDots: View {
    let model: NotchViewModel
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(model.barTabs) { tab in
                PageDot(tab: tab, isSelected: model.selectedTab == tab, namespace: namespace) {
                    model.selectTab(tab)
                }
            }
        }
        .frame(height: 22)
    }
}

private struct PageDot: View {
    let tab: NotchTab
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                if isSelected {
                    HStack(spacing: Space.xs) {
                        Image(systemName: tab.symbol).font(.system(size: 10, weight: .semibold))
                        Text(tab.title).font(.system(size: 11, weight: .semibold)).lineLimit(1).fixedSize()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, Space.s + 1)
                    .frame(height: 20)
                    .background(tab.tint.opacity(0.7), in: Capsule())
                    .matchedGeometryEffect(id: "page", in: namespace)
                } else if isHovering {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(.white.opacity(0.2), in: Circle())
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Circle()
                        .fill(.white.opacity(0.35))
                        .frame(width: 6, height: 6)
                }
            }
            .frame(minWidth: 14, minHeight: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
