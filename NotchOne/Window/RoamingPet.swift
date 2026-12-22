import AppKit
import SwiftUI

/// Pasha out on the screen: he jumps out of the notch, lands on the bottom of the screen
/// (above the Dock) and walks about. He naps when the Mac is left alone and greets you when
/// you're back, dances while music plays and startles at notifications. Pick him up and drop
/// him anywhere; rub the pointer over him to pet him; drop files on him and he takes them to
/// the Shelf. His menu has treats, the ball, "come here" and the way home to the notch.
@MainActor
final class RoamingPet {
    nonisolated static let name = "Pasha"
    /// Pasha's height on screen.
    static let size: CGFloat = 96
    /// Room above him for hearts.
    static let headroom: CGFloat = 64

    enum Request: Equatable {
        case treat, comeHere, petted, files
        /// Into the notch: sent there by you (he stays), or a visit of his own (he comes out
        /// again by himself).
        case goHome(visit: Bool)
        /// Play fetch with a toy.
        case fetch(PetPlaything)
        /// Do a trick.
        case trick(PetAnimation)
        /// You filled a bowl he asked for.
        case ate
        /// Something to tell you (a meeting, the battery, a special day).
        case speak(String)
        /// A new screenshot or download: he fetches it to the Shelf.
        case fetchFile(URL, NSImage?)
        /// The Mac was plugged in.
        case charged
    }

    let activity: ActivityState
    let look = RoamingPetLook()
    var panel: PetPanel?
    var sheet: PetSheet?
    private var life: Task<Void, Never>?
    private var defaultsObserver: NSObjectProtocol?

    var isHeld = false
    /// How many times he's been picked up, so a game can tell it was interrupted.
    var grabs = 0
    var isAirborne = true
    /// Where he can stand on his screen (the floor and window tops), looked at again often.
    var ledges: [PetLedge] = []
    private var windowFrames: [Int: CGRect] = [:]
    /// The window he stands on, and where it was: when it moves he goes with it, when it
    /// goes he falls.
    var standingOn: Int?
    private var standingFrame: CGRect?
    /// The floor came up under him (the Dock moved to his screen): he hops up onto it.
    var needsLift = false
    private var surfaceWatch: Task<Void, Never>?
    /// Files are being dragged over him: he stops and waits for them.
    var filesHovering = false
    private var screenObserver: NSObjectProtocol?
    var isBusy = false
    var request: Request?
    var lastNotification: String?
    var wasNapping = false
    var lastTrack: String?
    var startedAt = Date()
    /// When he last went into the notch of his own accord (or came out on to the screen).
    var lastVisit = Date()
    var bubble: PetBubble?
    private var clock: FrameClock?
    /// Toys left to finish on their own (a balloon drifting home); cleared when he stops.
    private var looseToys: [PetToy] = []
    /// He has just sat down in his seat in the notch: the little Pasha there takes over.
    var handingOver = false

    init(activity: ActivityState) {
        self.activity = activity
    }

    func start() {
        guard panel == nil, let sheet = PetSheet.golden else { return }
        self.sheet = sheet
        let panel = PetPanel(size: CGSize(width: Self.size, height: Self.size + Self.headroom))
        let view = PetHostingView(rootView: RoamingPetView(sheet: sheet, look: look, size: Self.size, headroom: Self.headroom, activity: activity))
        view.onGrab = { [weak self] in self?.grab() }
        view.onRelease = { [weak self] dragged in self?.release(dragged: dragged) }
        view.onMenu = { [weak self] event, view in self?.showMenu(event: event, in: view) }
        view.onPetted = { [weak self] in self?.ask(.petted) }
        view.onFilesHover = { [weak self] hovering in self?.filesHover(hovering) }
        view.onFiles = { [weak self] urls in self?.takeToShelf(urls) }
        view.sizingOptions = []
        panel.contentView = view
        self.panel = panel
        clock = FrameClock(view: view)
        panel.applyCaptureVisibility()
        // The Dock moved or a display changed: he finds his floor again.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isHeld else { return }
                self.isAirborne = true
            }
        }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panel?.applyCaptureVisibility() }
        }
        placeInDoorway()
        panel.orderFrontRegardless()
        activity.pasha.callHome = { [weak self] in self?.ask(.goHome(visit: false)) }
        activity.pasha.speak = { [weak self] text in self?.request = .speak(text) }
        activity.pasha.onNewFile = { [weak self] url, picture in self?.request = .fetchFile(url, picture) }
        activity.pasha.onCharging = { [weak self] in self?.request = .charged }
        life = Task { [weak self] in await self?.live() }
        surfaceWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                self?.checkFooting()
            }
        }
    }

    func stop() {
        activity.pasha.callHome = nil
        activity.pasha.speak = nil
        activity.pasha.onNewFile = nil
        activity.pasha.onCharging = nil
        if handingOver {
            // He's just sat down in the notch: stay a moment while the little Pasha there
            // appears, so there's no gap.
            let leaving = panel
            Task { @MainActor [activity] in
                try? await Task.sleep(for: .seconds(0.4))
                leaving?.orderOut(nil)
                try? await Task.sleep(for: .seconds(0.6))
                activity.petIsArriving = false
            }
            panel = nil
        }
        bubble?.close()
        bubble = nil
        // A balloon on its way into the notch finishes its trip.
        if !handingOver { looseToys.forEach { $0.remove() } }
        looseToys.removeAll()
        life?.cancel()
        surfaceWatch?.cancel()
        surfaceWatch = nil
        clock?.stop()
        clock = nil
        life = nil
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        defaultsObserver = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: - Where he is

    /// The window's bottom-left; Pasha's paws are on its bottom edge.
    var origin: CGPoint {
        get { panel?.frame.origin ?? .zero }
        set { panel?.setFrameOrigin(newValue) }
    }

    var centerX: CGFloat { origin.x + Self.size / 2 }

    /// His middle is on some display (dropped anywhere, a display can hold him).
    var isOnAScreen: Bool {
        let middle = CGPoint(x: centerX, y: origin.y + Self.size / 2)
        return NSScreen.screens.contains { $0.frame.contains(middle) }
    }

    /// The screen he is on, or the nearest one if he is on none (dropped half off a
    /// display's outer edge): that display catches him, not the menu bar's screen.
    var screen: NSScreen? {
        let middle = CGPoint(x: centerX, y: origin.y + Self.size / 2)
        let screens = NSScreen.screens
        return screens.first { $0.frame.contains(middle) }
            ?? PetLogic.nearest(to: middle, in: screens.map(\.frame)).map { screens[$0] }
    }

    /// The floor: just above the Dock, or the bottom of the screen when the Dock is elsewhere.
    /// Read each time: the Dock moves to whichever screen the pointer last went down on.
    var floorY: CGFloat { screen?.visibleFrame.minY ?? 0 }

    /// What he stands on (or would land on) where he is: a window top or the floor.
    var ground: CGFloat {
        max(floorY, PetSurfaceLogic.support(x: centerX, y: origin.y, in: ledges)?.y ?? floorY)
    }

    func refreshLedges() {
        guard let screen else { return }
        (ledges, windowFrames) = PetSurfaces.ledges(on: screen, petSize: Self.size)
    }

    /// Notes what he's standing on after landing, so it can carry him or drop him.
    func noteFooting() {
        let support = PetSurfaceLogic.support(x: centerX, y: origin.y, in: ledges)
        if let support, !support.isFloor, abs(support.y - origin.y) < 2 {
            standingOn = support.id
            standingFrame = windowFrames[support.id]
        } else {
            standingOn = nil
            standingFrame = nil
        }
    }

    /// Every quarter second while he's on his feet: carried along by the window he's on, a
    /// fall when it goes (closed, minimised, moved away), a hop up when the floor rises.
    private func checkFooting() {
        guard panel?.isVisible == true, panel?.level == .floating, !isHeld, !isAirborne, !look.balloon, !handingOver else { return }
        refreshLedges()
        if let id = standingOn {
            if let now = windowFrames[id], let was = standingFrame {
                let dx = now.minX - was.minX, dy = now.maxY - was.maxY
                if abs(dx) > 0.5 || abs(dy) > 0.5 {
                    origin = CGPoint(x: origin.x + dx, y: origin.y + dy)
                    standingFrame = now
                }
            } else {
                standingOn = nil
                standingFrame = nil
                isAirborne = true
                return
            }
        }
        if origin.y < floorY - 1 {
            needsLift = true
            return
        }
        let support = PetSurfaceLogic.support(x: centerX, y: origin.y, in: ledges)
        if support == nil || support!.y < origin.y - 1 { isAirborne = true }
    }

    var walkRange: ClosedRange<CGFloat> {
        guard let frame = screen?.visibleFrame else { return 0...0 }
        return frame.minX...max(frame.minX, frame.maxX - Self.size)
    }

    /// Where Pasha's mouth is, for carrying the ball.
    var mouth: CGPoint {
        let forward = look.facesLeft ? 0.14 : 0.86
        return CGPoint(x: origin.x + Self.size * forward, y: origin.y + Self.size * 0.42)
    }

    /// The screen with the notch he goes in and out through. With the notch following the
    /// pointer that isn't always the menu bar's screen; heading for the menu bar's screen
    /// then sent him to the wrong display.
    var notchScreen: NSScreen? {
        if let notch = activity.notchRect, notch.height > 0,
           let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: notch.midX, y: notch.midY)) }) {
            return screen
        }
        return NSScreen.screens.first
    }

    /// The notch's bottom edge: Pasha goes in and out through it.
    var door: CGPoint? {
        if let notch = activity.notchRect, notch.height > 0 {
            return CGPoint(x: notch.midX, y: notch.minY)
        }
        guard let main = NSScreen.screens.first else { return nil }
        let notchHeight = max(main.safeAreaInsets.top, main.frame.maxY - main.visibleFrame.maxY)
        return CGPoint(x: main.frame.midX, y: main.frame.maxY - notchHeight)
    }

    /// Over the menu bar but under the notch, so near the notch he slips into it instead of
    /// passing behind the menu bar.
    static let doorwayLevel = NSWindow.Level.statusBar
    /// Over the notch itself, while he settles into his seat in it or steps out of it.
    static let seatLevel = NSWindow.Level(rawValue: SystemPromptWatcher.normalLevel.rawValue + 1)

    /// His seat in the notch: under it, in the middle, where he shows when he peeks out of
    /// the closed notch (`EarsView`), as this window's origin and the scale that matches him
    /// there. Never beside the notch: nothing shows beside it.
    var seat: (origin: CGPoint, scale: CGFloat)? {
        guard let notch = activity.notchRect, notch.height > 0 else { return nil }
        return PetLogic.seat(under: notch, petSize: Self.size)
    }

    /// Moves to `target` and `scale` together, easing, over `seconds`.
    func glide(to target: CGPoint, scale: CGFloat, seconds: Double) async {
        let from = origin
        let fromScale = look.scale
        var elapsed: CGFloat = 0
        while elapsed < seconds, !Task.isCancelled, !isHeld {
            elapsed += await frame()
            let t = min(1, elapsed / seconds)
            let eased = t * t * (3 - 2 * t)
            origin = CGPoint(x: from.x + (target.x - from.x) * eased, y: from.y + (target.y - from.y) * eased)
            look.scale = fromScale + (scale - fromScale) * eased
        }
    }

    /// Just inside the notch, out of sight.
    private func placeInDoorway() {
        guard let door else { return }
        panel?.level = Self.doorwayLevel
        panel?.alphaValue = 1
        origin = CGPoint(x: door.x - Self.size / 2, y: door.y)
    }

    /// Out of the notch: hanging from a balloon he floats down to the floor, lets go of it,
    /// and the balloon floats back up into the notch.
    func comeOut() async {
        isAirborne = false
        guard let door, let main = notchScreen else { return }
        look.facesLeft = false
        let care = activity.pasha
        if activity.notchIsOpen, let spot = care.gardenSpot {
            // His tab is open: he leaves from the middle of his garden, growing as he steps
            // down out of the open notch.
            panel?.level = Self.seatLevel
            origin = CGPoint(x: spot.midX - Self.size / 2, y: spot.minY)
            look.scale = spot.height / Self.size
            look.show(.idle, playing: false)
            try? await Task.sleep(for: .seconds(0.1))
            let below = (care.gardenBottom ?? spot.minY - 92) - Self.size * 0.9
            await glide(to: CGPoint(x: origin.x, y: below), scale: 1, seconds: 0.6)
            panel?.level = .floating
        } else if !activity.notchIsOpen, let seat {
            // Out of the middle of the notch, small as he is in it: he grows as he steps down
            // out of the black, then the balloon takes him.
            panel?.level = Self.seatLevel
            let inside = CGPoint(x: door.x - Self.size / 2, y: seat.origin.y)
            origin = inside
            look.scale = seat.scale
            look.show(.idle, playing: false)
            try? await Task.sleep(for: .seconds(0.15))
            look.show(.alert, loops: false)
            await glide(to: CGPoint(x: inside.x, y: inside.y - Self.size * 0.95), scale: 1, seconds: 0.55)
            panel?.level = Self.doorwayLevel
        } else {
            // The notch is open on another tab: he comes down from behind it.
            placeInDoorway()
        }
        look.scale = 1
        look.balloon = true
        look.show(.held)
        let floor = main.visibleFrame.minY
        await float(toY: floor, seconds: PetLogic.floatSeconds(distance: origin.y - floor))
        look.balloon = false
        panel?.level = .floating
        guard !Task.isCancelled else { return }
        letGoOfBalloon(backTo: door)
        if isHeld { return }
        isAirborne = origin.y > ground + 0.5
        if isAirborne { await fall() }
        await hop(hearts: false)
    }

    /// The balloon he let go of drifts back up into the notch.
    func letGoOfBalloon(backTo door: CGPoint, seconds: Double = 2.2) {
        let balloon = PetToy(kind: .balloon, center: CGPoint(x: centerX, y: origin.y + Self.size + Self.headroom * 0.6))
        looseToys.append(balloon)
        Task { @MainActor [weak self] in
            await balloon.flutter(to: CGPoint(x: door.x, y: door.y + 30), seconds: seconds)
            balloon.remove()
            self?.looseToys.removeAll { $0 === balloon }
        }
    }

    /// Floats up or down to `y` under the balloon, easing in and out.
    func float(toY y: CGFloat, seconds: Double) async {
        let from = origin.y
        var elapsed: CGFloat = 0
        while elapsed < seconds, !Task.isCancelled, !isHeld {
            elapsed += await frame()
            let t = min(1, elapsed / seconds)
            let eased = t * t * (3 - 2 * t)
            origin.y = from + (y - from) * eased
        }
    }

    /// Waits for the screen's next refresh; the seconds since the last one.
    func frame() async -> CGFloat {
        guard let clock else {
            try? await Task.sleep(for: .milliseconds(16))
            return 1.0 / 60
        }
        return await clock.nextFrame()
    }
}
