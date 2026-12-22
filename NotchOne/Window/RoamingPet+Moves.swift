import AppKit
import SwiftUI

/// How Pasha gets about: walking, hopping, falling, leaping and landing.
extension RoamingPet {
    /// Walks or runs along the floor to `target` (the window's left edge), carrying `toy` in
    /// his mouth if given.
    func go(to target: CGFloat, running: Bool, interruptible: Bool, carrying toy: PetToy? = nil,
                    boost: CGFloat = 1, keepToyVisible: Bool = false) async {
        // Tired on a low battery: slower.
        let tired = PetLogic.isTired(percent: activity.battery?.percent, pluggedIn: activity.battery?.isPluggedIn)
        let speed = (running ? PetLogic.runSpeed : PetLogic.walkSpeed) * boost * (tired ? 0.6 : 1)
        look.facesLeft = target < origin.x
        // The carry pictures have the ball in his mouth; anything else stays its own window.
        let drawsBall = toy?.kind == .ball && sheet?.has(.carry) == true && !keepToyVisible
        let gait: PetAnimation = drawsBall ? .carry : (running ? .run : .walk)
        let rate = PetLogic.gaitRate(gait, speed: speed, height: Self.size)
        look.show(gait, rate: rate)
        toy?.isHidden = drawsBall
        while abs(origin.x - target) > 1, !Task.isCancelled, !isHeld, !isAirborne, !filesHovering {
            let move = min(speed * (await frame()), abs(target - origin.x))
            origin.x += target < origin.x ? -move : move
            // Walked off the end of a window top: down he goes, then on his way.
            if ground < origin.y - 1 {
                await fall()
                if isHeld || Task.isCancelled { break }
                look.facesLeft = target < origin.x
                if look.animation != gait || !look.isPlaying { look.show(gait, rate: rate) }
            }
            if let toy { toy.center = mouth }
            if interruptible, request != nil || newNotification() != nil || activity.nowPlaying?.isPlaying == true { break }
        }
        look.pause()
    }

    func hop(hearts: Bool) async {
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
    func reach(_ target: () -> CGFloat, running: Bool, carrying toy: PetToy? = nil) async {
        for _ in 0..<6 {
            let goal = clampX(target())
            await go(to: goal, running: running, interruptible: false, carrying: toy)
            if abs(origin.x - goal) <= 1 || Task.isCancelled { return }
            await settle()
        }
    }

    func fall() async {
        refreshLedges()
        // A step down (a window's edge, the floor a few points lower) he takes as he is.
        let isStep = look.animation != .held && origin.y - ground < 14
        if !isStep {
            look.show(.held)
            look.grounded = false
        }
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
        if !isStep {
            look.show(.idle, loops: true, playing: false)
            if landed { land() }
        }
        noteFooting()
    }

    /// One of his own little moments, where he stands; false (and nothing) when the art
    /// doesn't have it yet, so a stand-in never plays in its place.
    @discardableResult
    func moment(_ animation: PetAnimation, cycles: Int) async -> Bool {
        guard PetSheet.golden?.has(animation) == true else { return false }
        look.show(animation, loops: cycles > 1)
        await rest(PetSheet.duration(of: animation) * Double(cycles))
        look.show(.idle, loops: true, playing: false)
        return true
    }

    /// Down on his belly with his eyes closing, before a sleep; nothing when he's down already.
    /// False when something came up meanwhile (a notification, music, a hand): no sleep then.
    func lieDown() async -> Bool {
        guard look.animation.stance != .lying, sheet?.has(.lieDown) == true else { return true }
        look.show(.lieDown, loops: false)
        let began = Date()
        let seconds = PetSheet.duration(of: .lieDown)
        await rest(seconds)
        return look.animation == .lieDown && Date().timeIntervalSince(began) > seconds - 0.1 && !isHeld && !isAirborne
    }

    /// A jump to height `y` with his middle at `x` (up onto a window, or the Dock that came
    /// up under him). He lands on whatever's under him on the way down, so a miss is a fall.
    func leap(toY y: CGFloat, x: CGFloat) async {
        refreshLedges()
        let rise = max(0, y - origin.y)
        let launch = PetLogic.leapSpeed(height: rise + 28)
        let g = PetLogic.gravity
        let airtime = (launch + max(0, launch * launch - 2 * g * rise).squareRoot()) / g
        let vx = airtime > 0 ? (x - centerX) / airtime : 0
        if abs(vx) > 1 { look.facesLeft = vx < 0 }
        look.show(.jump, playing: false)
        look.phase = 0
        let grabsBefore = grabs
        try? await Task.sleep(for: .seconds(0.16))
        // Picked up meanwhile, even for an instant.
        guard !isHeld, grabs == grabsBefore else { return }
        isAirborne = true
        look.grounded = false
        var speed = launch
        while !Task.isCancelled, !isHeld {
            let step = await frame()
            // Picked up meanwhile: he dangles from the pointer now.
            guard !isHeld else { return }
            speed -= g * step
            origin.x = clampX(origin.x + vx * step)
            let next = origin.y + speed * step
            if speed < 0, next <= ground {
                origin.y = ground
                break
            }
            origin.y = next
            look.phase = PetLogic.leapPhase(speed: speed, launch: launch)
        }
        isAirborne = false
        look.phase = 1
        land()
        noteFooting()
        try? await Task.sleep(for: .seconds(0.1))
        look.show(.idle, loops: true, playing: false)
    }

    /// Feet back on the ground: a quick squash that springs back, and his shadow under him.
    func land() {
        look.grounded = true
        guard !Motion.isReduced else { return }
        look.squash = 0.84
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { look.squash = 1 }
    }
}
