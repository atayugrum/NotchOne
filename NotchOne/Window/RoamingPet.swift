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

    private enum Request: Equatable {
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

    private let activity: ActivityState
    private let look = RoamingPetLook()
    private var panel: PetPanel?
    private var sheet: PetSheet?
    private var life: Task<Void, Never>?
    private var defaultsObserver: NSObjectProtocol?

    private var isHeld = false
    /// How many times he's been picked up, so a game can tell it was interrupted.
    private var grabs = 0
    private var isAirborne = true
    /// Where he can stand on his screen (the floor and window tops), looked at again often.
    private var ledges: [PetLedge] = []
    private var windowFrames: [Int: CGRect] = [:]
    /// The window he stands on, and where it was: when it moves he goes with it, when it
    /// goes he falls.
    private var standingOn: Int?
    private var standingFrame: CGRect?
    /// The floor came up under him (the Dock moved to his screen): he hops up onto it.
    private var needsLift = false
    private var surfaceWatch: Task<Void, Never>?
    /// Files are being dragged over him: he stops and waits for them.
    private var filesHovering = false
    private var screenObserver: NSObjectProtocol?
    private var isBusy = false
    private var request: Request?
    private var lastNotification: String?
    private var wasNapping = false
    private var lastTrack: String?
    private var startedAt = Date()
    /// When he last went into the notch of his own accord (or came out on to the screen).
    private var lastVisit = Date()
    private var bubble: PetBubble?
    private var clock: FrameClock?
    /// Toys left to finish on their own (a balloon drifting home); cleared when he stops.
    private var looseToys: [PetToy] = []
    /// He has just sat down in his seat in the notch: the little Pasha there takes over.
    private var handingOver = false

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
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.4))
                leaving?.orderOut(nil)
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
    private var origin: CGPoint {
        get { panel?.frame.origin ?? .zero }
        set { panel?.setFrameOrigin(newValue) }
    }

    private var centerX: CGFloat { origin.x + Self.size / 2 }

    /// His middle is on some display (dropped anywhere, a display can hold him).
    private var isOnAScreen: Bool {
        let middle = CGPoint(x: centerX, y: origin.y + Self.size / 2)
        return NSScreen.screens.contains { $0.frame.contains(middle) }
    }

    /// The screen he is on, or the nearest one if he is on none (dropped half off a
    /// display's outer edge): that display catches him, not the menu bar's screen.
    private var screen: NSScreen? {
        let middle = CGPoint(x: centerX, y: origin.y + Self.size / 2)
        let screens = NSScreen.screens
        return screens.first { $0.frame.contains(middle) }
            ?? PetLogic.nearest(to: middle, in: screens.map(\.frame)).map { screens[$0] }
    }

    /// The floor: just above the Dock, or the bottom of the screen when the Dock is elsewhere.
    /// Read each time: the Dock moves to whichever screen the pointer last went down on.
    private var floorY: CGFloat { screen?.visibleFrame.minY ?? 0 }

    /// What he stands on (or would land on) where he is: a window top or the floor.
    private var ground: CGFloat {
        max(floorY, PetSurfaceLogic.support(x: centerX, y: origin.y, in: ledges)?.y ?? floorY)
    }

    private func refreshLedges() {
        guard let screen else { return }
        (ledges, windowFrames) = PetSurfaces.ledges(on: screen, petSize: Self.size)
    }

    /// Notes what he's standing on after landing, so it can carry him or drop him.
    private func noteFooting() {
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

    private var walkRange: ClosedRange<CGFloat> {
        guard let frame = screen?.visibleFrame else { return 0...0 }
        return frame.minX...max(frame.minX, frame.maxX - Self.size)
    }

    /// Where Pasha's mouth is, for carrying the ball.
    private var mouth: CGPoint {
        let forward = look.facesLeft ? 0.14 : 0.86
        return CGPoint(x: origin.x + Self.size * forward, y: origin.y + Self.size * 0.42)
    }

    /// The screen with the notch he goes in and out through. With the notch following the
    /// pointer that isn't always the menu bar's screen; heading for the menu bar's screen
    /// then sent him to the wrong display.
    private var notchScreen: NSScreen? {
        if let notch = activity.notchRect, notch.height > 0,
           let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: notch.midX, y: notch.midY)) }) {
            return screen
        }
        return NSScreen.screens.first
    }

    /// The notch's bottom edge: Pasha goes in and out through it.
    private var door: CGPoint? {
        if let notch = activity.notchRect, notch.height > 0 {
            return CGPoint(x: notch.midX, y: notch.minY)
        }
        guard let main = NSScreen.screens.first else { return nil }
        let notchHeight = max(main.safeAreaInsets.top, main.frame.maxY - main.visibleFrame.maxY)
        return CGPoint(x: main.frame.midX, y: main.frame.maxY - notchHeight)
    }

    /// Over the menu bar but under the notch, so near the notch he slips into it instead of
    /// passing behind the menu bar.
    private static let doorwayLevel = NSWindow.Level.statusBar
    /// Over the notch itself, while he settles into his seat in it or steps out of it.
    private static let seatLevel = NSWindow.Level(rawValue: SystemPromptWatcher.normalLevel.rawValue + 1)

    /// His seat in the notch: under it, in the middle, where he shows when he peeks out of
    /// the closed notch (`EarsView`), as this window's origin and the scale that matches him
    /// there. Never beside the notch: nothing shows beside it.
    private var seat: (origin: CGPoint, scale: CGFloat)? {
        guard let notch = activity.notchRect, notch.height > 0 else { return nil }
        return PetLogic.seat(under: notch, petSize: Self.size)
    }

    /// Moves to `target` and `scale` together, easing, over `seconds`.
    private func glide(to target: CGPoint, scale: CGFloat, seconds: Double) async {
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
    private func comeOut() async {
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
    private func letGoOfBalloon(backTo door: CGPoint, seconds: Double = 2.2) {
        let balloon = PetToy(kind: .balloon, center: CGPoint(x: centerX, y: origin.y + Self.size + Self.headroom * 0.6))
        looseToys.append(balloon)
        Task { @MainActor [weak self] in
            await balloon.flutter(to: CGPoint(x: door.x, y: door.y + 30), seconds: seconds)
            balloon.remove()
            self?.looseToys.removeAll { $0 === balloon }
        }
    }

    /// Floats up or down to `y` under the balloon, easing in and out.
    private func float(toY y: CGFloat, seconds: Double) async {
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
    private func frame() async -> CGFloat {
        guard let clock else {
            try? await Task.sleep(for: .milliseconds(16))
            return 1.0 / 60
        }
        return await clock.nextFrame()
    }

    // MARK: - His day

    private func live() async {
        #if DEBUG
        if let mood = UserDefaults.standard.string(forKey: "debugPetMood"),
           let row = Int(mood).flatMap(PetAnimation.init(rawValue:)) {
            await comeOut()
            look.show(row)
            return
        }
        #endif
        await comeOut()
        #if DEBUG
        // Tests: start a game right away.
        switch UserDefaults.standard.string(forKey: "debugPetPlay") {
        case "fetch": request = .fetch(.ball)
        case "treat": request = .treat
        case "home": request = .goHome(visit: false)
        case "visit": request = .goHome(visit: true)
        case "follow": request = .comeHere
        case "butterfly": await chaseButterfly()
        case "zoomies": await zoomies()
        case "wish": await say(.food)
        case "dropother", "dropedge":
            // Picked up and let go on the other display, or half off this one's outer edge.
            let edge = UserDefaults.standard.string(forKey: "debugPetPlay") == "dropedge"
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard let self, let here = self.screen else { return }
                self.grab()
                if edge {
                    self.origin = CGPoint(x: here.frame.minX - Self.size * 0.7, y: here.frame.midY)
                } else if let there = NSScreen.screens.first(where: { $0 != here }) {
                    self.origin = CGPoint(x: there.frame.midX, y: there.frame.maxY - 300)
                }
                try? await Task.sleep(for: .seconds(0.6))
                self.release(dragged: true)
            }
        case "file":
            let url = URL(fileURLWithPath: UserDefaults.standard.string(forKey: "debugPetFile") ?? "/tmp/sample.png")
            request = .fetchFile(url, NSImage(contentsOf: url))
        case "speak":
            let title = Bundle.main.preferredLocalizations.first == "tr" ? "Tasarım toplantısı" : "Design review"
            request = .speak(String(localized: "Your meeting starts soon: \(title)"))
        case "grabfetch":
            // Picked up halfway through fetching the ball, carried up, let go.
            request = .fetch(.ball)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2.2))
                guard let self else { return }
                self.grab()
                for _ in 0..<20 {
                    try? await Task.sleep(for: .milliseconds(25))
                    self.origin.y += 15
                }
                try? await Task.sleep(for: .seconds(0.6))
                self.release(dragged: true)
            }
        default: break
        }
        #endif
        while !Task.isCancelled {
            if isHeld || filesHovering {
                await rest(0.2)
                continue
            }
            if isAirborne {
                await fall()
                continue
            }
            if needsLift {
                needsLift = false
                await leap(toY: floorY, x: centerX)
                continue
            }
            if panel?.isVisible == false || !isOnAScreen {
                panel?.orderFrontRegardless()
                await comeOut()
                continue
            }
            if let next = request {
                request = nil
                isBusy = true
                await handle(next)
                isBusy = false
                continue
            }
            if activity.nowPlaying?.isPlaying == true {
                // A new song: ears up, a hop, then back to dancing.
                let track = activity.nowPlaying?.trackKey
                if let lastTrack, track != lastTrack {
                    self.lastTrack = track
                    await hop(hearts: false)
                }
                lastTrack = track
                if look.animation != .music || !look.isPlaying { look.show(.music) }
                await rest(1)
                continue
            }
            let napping = PetLogic.isNapping(idleSeconds: PetBrain.idleSeconds())
            if napping {
                // Sleepy: sometimes he goes into the notch for his nap.
                if !wasNapping, PetLogic.wantsVisit(sinceLastVisit: Date().timeIntervalSince(lastVisit), napping: true, roll: .random(in: 0..<1)) {
                    lastVisit = Date()
                    await goHome(visit: true)
                    continue
                }
                wasNapping = true
                look.show(.sleep, loops: false)
                await rest(PetSheet.duration(of: .sleep))
                look.pause()
                await rest(PetLogic.pause(napping: true, roll: .random(in: 0..<1)))
                continue
            }
            if wasNapping {
                // You're back.
                wasNapping = false
                await hop(hearts: true)
                continue
            }
            if Date().timeIntervalSince(startedAt) > 120,
               let wish = activity.pasha.nextWish(idleSeconds: PetBrain.idleSeconds()) {
                await say(wish)
                continue
            }
            // Tired on a low battery: he naps more often, and yawns.
            if PetLogic.isTired(percent: activity.battery?.percent, pluggedIn: activity.battery?.isPluggedIn),
               Double.random(in: 0..<1) < 0.35 {
                look.show(.sleep)
                await rest(.random(in: 6...12))
                look.show(.idle, loops: true, playing: false)
                continue
            }
            // Now and then he pops into the notch for a while, of his own accord.
            if PetLogic.wantsVisit(sinceLastVisit: Date().timeIntervalSince(lastVisit), napping: false, roll: .random(in: 0..<1)) {
                lastVisit = Date()
                await goHome(visit: true)
                continue
            }
            switch PetLogic.move(roll: .random(in: 0..<1)) {
            case .walk:
                let range = walkRange
                var target = PetLogic.walkTarget(
                    from: origin.x, minX: range.lowerBound, maxX: range.upperBound,
                    distanceRoll: .random(in: 0..<1), leftward: Bool.random()
                )
                // Up on a window he mostly strolls along it; now and then off the end he goes.
                if let id = standingOn, Double.random(in: 0..<1) < 0.8,
                   let ledge = ledges.first(where: { $0.id == id && $0.minX <= centerX && centerX <= $0.maxX }) {
                    let low = ledge.minX - Self.size / 2 + 16, high = max(low, ledge.maxX - Self.size / 2 - 16)
                    target = min(max(target, low), high)
                }
                await go(to: target, running: false, interruptible: true)
                // Somewhere new: now and then a good sniff of it.
                if Double.random(in: 0..<1) < 0.3 { await moment(.sniff, cycles: 2) }
            case .fidget:
                // A scratch, a head tilt, a yawn, or just a fidget.
                if let pick = PetAnimation.moments.filter({ PetSheet.golden?.has($0) == true }).randomElement(),
                   Double.random(in: 0..<1) < 0.6 {
                    if pick == .headTilt { look.facesLeft = NSEvent.mouseLocation.x < centerX }
                    await moment(pick, cycles: pick == .scratch ? 2 : 1)
                } else {
                    look.show(.idle, loops: false)
                    await rest(PetSheet.duration(of: .idle))
                }
            case .sit:
                break
            case .zoomies:
                await zoomies()
            case .butterfly:
                await chaseButterfly()
            case .hop:
                // Up onto a window near enough, or just a hop on the spot.
                refreshLedges()
                if Bool.random(), let up = PetSurfaceLogic.jumpTarget(x: centerX, y: origin.y, in: ledges, petSize: Self.size) {
                    let x = PetSurfaceLogic.closest(centerX, in: up)
                    if abs(x - centerX) > 140 {
                        await go(to: clampX(x - Self.size / 2 + (x > centerX ? -110 : 110)), running: false, interruptible: true)
                    }
                    if !isHeld, !isAirborne { await leap(toY: up.y, x: x) }
                } else {
                    await pounce(height: .random(in: 36...70), forward: 0)
                }
            case .dance:
                // A happy wiggle, or now and then a trick of his own.
                if Double.random(in: 0..<1) < 0.25, await moment(.chaseTail, cycles: 3) {
                } else if Bool.random(), let trick = PetAnimation.tricks.randomElement() {
                    await perform(trick)
                } else {
                    look.show(.happy)
                    await rest(2.2)
                }
            case .snooze:
                await moment(.yawn, cycles: 1)
                look.show(.sleep)
                await rest(.random(in: 8...16))
                // Up again: a good stretch first.
                await moment(.stretch, cycles: 1)
            case .bow:
                look.facesLeft = NSEvent.mouseLocation.x < centerX
                look.show(.playBow)
                await rest(1.6)
            }
            look.show(.idle, loops: true, playing: false)
            await rest(PetLogic.pause(napping: false, roll: .random(in: 0..<1)))
        }
    }

    private func ask(_ next: Request) {
        guard !isHeld else { return }
        if case .goHome = next {} else { activity.pasha.played() }
        if next == .petted, isBusy || request != nil { return }
        request = next
    }

    private func handle(_ next: Request) async {
        switch next {
        case .petted:
            look.hearts += 1
            look.show(.happy)
            await rest(1.6, interruptible: false)
        case .files:
            await hop(hearts: true)
        case .ate:
            look.show(.eat)
            await rest(2.4, interruptible: false)
            await hop(hearts: true)
        case .comeHere:
            await follow(seconds: 7)
            await hop(hearts: true)
        case .treat:
            await fetchTreat()
        case .fetch(let toy):
            await playFetch(with: toy)
        case .trick(let trick):
            await perform(trick)
        case .goHome(let visit):
            await goHome(visit: visit)
        case .speak(let text):
            await say(text)
        case .fetchFile(let url, let picture):
            await fetchFile(url, picture: picture)
        case .charged:
            // Plugged in: wide awake again.
            await hop(hearts: true)
        }
        look.show(.idle, loops: true, playing: false)
    }

    /// Waits up to `seconds`, cut short by a notification (he startles), being picked up, a
    /// request, or music starting or stopping.
    private func rest(_ seconds: Double, interruptible: Bool = true) async {
        let musicAtStart = activity.nowPlaying?.isPlaying == true
        var left = seconds
        while left > 0, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(min(0.25, left)))
            left -= 0.25
            if isHeld || isAirborne || needsLift { return }
            guard interruptible else { continue }
            if request != nil { return }
            if (activity.nowPlaying?.isPlaying == true) != musicAtStart { return }
            if let id = newNotification() {
                lastNotification = id
                look.show(.alert, loops: false)
                try? await Task.sleep(for: .seconds(PetSheet.duration(of: .alert)))
                return
            }
        }
    }

    private func newNotification() -> String? {
        guard case .live(let item) = activity.ears, item.source == .notification, item.id != lastNotification else { return nil }
        return item.id
    }

    /// Walks or runs along the floor to `target` (the window's left edge), carrying `toy` in
    /// his mouth if given.
    private func go(to target: CGFloat, running: Bool, interruptible: Bool, carrying toy: PetToy? = nil,
                    boost: CGFloat = 1, keepToyVisible: Bool = false) async {
        // Tired on a low battery: slower.
        let tired = PetLogic.isTired(percent: activity.battery?.percent, pluggedIn: activity.battery?.isPluggedIn)
        let speed = (running ? PetLogic.runSpeed : PetLogic.walkSpeed) * boost * (tired ? 0.6 : 1)
        look.facesLeft = target < origin.x
        // The carry pictures have the ball in his mouth; anything else stays its own window.
        let drawsBall = toy?.kind == .ball && sheet?.has(.carry) == true && !keepToyVisible
        look.show(drawsBall ? .carry : (running ? .run : .walk))
        toy?.isHidden = drawsBall
        while abs(origin.x - target) > 1, !Task.isCancelled, !isHeld, !isAirborne, !filesHovering {
            let move = min(speed * (await frame()), abs(target - origin.x))
            origin.x += target < origin.x ? -move : move
            // Walked off the end of a window top: down he goes, then on his way.
            if ground < origin.y - 1 {
                await fall()
                if isHeld || Task.isCancelled { break }
                look.facesLeft = target < origin.x
                look.show(drawsBall ? .carry : (running ? .run : .walk))
            }
            if let toy { toy.center = mouth }
            if interruptible, request != nil || newNotification() != nil || activity.nowPlaying?.isPlaying == true { break }
        }
        look.pause()
    }

    private func hop(hearts: Bool) async {
        if hearts { look.hearts += 1 }
        look.show(.alert, loops: false)
        await rest(PetSheet.duration(of: .alert) + 0.2, interruptible: false)
    }

    /// Waits while he's held or files hover over him, and lets him land if he was dropped.
    private func settle() async {
        while !Task.isCancelled, isHeld || isAirborne || filesHovering {
            if isAirborne, !isHeld {
                await fall()
            } else {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// Gets to `target()` (worked out again each try) even if he's picked up on the way: he
    /// waits to be put down, lands, and carries on.
    private func reach(_ target: () -> CGFloat, running: Bool, carrying toy: PetToy? = nil) async {
        for _ in 0..<6 {
            let goal = clampX(target())
            await go(to: goal, running: running, interruptible: false, carrying: toy)
            if abs(origin.x - goal) <= 1 || Task.isCancelled { return }
            await settle()
        }
    }

    private func fall() async {
        refreshLedges()
        look.show(.held)
        look.grounded = false
        var speed: CGFloat = 0
        var landed = false
        while !Task.isCancelled, !isHeld {
            let next = PetLogic.fall(y: origin.y, speed: speed, ground: ground, dt: await frame())
            origin.y = next.y
            speed = next.speed
            if next.landed {
                landed = true
                break
            }
        }
        isAirborne = isHeld
        look.show(.idle, loops: true, playing: false)
        if landed { land() }
        noteFooting()
    }

    /// One of his own little moments, where he stands; false (and nothing) when the art
    /// doesn't have it yet, so a stand-in never plays in its place.
    @discardableResult
    private func moment(_ animation: PetAnimation, cycles: Int) async -> Bool {
        guard PetSheet.golden?.has(animation) == true else { return false }
        look.show(animation, loops: cycles > 1)
        await rest(PetSheet.duration(of: animation) * Double(cycles))
        look.show(.idle, loops: true, playing: false)
        return true
    }

    /// A jump to height `y` with his middle at `x` (up onto a window, or the Dock that came
    /// up under him). He lands on whatever's under him on the way down, so a miss is a fall.
    private func leap(toY y: CGFloat, x: CGFloat) async {
        refreshLedges()
        let rise = max(0, y - origin.y)
        let launch = PetLogic.leapSpeed(height: rise + 28)
        let g = PetLogic.gravity
        let airtime = (launch + max(0, launch * launch - 2 * g * rise).squareRoot()) / g
        let vx = airtime > 0 ? (x - centerX) / airtime : 0
        if abs(vx) > 1 { look.facesLeft = vx < 0 }
        look.show(.jump, playing: false)
        look.frame = 0
        try? await Task.sleep(for: .seconds(0.16))
        isAirborne = true
        look.grounded = false
        var speed = launch
        while !Task.isCancelled, !isHeld {
            let step = await frame()
            speed -= g * step
            origin.x = clampX(origin.x + vx * step)
            let next = origin.y + speed * step
            if speed < 0, next <= ground {
                origin.y = ground
                break
            }
            origin.y = next
            look.frame = PetLogic.leapFrame(speed: speed, launch: launch)
        }
        isAirborne = isHeld
        look.frame = 0
        land()
        noteFooting()
        try? await Task.sleep(for: .seconds(0.1))
        look.show(.idle, loops: true, playing: false)
    }

    /// Feet back on the ground: a quick squash that springs back, and his shadow under him.
    private func land() {
        look.grounded = true
        look.squash = 0.84
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { look.squash = 1 }
    }

    // MARK: - On his own

    private func clampX(_ x: CGFloat) -> CGFloat {
        let range = walkRange
        return min(max(x, range.lowerBound), range.upperBound)
    }

    /// Dashes back and forth a few times.
    private func zoomies() async {
        for _ in 0..<Int.random(in: 3...5) {
            let way: CGFloat = Bool.random() ? 1 : -1
            let target = clampX(origin.x + way * .random(in: 120...300))
            await go(to: target, running: true, interruptible: true, boost: 1.4)
            if request != nil || isHeld { return }
        }
    }

    /// A leap of `height` points, `forward` points along (0 hops on the spot). The jump
    /// pictures follow the leap itself: crouched before, launching on the way up, stretched
    /// at the top, tucked coming down, crouched again on landing.
    private func pounce(height: CGFloat, forward: CGFloat) async {
        // Only off solid ground: let go of in mid-air, he falls instead.
        guard !isHeld, !isAirborne else { return }
        let floor = origin.y
        let launch = PetLogic.leapSpeed(height: height)
        let airtime = 2 * launch / PetLogic.gravity
        let vx = airtime > 0 ? forward / airtime : 0
        if forward != 0 { look.facesLeft = forward < 0 }
        look.show(.jump, playing: false)
        look.frame = 0
        try? await Task.sleep(for: .seconds(0.14))
        look.grounded = false
        var speed = launch
        repeat {
            let step = await frame()
            guard !Task.isCancelled, !isHeld else { return }
            speed -= PetLogic.gravity * step
            origin.y = max(floor, origin.y + speed * step)
            origin.x = clampX(origin.x + vx * step)
            look.frame = PetLogic.leapFrame(speed: speed, launch: launch)
        } while origin.y > floor
        look.frame = 0
        land()
        try? await Task.sleep(for: .seconds(0.1))
        look.show(.idle, loops: true, playing: false)
    }

    /// A butterfly flutters by; he chases it, jumping at it, until it flies off.
    private func chaseButterfly() async {
        // Picked up at any point (even put straight back down in the air): the chase is off,
        // and the main loop lets him fall.
        let grabsAtStart = grabs
        var interrupted: Bool { isHeld || isAirborne || Task.isCancelled || grabs != grabsAtStart }
        let way: CGFloat = centerX < (walkRange.lowerBound + walkRange.upperBound) / 2 ? 1 : -1
        let butterfly = PetToy(kind: .butterfly, center: CGPoint(x: centerX - way * 120, y: ground + Self.size * 1.4))
        defer { butterfly.remove() }
        await butterfly.flutter(to: CGPoint(x: centerX + way * 30, y: ground + Self.size * 1.2), seconds: 1.4)
        if interrupted { return }
        look.facesLeft = way < 0
        look.show(.alert, loops: false)
        await rest(0.6, interruptible: false)
        for _ in 0..<3 {
            if interrupted { return }
            // It flits on ahead; he runs after it and stops a pounce away.
            let target = CGPoint(x: clampX(butterfly.center.x + way * .random(in: 140...240)) + Self.size / 2,
                                 y: ground + Self.size * .random(in: 0.9...1.15))
            let flight = Task { await butterfly.flutter(to: target, seconds: 1.1) }
            await go(to: clampX(target.x - Self.size / 2 - way * 80), running: true, interruptible: false)
            await withTaskCancellationHandler { await flight.value } onCancel: { flight.cancel() }
            if interrupted { return }
            // He pounces; it darts up out of reach just in time.
            let dodge = Task {
                try? await Task.sleep(for: .seconds(0.2))
                await butterfly.flutter(to: CGPoint(x: target.x + way * 70, y: target.y + 80), seconds: 0.7)
            }
            await pounce(height: 64, forward: way * 70)
            await withTaskCancellationHandler { await dodge.value } onCancel: { dodge.cancel() }
            if interrupted { return }
        }
        if interrupted { return }
        let top = screen?.visibleFrame.maxY ?? ground + 600
        let away = Task { await butterfly.flutter(to: CGPoint(x: butterfly.center.x + way * 260, y: top + 40), seconds: 2) }
        look.show(.playBow, loops: false)
        await rest(1.4, interruptible: false)
        await withTaskCancellationHandler { await away.value } onCancel: { away.cancel() }
    }

    // MARK: - Wishes

    /// Says what he'd like in a bubble for a few seconds; a click on it gives it to him.
    private func say(_ wish: PetLogic.Wish) async {
        await say(PetLogic.text(for: wish)) { [weak self] in self?.grant(wish) }
    }

    /// Says `text` in a bubble for a few seconds; `onTap` runs if you click it.
    private func say(_ text: String, onTap: (() -> Void)? = nil) async {
        look.facesLeft = false
        look.show(.alert, loops: false)
        let bubble = PetBubble(text: text) { [weak self] in
            if let onTap { onTap() } else {
                self?.bubble?.close()
                self?.ask(.petted)
            }
        }
        self.bubble = bubble
        var left = 7.0
        while left > 0, !Task.isCancelled, !isHeld, request == nil {
            bubble.place(above: CGPoint(x: centerX, y: origin.y + Self.size * 0.92))
            try? await Task.sleep(for: .seconds(0.1))
            left -= 0.1
        }
        bubble.close()
        self.bubble = nil
    }

    private func grant(_ wish: PetLogic.Wish) {
        bubble?.close()
        bubble = nil
        switch wish {
        case .food:
            activity.pasha.fillFood()
            request = .ate
        case .water:
            activity.pasha.fillWater()
            request = .ate
        case .play:
            ask(.fetch(.ball))
        case .rest:
            ask(.petted)
        }
    }

    // MARK: - Fetching files

    /// A new screenshot or download lands nearby; he runs to it, picks it up, takes it to
    /// under the notch and it goes up onto the Shelf.
    private func fetchFile(_ url: URL, picture: NSImage?) async {
        let range = walkRange
        let way: CGFloat = origin.x + 260 > range.upperBound ? -1 : 1
        let top = (screen?.visibleFrame.maxY ?? origin.y + 400) - PetToy.size
        let file = PetToy(kind: .file, center: CGPoint(x: clampX(origin.x + way * .random(in: 160...300)) + Self.size / 2, y: top), picture: picture)
        look.facesLeft = way < 0
        look.show(.alert, loops: false)
        await file.toss(vx: 0, vy: 0, ground: floorY, minX: range.lowerBound, maxX: range.upperBound + Self.size)
        await reach({ file.center.x - (file.center.x < self.centerX ? Self.size * 0.15 : Self.size * 0.85) }, running: true)
        guard !Task.isCancelled else {
            file.remove()
            return
        }
        // In his mouth to under the notch: a plain walk, the file held in front of him.
        let under = clampX((activity.notchRect?.midX ?? (screen?.frame.midX ?? centerX)) - Self.size / 2)
        look.facesLeft = under < origin.x
        file.isHidden = false
        await go(to: under, running: true, interruptible: false, carrying: file, keepToyVisible: true)
        file.isHidden = false
        look.facesLeft = false
        look.show(.alert, loops: false)
        // Up it goes, onto the Shelf.
        if let door {
            await file.flutter(to: CGPoint(x: door.x, y: door.y + 20), seconds: 0.8)
        }
        file.remove()
        activity.shelf.add([url])
        let text = String(localized: "Pasha took the file to the Shelf")
        activity.live.handle(.say(text: text))
        await hop(hearts: true)
    }

    // MARK: - Games

    /// Runs after the pointer along the floor for a while.
    private func follow(seconds: Double) async {
        var left = seconds
        while left > 0, !Task.isCancelled, !isHeld, !isAirborne {
            let step = await frame()
            left -= Double(step)
            let range = walkRange
            let target = min(max(NSEvent.mouseLocation.x - Self.size / 2, range.lowerBound), range.upperBound)
            let distance = target - origin.x
            if abs(distance) < 6 {
                if look.isPlaying { look.show(.idle, loops: true, playing: false) }
                continue
            }
            look.facesLeft = distance < 0
            if look.animation != .run || !look.isPlaying { look.show(.run) }
            origin.x += (distance < 0 ? -1 : 1) * min(PetLogic.runSpeed * step, abs(distance))
        }
    }

    /// A bone drops from the top of the screen a little way off; he runs over and eats it.
    private func fetchTreat() async {
        let range = walkRange
        let offset = CGFloat.random(in: 160...420)
        let side: CGFloat = origin.x + offset > range.upperBound ? -1 : (origin.x - offset < range.lowerBound ? 1 : (Bool.random() ? 1 : -1))
        let x = min(max(centerX + side * offset, range.lowerBound + Self.size / 2), range.upperBound + Self.size / 2)
        let top = (screen?.visibleFrame.maxY ?? origin.y + 400) - PetToy.size
        let treat = PetToy(kind: .treat, center: CGPoint(x: x, y: top))
        look.show(.playBow, loops: false)
        await treat.toss(vx: 0, vy: 0, ground: floorY, minX: range.lowerBound, maxX: range.upperBound + Self.size)
        await reach({ treat.center.x - (treat.center.x < self.centerX ? Self.size * 0.2 : Self.size * 0.8) }, running: true)
        guard !Task.isCancelled else {
            treat.remove()
            return
        }
        look.facesLeft = treat.center.x < centerX
        treat.remove()
        look.hearts += 1
        look.show(.eat)
        await rest(1.8, interruptible: false)
        await hop(hearts: true)
    }

    /// He throws... you throw the ball; he chases it and brings it back.
    /// A trick, on the spot.
    private func perform(_ trick: PetAnimation) async {
        look.facesLeft = false
        look.show(trick, loops: trick.trickCycles > 1)
        await rest(PetSheet.duration(of: trick) * Double(trick.trickCycles), interruptible: false)
    }

    private func playFetch(with toy: PetPlaything) async {
        let range = walkRange
        let start = origin.x
        look.show(.playBow, loops: false)
        await rest(0.6, interruptible: false)
        // A random way and strength: it lands somewhere new each time.
        let throwing = PetLogic.throwSpeed(
            roomLeft: origin.x - range.lowerBound, roomRight: range.upperBound - origin.x,
            wayRoll: .random(in: 0..<1), strengthRoll: .random(in: 0..<1), liftRoll: .random(in: 0..<1)
        )
        let ball = PetToy(kind: toy == .ball ? .ball : .toy(toy), center: CGPoint(x: centerX, y: origin.y + Self.size * 0.9))
        look.facesLeft = throwing.vx < 0
        look.show(.alert, loops: false)
        await ball.toss(vx: throwing.vx, vy: throwing.vy,
                        ground: floorY, minX: range.lowerBound, maxX: range.upperBound + Self.size)
        await reach({ ball.center.x - (ball.center.x < self.centerX ? Self.size * 0.1 : Self.size * 0.9) }, running: true)
        guard !Task.isCancelled else {
            ball.remove()
            return
        }
        look.facesLeft = start < origin.x
        await reach({ start }, running: false, carrying: ball)
        ball.isHidden = false
        look.facesLeft = false
        await ball.toss(vx: 0, vy: 0, ground: floorY, minX: range.lowerBound, maxX: range.upperBound + Self.size)
        await hop(hearts: true)
        ball.remove()
    }

    /// Runs to the notch, leaps up into it and lives there from then on.
    private func goHome(visit: Bool = false) async {
        guard let main = notchScreen else { return }
        if screen != main {
            // On another display: he runs off its edge towards the notch's screen, and comes
            // in from that side.
            let fromLeft = centerX < main.frame.midX
            await reach({ fromLeft ? self.walkRange.upperBound : self.walkRange.lowerBound }, running: true)
            origin = CGPoint(x: fromLeft ? main.visibleFrame.minX : main.visibleFrame.maxX - Self.size, y: main.visibleFrame.minY)
        }
        // Where he's headed: the middle of his garden if his tab is open, else his seat
        // under the closed notch. Looked at again on arrival: the notch may have changed.
        let care = activity.pasha
        let underX: CGFloat = if activity.notchIsOpen, let spot = care.gardenSpot {
            spot.midX - Self.size / 2
        } else {
            seat?.origin.x ?? main.frame.midX - Self.size / 2
        }
        await go(to: clampX(underX), running: true, interruptible: false)
        look.show(.playBow, loops: false)
        await rest(0.5, interruptible: false)
        guard let door else { return }
        look.facesLeft = false
        look.balloon = true
        look.show(.held)
        await rest(0.5, interruptible: false)
        // A balloon carries him up to just under the notch, open or closed...
        let openSpot = activity.notchIsOpen ? care.gardenSpot : nil
        panel?.level = openSpot == nil ? Self.seatLevel : .floating
        let top = (openSpot.map { _ in care.gardenBottom ?? door.y - 300 } ?? seat?.origin.y ?? door.y) - Self.size * 0.95
        await float(toY: top, seconds: PetLogic.floatSeconds(distance: top - origin.y))
        guard !Task.isCancelled, !isHeld else {
            look.balloon = false
            panel?.level = .floating
            return
        }
        // ...lets the balloon go, and settles into his place.
        look.balloon = false
        letGoOfBalloon(backTo: door, seconds: 0.5)
        look.show(.idle, playing: false)
        panel?.level = Self.seatLevel
        if activity.notchIsOpen, let spot = care.gardenSpot {
            // Up into the middle of his garden, the size he is there.
            await glide(to: CGPoint(x: spot.midX - Self.size / 2, y: spot.minY), scale: spot.height / Self.size, seconds: 0.5)
            handingOver = true
        } else if !activity.notchIsOpen, let seat {
            await glide(to: seat.origin, scale: seat.scale, seconds: 0.5)
            handingOver = true
        } else {
            // The notch is open on another tab: in behind it.
            panel?.level = Self.doorwayLevel
            await float(toY: door.y + 4, seconds: 0.6)
            panel?.orderOut(nil)
        }
        if visit {
            var length = PetLogic.visitLength(roll: .random(in: 0..<1))
            #if DEBUG
            let short = UserDefaults.standard.double(forKey: "debugVisitSeconds")
            if short > 0 { length = short }
            #endif
            let until = Date().addingTimeInterval(length)
            UserDefaults.standard.set(until.timeIntervalSince1970, forKey: SettingsKey.petVisitUntil)
        } else {
            UserDefaults.standard.removeObject(forKey: SettingsKey.petVisitUntil)
            UserDefaults.standard.set(PetHome.notch.rawValue, forKey: SettingsKey.petHome)
        }
        // Settings normally move him into the notch now. If he's still out here (a setting
        // can't change), he drops back down rather than vanishing.
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled else { return }
        panel?.orderFrontRegardless()
        await comeOut()
    }

    // MARK: - Mouse and files

    private func grab() {
        grabs += 1
        isHeld = true
        look.isHeld = true
        look.show(.held)
    }

    private func release(dragged: Bool) {
        isHeld = false
        look.isHeld = false
        // Dropped half off a display's edge: onto that display, not sent back out of the notch.
        origin.x = clampX(origin.x)
        // Dropped on the Dock: back up onto the floor, not walking behind it.
        refreshLedges()
        if origin.y < floorY { origin.y = floorY }
        isAirborne = origin.y > ground + 0.5
        if !isAirborne { noteFooting() }
        if !isAirborne { look.show(.idle, loops: true, playing: false) }
        // A click without a drag is a pat.
        if !dragged, !isAirborne { ask(.petted) }
    }

    private func filesHover(_ hovering: Bool) {
        filesHovering = hovering
        look.show(hovering ? .playBow : .idle, loops: hovering, playing: hovering)
    }

    private func takeToShelf(_ urls: [URL]) {
        activity.shelf.add(urls)
        let text = urls.count == 1
            ? String(localized: "Pasha took the file to the Shelf")
            : String(localized: "Pasha took the files to the Shelf")
        activity.live.handle(.say(text: text))
        request = .files
    }

    private func showMenu(event: NSEvent, in view: NSView) {
        let menu = NSMenu()
        let title = NSMenuItem(title: Self.name, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(PetMenuItem(String(localized: "Give a treat")) { [weak self] in self?.ask(.treat) })
        menu.addItem(PetMenuItem(String(localized: "Throw the ball")) { [weak self] in self?.ask(.fetch(.ball)) })
        let toys = NSMenuItem(title: String(localized: "Play with"), action: nil, keyEquivalent: "")
        toys.submenu = NSMenu()
        for toy in PetPlaything.allCases {
            toys.submenu?.addItem(PetMenuItem(toy.title) { [weak self] in self?.ask(.fetch(toy)) })
        }
        menu.addItem(toys)
        let tricks = NSMenuItem(title: String(localized: "Tricks"), action: nil, keyEquivalent: "")
        tricks.submenu = NSMenu()
        for trick in PetAnimation.tricks {
            tricks.submenu?.addItem(PetMenuItem(trick.trickTitle) { [weak self] in self?.ask(.trick(trick)) })
        }
        menu.addItem(tricks)
        menu.addItem(PetMenuItem(String(localized: "Come here")) { [weak self] in self?.ask(.comeHere) })
        menu.addItem(.separator())
        menu.addItem(PetMenuItem(String(localized: "Send to the notch")) { [weak self] in self?.ask(.goHome(visit: false)) })
        menu.addItem(PetMenuItem(String(localized: "Hide Pasha")) {
            UserDefaults.standard.set(false, forKey: SettingsKey.petEnabled)
        })
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}
