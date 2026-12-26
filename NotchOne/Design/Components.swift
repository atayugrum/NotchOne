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

extension View {
    /// A click on something that isn't drawn as a button. VoiceOver gets it as one, read as a
    /// whole (or as `label`) and pressed like any other: a bare tap gesture gives it neither.
    @ViewBuilder
    func clickable(_ label: LocalizedStringKey? = nil, perform action: @escaping () -> Void) -> some View {
        let button = contentShape(Rectangle())
            .onTapGesture(perform: action)
            .accessibilityElement(children: label == nil ? .combine : .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
        if let label { button.accessibilityLabel(label) } else { button }
    }
}

/// Small "×" badge shown on hovered cards.
struct RemoveBadge: View {
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(Typo.text(13))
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
                    .foregroundStyle(Palette.dim)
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
            .font(Typo.text(13, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(isActive ? .white : tint)
            .frame(width: Self.size, height: Self.size)
            .background(isActive ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.white.opacity(0.1)), in: Circle())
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
    var tint: Color = Palette.dim

    var body: some View {
        HStack(spacing: Space.xs + 1) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .symbolRenderingMode(.hierarchical)
            Text(title)
                .foregroundStyle(Palette.dim)
        }
        .font(Typo.text(11, weight: .semibold))
        .lineLimit(1)
    }
}

/// What a tab says when it has nothing to show, needs permission or failed: the same glyph
/// and title/detail as the cards, and the actions that fix it underneath.
struct CardMessage<Actions: View>: View {
    let symbol: String
    var tint: Color = Palette.dim
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let actions: Actions

    /// Centred in the card, like an empty list in macOS: a small message alone in the corner
    /// of a big card read as something missing.
    var body: some View {
        VStack(spacing: Space.s) {
            CardGlyph(symbol: symbol, tint: tint)
            VStack(spacing: 2) {
                Text(title).font(Typo.title)
                if let detail {
                    Text(detail).font(Typo.caption).foregroundStyle(Palette.dim).lineLimit(2)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.s) { actions }
                .padding(.top, 2)
        }
        .padding(Space.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard()
    }
}

extension CardMessage where Actions == EmptyView {
    init(symbol: String, tint: Color = Palette.dim, title: LocalizedStringKey, detail: LocalizedStringKey? = nil) {
        self.init(symbol: symbol, tint: tint, title: title, detail: detail, actions: { EmptyView() })
    }
}

/// A text field whose hint can be read on the glass. macOS 14 and 15 draw every hint at a quarter
/// of white and ignore the colour asked for, so there the hint is drawn here instead.
struct HintField: View {
    let hint: LocalizedStringKey
    @Binding var text: String
    var axis: Axis = .horizontal
    var drawsHint = !HintField.systemHintIsReadable

    @Environment(\.multilineTextAlignment) private var alignment
    @FocusState private var isTyping: Bool
    /// Letters still being put together (¨ before ü) are on the screen but not in `text` yet.
    @State private var isComposing = false

    nonisolated static var systemHintIsReadable: Bool {
        if #available(macOS 26, *) { true } else { false }
    }

    var body: some View {
        if drawsHint {
            TextField(hint, text: $text, prompt: Text(verbatim: ""), axis: axis)
                .focused($isTyping)
                // VoiceOver reads the system's hint, but not this one.
                .accessibilityLabel(Text(hint))
                .overlay(alignment: Alignment(horizontal: alignment == .trailing ? .trailing : .leading, vertical: .firstTextBaseline)) {
                    if text.isEmpty && !isComposing { drawnHint }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSText.didChangeNotification)) { note in
                    guard let editor = note.object as? NSTextView else { return }
                    // A cancelled letter leaves an empty mark behind.
                    isComposing = isTyping && editor.hasMarkedText() && !editor.string.isEmpty
                }
                .onChange(of: isTyping) { isComposing = false }
        } else {
            TextField(hint, text: $text, prompt: Text(hint).foregroundStyle(Palette.prompt), axis: axis)
        }
    }

    private var drawnHint: some View {
        Text(hint)
            .foregroundStyle(Palette.prompt)
            .lineLimit(axis == .horizontal ? 1 : nil)
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
