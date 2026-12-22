import AppKit
import SwiftUI

/// Pasha's errands and games: files, treats, tricks, the ball, and the way home.
extension RoamingPet {
    // MARK: - Fetching files

    /// A new screenshot or download lands nearby; he runs to it, picks it up, takes it to
    /// under the notch and it goes up onto the Shelf.
    func fetchFile(_ url: URL, picture: NSImage?) async {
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
    func follow(seconds: Double) async {
        var left = seconds
        while left > 0, !Task.isCancelled, !isHeld, !isAirborne {
            let step = await frame()
            left -= Double(step)
            let range = walkRange
            let target = min(max(NSEvent.mouseLocation.x - Self.size / 2, range.lowerBound), range.upperBound)
            let distance = target - origin.x
            // Once there he waits until it's a few steps off, not up again for every nudge.
            if abs(distance) < (look.animation == .run ? 6 : 24) {
                if look.isPlaying { look.show(.idle, loops: true, playing: false) }
                continue
            }
            look.facesLeft = distance < 0
            if look.animation != .run || !look.isPlaying {
                look.show(.run, rate: PetLogic.gaitRate(.run, speed: PetLogic.runSpeed, height: Self.size))
            }
            origin.x += (distance < 0 ? -1 : 1) * min(PetLogic.runSpeed * step, abs(distance))
        }
    }

    /// A bone drops from the top of the screen a little way off; he runs over and eats it.
    func fetchTreat() async {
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
    func perform(_ trick: PetAnimation) async {
        look.facesLeft = false
        look.show(trick, loops: trick.trickCycles > 1)
        await rest(PetSheet.duration(of: trick) * Double(trick.trickCycles), interruptible: false)
    }

    func playFetch(with toy: PetPlaything) async {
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
    func goHome(visit: Bool = false) async {
        // Once he's in, `stop` lets the notch go, after the little Pasha has taken over.
        defer { if !handingOver { activity.petIsArriving = false } }
        let care = activity.pasha
        // A notch that follows the pointer can change display while he runs: then he runs after
        // it, and it waits for him there.
        for _ in 0..<2 {
            await runUnderNotch()
            activity.petIsArriving = true
            if screen == notchScreen { break }
        }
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
        activity.petIsArriving = false
        panel?.orderFrontRegardless()
        await comeOut()
    }

    /// Runs to below the notch, from another display too.
    private func runUnderNotch() async {
        guard var main = notchScreen else { return }
        if screen != main {
            // On another display: he runs off its edge towards the notch's screen, and comes
            // in from that side.
            let fromLeft = centerX < main.frame.midX
            await reach({ fromLeft ? self.walkRange.upperBound : self.walkRange.lowerBound }, running: true)
            // The notch may have come to his display meanwhile: then he's there already.
            main = notchScreen ?? main
            if screen != main {
                origin = CGPoint(x: fromLeft ? main.visibleFrame.minX : main.visibleFrame.maxX - Self.size, y: main.visibleFrame.minY)
            }
        }
        // Where he's headed: the middle of his garden if his tab is open, else his seat
        // under the closed notch. Looked at again on arrival: the notch may have changed.
        let underX: CGFloat = if activity.notchIsOpen, let spot = activity.pasha.gardenSpot {
            spot.midX - Self.size / 2
        } else {
            seat?.origin.x ?? main.frame.midX - Self.size / 2
        }
        await go(to: clampX(underX), running: true, interruptible: false)
    }
}
