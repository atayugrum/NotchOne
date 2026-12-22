import AppKit
import SwiftUI

/// A small borderless window for Pasha or a toy. It floats over other apps but stays out of
/// full-screen ones and never takes keyboard focus. Clicks on its clear parts go through.
final class PetPanel: NSPanel {
    /// Follows "Hide from screen sharing", so a toy already flying changes with it too.
    nonisolated(unsafe) private var captureObserver: NSObjectProtocol?

    init(size: CGSize, clickThrough: Bool = false) {
        super.init(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        if clickThrough { ignoresMouseEvents = true }
        captureObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyCaptureVisibility() }
        }
    }

    deinit {
        if let captureObserver { NotificationCenter.default.removeObserver(captureObserver) }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func applyCaptureVisibility() {
        let hidden = UserDefaults.standard.bool(forKey: SettingsKey.hideFromCapture, default: SettingsDefault.hideFromCapture)
        sharingType = hidden ? .none : .readOnly
    }
}

/// Pasha's window content: pick him up and drag him, rub the pointer over him to pet him,
/// right-click for the menu, drop files on him for the Shelf.
final class PetHostingView: NSHostingView<RoamingPetView> {
    var onGrab: (() -> Void)?
    var onRelease: ((_ dragged: Bool) -> Void)?
    var onMenu: ((NSEvent, NSView) -> Void)?
    var onPetted: (() -> Void)?
    var onFilesHover: ((Bool) -> Void)?
    var onFiles: (([URL]) -> Void)?

    private var grabOffset: CGPoint = .zero
    private var dragged = false
    private var petting = PettingDetector()

    required init(rootView: RoamingPetView) {
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        if petting.moved(to: NSEvent.mouseLocation.x, at: event.timestamp) { onPetted?() }
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        grabOffset = CGPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
        dragged = false
        onGrab?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        dragged = true
        window.setFrameOrigin(CGPoint(x: mouse.x - grabOffset.x, y: mouse.y - grabOffset.y))
    }

    override func mouseUp(with event: NSEvent) {
        onRelease?(dragged)
    }

    override func rightMouseDown(with event: NSEvent) {
        onMenu?(event, self)
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        onFilesHover?(true)
        return .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        onFilesHover?(false)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        onFilesHover?(false)
        guard !urls.isEmpty else { return false }
        onFiles?(urls)
        return true
    }
}

/// A menu item that runs a closure.
final class PetMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func run() { handler() }
}

/// What Pasha out on the screen shows right now.
@MainActor
@Observable
final class RoamingPetLook {
    var animation: PetAnimation = .idle
    var started = Date()
    var isPlaying = false
    var loops = true
    var facesLeft = false
    /// Bumped to float a few hearts.
    var hearts = 0
    /// How far into the cycle he is, picked by the movement (a jump) instead of by time.
    var phase: Double?
    /// How fast the cycle plays, so his paws keep up with the ground.
    var rate = 1.0
    /// Hanging from a balloon, on his way in or out of the notch.
    var balloon = false
    /// Smaller, settling into (or stepping out of) his seat beside the notch.
    var scale: CGFloat = 1
    /// Below 1 for a moment on landing: squashed down and out, then springing back.
    var squash: CGFloat = 1
    /// On the ground (not held, not on a balloon, not in the air): his shadow shows.
    var grounded = true

    /// While he's held, only the dangling pose shows, whatever else asks to show something.
    var isHeld = false

    func show(_ next: PetAnimation, loops: Bool = true, playing: Bool = true, rate: Double = 1) {
        guard !isHeld || next == .held else { return }
        phase = nil
        self.rate = rate
        animation = next
        self.loops = loops
        started = Date()
        isPlaying = playing
    }

    /// Stops where he stands (not while held: he keeps dangling).
    func pause() {
        guard !isHeld else { return }
        isPlaying = false
        // Out of a walk or run he stands on all fours (how a stretch begins), not frozen in mid-stride.
        if animation == .walk || animation == .run { animation = .stretch }
    }
}

struct RoamingPetView: View {
    let sheet: PetSheet
    let look: RoamingPetLook
    let size: CGFloat
    let headroom: CGFloat
    /// For what he wears, the same as in his garden and beside the notch.
    let activity: ActivityState

    // Watched so a new outfit in Settings shows on him at once.
    @AppStorage(SettingsKey.petDressForWeather) private var dressForWeather = SettingsDefault.petDressForWeather
    @AppStorage(SettingsKey.petAccessory) private var accessory = SettingsDefault.petAccessory

    private var facing: Bool {
        look.animation.isSideView && look.facesLeft
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            Group {
                if look.balloon {
                    // Swaying gently under the balloon.
                    hanging
                        .phaseAnimator(Motion.isReduced ? [0.0] : [-5.0, 5.0]) { content, angle in
                            content.rotationEffect(.degrees(angle), anchor: .top)
                        } animation: { _ in
                            .easeInOut(duration: 0.9)
                        }
                        .transition(.identity)
                } else {
                    ZStack(alignment: .bottom) {
                        // A soft shadow keeps him on the ground; it goes when he's up in the air.
                        Ellipse()
                            .fill(.black.opacity(0.22))
                            .frame(width: size * 0.5, height: size * 0.07)
                            .blur(radius: 2.5)
                            .offset(y: -size * 0.02)
                            .opacity(look.grounded && !look.isHeld ? 1 : 0)
                            .animation(.easeOut(duration: 0.2), value: look.grounded)
                        sprite
                            .scaleEffect(x: 1 + (1 - look.squash) * 0.7, y: look.squash, anchor: .bottom)
                    }
                }
            }
            .scaleEffect(look.scale, anchor: .bottom)
            .frame(maxHeight: .infinity, alignment: .bottom)
            PetHearts(trigger: look.hearts)
                .frame(width: size, height: headroom + size * 0.4)
                .frame(maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size + headroom)
    }

    private var sprite: some View {
        PetSprite(
            sheet: sheet,
            animation: look.animation,
            started: look.started,
            isPlaying: look.isPlaying,
            loops: look.loops,
            flipped: facing,
            phase: look.phase,
            rate: look.rate,
            outfit: activity.pashaOutfit,
            height: size
        )
    }

    /// The balloon, its string down to his scruff, and him dangling from it.
    private var hanging: some View {
        VStack(spacing: 0) {
            BalloonView(size: headroom * 0.62)
            Rectangle()
                .fill(.white.opacity(0.85))
                .frame(width: 1.2, height: headroom * 0.38 + size * 0.14)
            sprite
                // The sway is animated; his own frames must not be, or they blur into each other.
                .transaction { $0.animation = nil }
                .padding(.top, -size * 0.14)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// The balloon Pasha floats on: ChatGPT's drawing when there is one.
struct BalloonView: View {
    let size: CGFloat

    var body: some View {
        Group {
            if let image = PetArt.image("pet-balloon") {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
            } else {
                Text(verbatim: "🎈").font(.system(size: size * 0.9))
            }
        }
        .frame(width: size, height: size)
    }
}

/// A few hearts that float up and fade each time `trigger` changes.
struct PetHearts: View {
    let trigger: Int

    private struct Float {
        var rise: CGFloat = 0
        var opacity: Double = 0
        var scale: CGFloat = 0.4
    }

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: "heart.fill")
                    .font(.system(size: index == 1 ? 15 : 11, weight: .bold))
                    .foregroundStyle(Color(red: 1, green: 0.38, blue: 0.5))
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                    .keyframeAnimator(initialValue: Float(), trigger: trigger) { content, value in
                        content
                            .scaleEffect(value.scale)
                            .offset(x: CGFloat(index - 1) * 16, y: -value.rise)
                            .opacity(value.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.rise) {
                            LinearKeyframe(0, duration: 0.01 + Double(index) * 0.08)
                            CubicKeyframe(Motion.isReduced ? 0 : 34, duration: 1.1)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(0, duration: 0.01 + Double(index) * 0.08)
                            LinearKeyframe(1, duration: 0.2)
                            LinearKeyframe(1, duration: 0.5)
                            LinearKeyframe(0, duration: 0.4)
                        }
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(0.4, duration: 0.01 + Double(index) * 0.08)
                            SpringKeyframe(1, duration: 0.4)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

/// A ball or a treat lying about the screen.
@MainActor
final class PetToy {
    enum Kind: Equatable {
        case ball, treat, butterfly, balloon
        /// A new screenshot or download, shown as its little picture.
        case file
        /// A toy from the toy box.
        case toy(PetPlaything)

        var emoji: String {
            switch self {
            case .ball: "🎾"
            case .treat: "🦴"
            case .butterfly: "🦋"
            case .balloon: "🎈"
            case .file: "📄"
            case .toy: "🧸"
            }
        }

        /// ChatGPT's drawing, when the app has one; the emoji otherwise.
        var art: String {
            switch self {
            case .ball: "pet-ball"
            case .treat: "pet-bone"
            case .butterfly: "pet-butterfly"
            case .balloon: "pet-balloon"
            case .file: "pet-file"
            case .toy(let toy): toy.art
            }
        }
    }

    static let size: CGFloat = 30

    let kind: Kind
    private let panel: PetPanel
    private let clock: FrameClock

    init(kind: Kind, center: CGPoint, picture: NSImage? = nil) {
        self.kind = kind
        panel = PetPanel(size: CGSize(width: Self.size, height: Self.size), clickThrough: true)
        let view = NSHostingView(rootView: ToyView(kind: kind, picture: picture).frame(width: Self.size, height: Self.size))
        view.sizingOptions = []
        panel.contentView = view
        clock = FrameClock(view: view)
        panel.applyCaptureVisibility()
        self.center = center
        panel.orderFrontRegardless()
    }

    /// The toy's middle, in screen points.
    var center: CGPoint {
        get { CGPoint(x: panel.frame.midX, y: panel.frame.midY) }
        set { panel.setFrameOrigin(CGPoint(x: newValue.x - Self.size / 2, y: newValue.y - Self.size / 2)) }
    }

    var isHidden: Bool {
        get { !panel.isVisible }
        set { newValue ? panel.orderOut(nil) : panel.orderFrontRegardless() }
    }

    /// Throws the toy from where it is; returns once it lies still on `ground` (its bottom edge).
    func toss(vx: CGFloat, vy: CGFloat, ground: CGFloat, minX: CGFloat, maxX: CGFloat) async {
        let half = Self.size / 2
        var toss = PetLogic.Toss(x: center.x, y: center.y, vx: vx, vy: vy)
        while !Task.isCancelled {
            let next = PetLogic.bounce(toss, ground: ground + half, minX: minX + half, maxX: maxX - half, dt: await clock.nextFrame())
            toss = next.toss
            center = CGPoint(x: toss.x, y: toss.y)
            if next.resting { return }
        }
    }

    /// Flutters to `target` along a wavy path, flapping as it goes.
    func flutter(to target: CGPoint, seconds: Double) async {
        let from = center
        var elapsed: CGFloat = 0
        while elapsed < seconds, !Task.isCancelled {
            elapsed += await clock.nextFrame()
            let t = min(1, elapsed / seconds)
            let wobble = sin(t * .pi * 6) * 10
            center = CGPoint(x: from.x + (target.x - from.x) * t, y: from.y + (target.y - from.y) * t + wobble)
        }
    }

    func remove() {
        clock.stop()
        panel.orderOut(nil)
    }
}

private struct ToyView: View {
    let kind: PetToy.Kind
    var picture: NSImage?
    @State private var flap = false

    var body: some View {
        Group {
            if let picture {
                // A file: its thumbnail, like a little photo.
                Image(nsImage: picture)
                    .resizable()
                    .scaledToFill()
                    .frame(width: PetToy.size * 0.8, height: PetToy.size * 0.8)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(.white, lineWidth: 2))
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .rotationEffect(.degrees(-8))
            } else if let image = PetArt.image(kind.art) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
            } else {
                Text(verbatim: kind.emoji).font(.system(size: PetToy.size * 0.8))
            }
        }
        // A butterfly flaps its wings.
        .scaleEffect(x: kind == .butterfly && flap ? 0.45 : 1, y: 1)
        .onAppear {
            guard kind == .butterfly else { return }
            withAnimation(.easeInOut(duration: 0.12).repeatForever(autoreverses: true)) { flap = true }
        }
    }
}

/// A speech bubble above Pasha with what he'd like; click it to give it to him.
@MainActor
final class PetBubble {
    private let panel: PetPanel
    /// The bubble's own size, from its text (one or two lines), plus room for its shadow.
    private let size: CGSize

    init(text: String, onTap: @escaping () -> Void) {
        let view = NSHostingView(rootView: BubbleView(text: text, onTap: onTap).padding(6))
        let fitting = view.fittingSize
        size = CGSize(width: ceil(fitting.width), height: ceil(fitting.height))
        panel = PetPanel(size: size)
        panel.level = .floating
        view.frame = CGRect(origin: .zero, size: size)
        view.sizingOptions = []
        panel.contentView = view
        panel.applyCaptureVisibility()
    }

    /// `point` is just above his head; the bubble's tail points down at it.
    func place(above point: CGPoint) {
        panel.setFrameOrigin(CGPoint(x: point.x - size.width / 2, y: point.y - 6))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func close() {
        panel.orderOut(nil)
    }
}

private struct BubbleView: View {
    let text: String
    let onTap: () -> Void
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: text)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.black.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: 220)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Triangle()
                .fill(.white)
                .frame(width: 12, height: 7)
        }
        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        .scaleEffect(shown ? 1 : 0.6, anchor: .bottom)
        .opacity(shown ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onAppear { withAnimation(Motion.spring(response: 0.35, damping: 0.7)) { shown = true } }
        .help(String(localized: "Click to give it to him"))
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
