import SwiftUI
import UniformTypeIdentifiers

struct ShelfView: View {
    let shelf: ShelfStore
    let isDropTargeted: Bool
    /// Opens the Open dialog, for adding files without dragging them.
    let addFiles: () -> Void

    var body: some View {
        if shelf.items.isEmpty && shelf.pending.isEmpty {
            // The whole empty shelf is a button: click it to choose files instead of dragging.
            Button(action: addFiles) {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .foregroundStyle(isDropTargeted ? .white : .white.opacity(0.3))
                    .glassCard(highlighted: isDropTargeted)
                    .overlay {
                        HStack(spacing: Space.s + 2) {
                            CardGlyph(symbol: "tray.and.arrow.down", tint: .teal, isActive: isDropTargeted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Drop files here to keep them handy")
                                    .font(Typo.title)
                                    .foregroundStyle(isDropTargeted ? .white : Palette.dim)
                                Text("or click to choose them")
                                    .font(Typo.micro)
                                    .foregroundStyle(Palette.dim)
                            }
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add files to the Shelf")
        } else {
            HStack(alignment: .top, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(shelf.items, id: \.self) { url in
                            ShelfItemView(url: url, shelf: shelf)
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                        ForEach(shelf.pending) { item in
                            PendingShelfItemView(item: item)
                        }
                    }
                    .animation(Motion.tab, value: shelf.items)
                    .animation(Motion.tab, value: shelf.pending)
                }
                VStack(alignment: .trailing, spacing: 6) {
                    PillButton(title: "Add…", symbol: "plus", action: addFiles)
                    PillButton(title: "AirDrop", symbol: "airplayaudio", isEnabled: shelf.canAirDrop) { shelf.airDropAll() }
                    PillButton(title: "Clear", symbol: "trash") { shelf.clear() }
                }
            }
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .strokeBorder(.white.opacity(0.6), lineWidth: 1.5)
                }
            }
        }
    }
}

private struct ShelfItemView: View {
    let url: URL
    let shelf: ShelfStore
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 60, height: 60)
            Text(url.lastPathComponent)
                .font(Typo.caption)
                .lineLimit(3)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
        }
        .frame(width: 100, height: 124, alignment: .top)
        .padding(.top, Space.xs)
        .glassCard(highlighted: isHovering, radius: Radius.s + 2)
        .overlay(alignment: .topTrailing) {
            if isHovering {
                RemoveBadge(label: "Remove \(url.lastPathComponent)") { shelf.remove(url) }
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(count: 2) { shelf.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { shelf.open(url) }
            Button("Show in Finder") { shelf.revealInFinder(url) }
            Divider()
            Button("Remove from Shelf") { shelf.remove(url) }
        }
        .help(url.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(url.lastPathComponent)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { shelf.open(url) }
        .accessibilityAction(named: "Show in Finder") { shelf.revealInFinder(url) }
        .accessibilityAction(named: "Remove from Shelf") { shelf.remove(url) }
    }
}

/// Placeholder while a drop action makes its file: the source's icon, dimmed, with a spinner.
private struct PendingShelfItemView: View {
    let item: PendingShelfItem

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.source.path))
                .resizable()
                .frame(width: 60, height: 60)
                .opacity(0.35)
                .overlay {
                    SpinnerView(tint: .white).frame(width: 18, height: 18)
                }
            Text(item.title + "…")
                .font(Typo.micro)
                .foregroundStyle(Palette.dim)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(width: 100, height: 124, alignment: .top)
        .padding(.top, Space.xs)
        .glassCard(radius: Radius.s + 2)
    }
}
