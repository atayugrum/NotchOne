import AppKit
import SwiftUI

/// Shows a monitor's new brightness or volume: under the closed notch like the Mac's own, or,
/// when there's no closed notch to show it, in the classic macOS HUD (a rounded square near the
/// bottom of the screen) on the monitor that changed. NotchOne draws that itself: macOS's own
/// `OSDManager` accepts calls on this system but no longer draws anything.
@MainActor
enum MonitorHUD {
    enum Kind {
        case brightness
        case volume
        case muted

        func symbol(level: Float) -> String {
            switch self {
            case .brightness: LevelSymbols.brightness(level: level)
            case .volume: LevelSymbols.volume(level: level, muted: false)
            case .muted: LevelSymbols.volume(level: 0, muted: true)
            }
        }

        func peek(level: Float) -> Peek {
            switch self {
            case .brightness: .brightness(level: level)
            case .volume: .volume(level: level, muted: false)
            case .muted: .volume(level: level, muted: true)
            }
        }

        /// Brightness belongs to one monitor, so only the notch on it will do; sound is heard
        /// everywhere, so any notch does.
        func notchDisplay(for display: CGDirectDisplayID) -> CGDirectDisplayID? {
            self == .brightness ? display : nil
        }
    }

    private static var panels: [CGDirectDisplayID: HUDPanel] = [:]

    static func show(_ kind: Kind, level: Float, on display: CGDirectDisplayID, activity: ActivityState) {
        if activity.showsClosedNotch(kind.notchDisplay(for: display)) {
            // The HUD may still be up from a key pressed while the notch was open.
            panels[display]?.orderOut(nil)
            activity.showPeek(kind.peek(level: level), seconds: 1.5, on: kind.notchDisplay(for: display))
            return
        }
        guard let screen = NSScreen.screens.first(where: { $0.displayID == display }) else { return }
        let panel = panels[display] ?? HUDPanel()
        panels[display] = panel
        panel.show(kind: kind, level: level, on: screen)
    }
}

private final class HUDPanel: NSPanel {
    static let size = CGSize(width: 200, height: 200)

    private let model = HUDModel()
    private var hideTask: Task<Void, Never>?

    init() {
        super.init(
            contentRect: CGRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let effect = NSVisualEffectView(frame: CGRect(origin: .zero, size: Self.size))
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 18
        effect.layer?.masksToBounds = true
        let hosting = NSHostingView(rootView: HUDView(model: model))
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        contentView = effect
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(kind: MonitorHUD.Kind, level: Float, on screen: NSScreen) {
        model.kind = kind
        model.level = level
        let frame = screen.frame
        // Where macOS drew it: centred, about 14% up from the bottom.
        setFrameOrigin(CGPoint(x: frame.midX - Self.size.width / 2, y: frame.minY + frame.height * 0.14))
        if !isVisible || alphaValue < 1 {
            alphaValue = 1
            orderFrontRegardless()
        }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.4
                self.animator().alphaValue = 0
            }
            guard !Task.isCancelled else { return }
            orderOut(nil)
        }
    }
}

@MainActor
@Observable
private final class HUDModel {
    var kind: MonitorHUD.Kind = .volume
    var level: Float = 0
}

private struct HUDView: View {
    let model: HUDModel
    private static let segments = 16

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(systemName: model.kind.symbol(level: model.level))
                .font(.system(size: 80, weight: .regular))
                .foregroundStyle(.primary.opacity(0.85))
                .frame(height: 110)
            Spacer(minLength: 0)
            HStack(spacing: 1) {
                ForEach(0..<Self.segments, id: \.self) { index in
                    Rectangle()
                        .fill(index < filled ? Color.primary.opacity(0.85) : Color.primary.opacity(0.15))
                        .frame(width: 9, height: 7)
                }
            }
            .padding(.bottom, 22)
        }
        .frame(width: 200, height: 200)
        .accessibilityHidden(true)
    }

    private var filled: Int {
        guard model.kind != .muted else { return 0 }
        return Int((min(1, max(0, model.level)) * Float(Self.segments)).rounded())
    }
}
