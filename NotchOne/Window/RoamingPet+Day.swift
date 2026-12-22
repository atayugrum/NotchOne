import AppKit
import SwiftUI

/// How Pasha spends his day: what he does next, what you ask of him, his own little moments
/// and what he wishes for.
extension RoamingPet {
    // MARK: - His day

    func live() async {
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
                if let lastTrack, track != lastTrack, !Motion.isReduced {
                    self.lastTrack = track
                    await hop(hearts: false)
                }
                lastTrack = track
                // With Reduce Motion he listens rather than dances.
                let dances = !Motion.isReduced
                if look.animation != .music || look.isPlaying != dances { look.show(.music, playing: dances) }
                await rest(1)
                continue
            }
            let napping = PetLogic.isNapping(idleSeconds: PetBrain.idleSeconds())
            if napping {
                // Sleepy: sometimes he goes into the notch for his nap.
                if !wasNapping, !Motion.isReduced, PetLogic.wantsVisit(sinceLastVisit: Date().timeIntervalSince(lastVisit), napping: true, roll: .random(in: 0..<1)) {
                    lastVisit = Date()
                    await goHome(visit: true)
                    continue
                }
                wasNapping = true
                guard await lieDown() else { continue }
                look.show(.sleep, loops: false)
                await rest(PetSheet.duration(of: .sleep))
                look.pause()
                await rest(PetLogic.pause(napping: true, roll: .random(in: 0..<1)))
                continue
            }
            if wasNapping {
                // You're back.
                wasNapping = false
                if !Motion.isReduced { await hop(hearts: true) }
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
                guard await lieDown() else { continue }
                look.show(.sleep)
                await rest(.random(in: 6...12))
                look.show(.idle, loops: true, playing: false)
                continue
            }
            // Now and then he pops into the notch for a while, of his own accord.
            if !Motion.isReduced, PetLogic.wantsVisit(sinceLastVisit: Date().timeIntervalSince(lastVisit), napping: false, roll: .random(in: 0..<1)) {
                lastVisit = Date()
                await goHome(visit: true)
                continue
            }
            let move = PetLogic.move(roll: .random(in: 0..<1))
            switch Motion.isReduced ? PetLogic.calm(move) : move {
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
                guard await lieDown() else { continue }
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

    func ask(_ next: Request) {
        guard !isHeld else { return }
        if case .goHome = next {} else { activity.pasha.played() }
        if next == .petted, isBusy || request != nil { return }
        request = next
    }

    func handle(_ next: Request) async {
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
    func rest(_ seconds: Double, interruptible: Bool = true) async {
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

    func newNotification() -> String? {
        guard case .live(let item) = activity.ears, item.source == .notification, item.id != lastNotification else { return nil }
        return item.id
    }

    // MARK: - On his own

    func clampX(_ x: CGFloat) -> CGFloat {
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
    /// pictures follow the leap itself: crouched before, launching and stretched on the way
    /// up, tucked over the top, reaching down, crouched again on landing.
    private func pounce(height: CGFloat, forward: CGFloat) async {
        // Only off solid ground: let go of in mid-air, he falls instead.
        guard !isHeld, !isAirborne else { return }
        let floor = origin.y
        let launch = PetLogic.leapSpeed(height: height)
        let airtime = 2 * launch / PetLogic.gravity
        let vx = airtime > 0 ? forward / airtime : 0
        if forward != 0 { look.facesLeft = forward < 0 }
        look.show(.jump, playing: false)
        look.phase = 0
        let grabsBefore = grabs
        try? await Task.sleep(for: .seconds(0.14))
        // Picked up meanwhile, even for an instant.
        guard !isHeld, grabs == grabsBefore else { return }
        look.grounded = false
        var speed = launch
        repeat {
            let step = await frame()
            guard !Task.isCancelled, !isHeld else { return }
            speed -= PetLogic.gravity * step
            origin.y = max(floor, origin.y + speed * step)
            origin.x = clampX(origin.x + vx * step)
            look.phase = PetLogic.leapPhase(speed: speed, launch: launch)
        } while origin.y > floor
        look.phase = 1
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
    func say(_ wish: PetLogic.Wish) async {
        await say(PetLogic.text(for: wish)) { [weak self] in self?.grant(wish) }
    }

    /// Says `text` in a bubble for a few seconds; `onTap` runs if you click it.
    func say(_ text: String, onTap: (() -> Void)? = nil) async {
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
}
