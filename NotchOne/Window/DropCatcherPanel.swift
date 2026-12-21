import AppKit

/// Invisible window exactly over the notch that accepts file drags.
///
/// The main notch panel ignores mouse events while closed (so the menu bar stays
/// clickable), which also means it can't see a drag arriving. This small window can:
/// when files are dragged over the notch it opens the notch, and a drop here adds the
/// files to the shelf.
final class DropCatcherPanel: NSPanel {
    var onDragEnter: (([URL]) -> Void)? {
        get { catcher.onDragEnter }
        set { catcher.onDragEnter = newValue }
    }

    var onDrop: (([URL]) -> Void)? {
        get { catcher.onDrop }
        set { catcher.onDrop = newValue }
    }

    var onClick: (() -> Void)? {
        get { catcher.onClick }
        set { catcher.onClick = newValue }
    }

    /// The button is down (true) or up again (false) on the notch.
    var onPress: ((Bool) -> Void)? {
        get { catcher.onPress }
        set { catcher.onPress = newValue }
    }

    private let catcher = DropCatcherView()

    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        // Fully transparent windows are skipped by hit-testing; this is invisible but hittable.
        backgroundColor = NSColor.black.withAlphaComponent(0.001)
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        contentView = catcher
    }

    /// Stays on the notch, above the menu bar (see `NotchPanel`).
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class DropCatcherView: NSView {
    var onDragEnter: (([URL]) -> Void)?
    var onDrop: (([URL]) -> Void)?
    var onClick: (() -> Void)?
    var onPress: ((Bool) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // This window sits over the notch, so clicks on the middle of it land here. Down gives a
    // little; up opens, like a button, unless the pointer slid off the notch first.
    override func mouseDown(with event: NSEvent) {
        onPress?(true)
    }

    override func mouseUp(with event: NSEvent) {
        onPress?(false)
        // The swollen notch reaches a little past this window; a release there still counts.
        let swollen = ClosedNotchLogic.Swell.resting.growth
        let area = bounds.insetBy(dx: -swollen.width / 2, dy: -swollen.height)
        if area.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty else { return [] }
        onDragEnter?(urls)
        return .copy
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        fileURLs(from: sender).isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty else { return false }
        onDrop?(urls)
        return true
    }

    private func fileURLs(from info: any NSDraggingInfo) -> [URL] {
        DragPasteboard.fileURLs(info.draggingPasteboard)
    }
}
