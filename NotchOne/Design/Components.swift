import SwiftUI

// MARK: - Card

/// A quiet surface inside the body (Ada): a faint fill, no border, so groups read as
/// areas of the glass rather than boxes on it.
struct GlassCardModifier: ViewModifier {
    var isHighlighted = false
    var radius = Radius.m

    func body(content: Content) -> some View {
        content.background(
            .white.opacity(isHighlighted ? 0.11 : 0.055),
            in: RoundedRectangle(cornerRadius: radius, style: .continuous)
        )
    }
}

extension View {
    func glassCard(highlighted: Bool = false, radius: CGFloat = Radius.m) -> some View {
        modifier(GlassCardModifier(isHighlighted: highlighted, radius: radius))
    }
}

// MARK: - Buttons

/// Capsule button with a label, e.g. "5 min", "Clear".
struct PillButton: View {
    let title: LocalizedStringKey
    var symbol: String?
    var tint: Color = .white
    var isEnabled = true
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let symbol {
                    Image(systemName: symbol).font(Typo.icon(11))
                }
                Text(title).font(Typo.number(12))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, Space.m)
            .frame(height: 28)
            .background(tint.opacity(isHovering ? 0.22 : 0.13), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
    }
}

/// Round, icon-only button (player controls, close badges).
struct IconButton: View {
    let symbol: String
    var size: CGFloat = 14
    var frame: CGFloat = 28
    let label: LocalizedStringKey
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Typo.icon(size))
                .frame(width: frame, height: frame)
                .background(.white.opacity(isHovering ? 0.12 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Small "×" badge shown on hovered cards.
struct RemoveBadge: View {
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.7))
        }
        .buttonStyle(.plain)
        .padding(3)
        .accessibilityLabel(label)
    }
}

// MARK: - Levels

/// Thin horizontal level indicator for volume and brightness.
struct LevelBar: View {
    let level: Float
    var width: CGFloat = 50
    var tint: Color = .white

    var body: some View {
        Capsule()
            .fill(Palette.track)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(tint)
                    .frame(width: width * CGFloat(min(1, max(0, level))))
            }
            .frame(width: width, height: 5)
            .animation(.easeOut(duration: 0.12), value: level)
    }
}

// MARK: - Tabs

/// Glass segmented control; the selection slides between tabs.
struct TabBar: View {
    let tabs: [NotchTab]
    @Binding var selection: NotchTab
    /// More tabs than this, and the rest go into a "More" menu at the end.
    var maxVisible = 6
    @Namespace private var namespace

    private var split: (shown: [NotchTab], more: [NotchTab]) {
        guard tabs.count > maxVisible else { return (tabs, []) }
        return (Array(tabs.prefix(maxVisible - 1)), Array(tabs.dropFirst(maxVisible - 1)))
    }

    var body: some View {
        let split = split
        HStack(spacing: 2) {
            ForEach(split.shown) { tab in
                let isSelected = selection == tab
                Button {
                    withAnimation(Motion.tab) { selection = tab }
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: tab.symbol)
                            .font(Typo.icon(12))
                        if isSelected {
                            Text(tab.title)
                                .font(Typo.captionStrong)
                                .lineLimit(1)
                                .fixedSize()
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, isSelected ? Space.s + 2 : 0)
                    .frame(minWidth: 32, minHeight: 24)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(.white.opacity(0.18))
                                    .matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? .white : .secondary)
                .help(tab.title)
                .accessibilityLabel(tab.title)
            }
            if !split.more.isEmpty {
                moreMenu(split.more)
            }
        }
        .padding(2)
        .glassCard(radius: 14)
    }

    /// Shows the selected tab's symbol when the selection is one of the extra tabs.
    private func moreMenu(_ more: [NotchTab]) -> some View {
        let selected = more.first { $0 == selection }
        return Menu {
            ForEach(more) { tab in
                Button {
                    withAnimation(Motion.tab) { selection = tab }
                } label: {
                    Label(tab.title, systemImage: tab.symbol)
                }
            }
        } label: {
            Image(systemName: selected?.symbol ?? "ellipsis")
                .font(Typo.icon(12))
                .frame(width: 32, height: 24)
                .background {
                    if selected != nil {
                        Capsule()
                            .fill(.white.opacity(0.18))
                            .matchedGeometryEffect(id: "selection", in: namespace)
                    }
                }
                .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(selected != nil ? .white : .secondary)
        .help("More tabs")
        .accessibilityLabel("More tabs")
    }
}

// MARK: - Artwork

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat
    /// Soft coloured glow behind the artwork (album tint), or nil.
    var glow: Color?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.control)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(color: (glow ?? .clear).opacity(0.7), radius: size * 0.22)
    }
}

// MARK: - Card anatomy

/// A symbol in a round well, like Control Center: filled with the card's colour while
/// the thing is on or needs attention, quiet otherwise.
struct CardGlyph: View {
    static let size: CGFloat = 30

    let symbol: String
    let tint: Color
    var isActive = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(isActive ? .white : tint)
            .frame(width: Self.size, height: Self.size)
            .background(isActive ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.white.opacity(0.1)), in: Circle())
    }
}

/// Glyph, title over detail, and an optional control on the right; vertically centred.
struct CardRow<Leading: View, Accessory: View>: View {
    let title: String
    let detail: String
    var numeric = false
    /// Placeholder: the title steps back so it doesn't read as live content.
    var isQuiet = false
    @ViewBuilder let leading: Leading
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: Space.s + 2) {
            leading
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(numeric ? Typo.number(15) : Typo.title)
                    .foregroundStyle(isQuiet ? .secondary : .primary)
                    .contentTransition(.numericText())
                Text(detail)
                    .font(Typo.caption)
                    .foregroundStyle(isQuiet ? .tertiary : .secondary)
            }
            .lineLimit(1)
            .truncationMode(.tail)
            Spacer(minLength: 0)
            accessory
        }
    }
}

extension CardRow where Accessory == EmptyView {
    init(title: String, detail: String, numeric: Bool = false, isQuiet: Bool = false, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, detail: detail, numeric: numeric, isQuiet: isQuiet, leading: leading, accessory: { EmptyView() })
    }
}

extension Space {
    /// Inside padding of every card, so content lines up from card to card.
    static let card: CGFloat = 10
}

/// A card's small heading: a tinted symbol and a name, like a widget's.
struct CardHeader: View {
    let title: LocalizedStringKey
    let symbol: String
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: Space.xs + 1) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .symbolRenderingMode(.hierarchical)
            Text(title)
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 11, weight: .semibold))
        .lineLimit(1)
    }
}

/// What a tab says when it has nothing to show, needs permission or failed: the same glyph
/// and title/detail as the cards, and the actions that fix it underneath.
struct CardMessage<Actions: View>: View {
    let symbol: String
    var tint: Color = .secondary
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s + 2) {
            HStack(spacing: Space.s + 2) {
                CardGlyph(symbol: symbol, tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Typo.title)
                    if let detail {
                        Text(detail).font(Typo.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Space.s) { actions }
        }
        .padding(Space.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .glassCard()
    }
}

extension CardMessage where Actions == EmptyView {
    init(symbol: String, tint: Color = .secondary, title: LocalizedStringKey, detail: LocalizedStringKey? = nil) {
        self.init(symbol: symbol, tint: tint, title: title, detail: detail, actions: { EmptyView() })
    }
}
