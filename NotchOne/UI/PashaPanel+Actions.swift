import AppKit
import SwiftUI

/// What Pasha does in his corner: walks, eats, plays, does tricks, naps and potters about.
extension PashaPanel {
    // MARK: - What he does

    func show(_ next: PetAnimation, loops: Bool = true, playing: Bool = true, rate: Double = 1) {
        animation = next
        self.rate = rate
        self.loops = loops
        started = Date()
        isPlaying = playing
    }

    /// Runs one thing at a time: a new one stops the last where he is. He wakes up or comes
    /// out of his house first, unless `keepingRest` (picking a nap back up).
    func run(keepingRest: Bool = false, _ work: @escaping @MainActor () async -> Void) {
        action?.cancel()
        stopWalking()
        if !keepingRest {
            care.napUntil = nil
            care.insideUntil = nil
        }
        generation += 1
        let mine = generation
        busy = true
        action = Task { @MainActor in
            defer { if generation == mine { busy = false } }
            if !keepingRest, inHouse { await leaveHouse() }
            await work()
            guard !Task.isCancelled else { return }
            show(.idle, playing: false)
        }
    }

    /// Back to standing in the middle, nothing going on.
    func reset() {
        action?.cancel()
        action = nil
        walk = nil
        busy = false
        inHouse = false
        onBed = false
        spot = .middle
        show(.idle, playing: false)
    }

    /// Picks up a nap or a visit to his house that was going on when the notch closed.
    func resume() {
        guard isHome else { return }
        let now = Date()
        if let until = care.napUntil, until > now {
            spot = .bed
            onBed = true
            show(.sleep)
            run(keepingRest: true) {
                await wait(until.timeIntervalSince(Date()))
                guard !Task.isCancelled else { return }
                care.napUntil = nil
                await go(to: .middle, running: false)
            }
        } else if let until = care.insideUntil, until > now {
            spot = .door
            inHouse = true
            run(keepingRest: true) {
                await wait(until.timeIntervalSince(Date()))
                guard !Task.isCancelled else { return }
                care.insideUntil = nil
                await leaveHouse()
                await go(to: .middle, running: false)
            }
        }
    }

    /// Where he is right now, partway through a walk included.
    private func currentX() -> CGFloat {
        walk?.x(at: Date()) ?? layout.pashaX(spot)
    }

    /// Stops a walk at the point he has reached, without sliding on.
    private func stopWalking() {
        guard walk != nil else { return }
        let x = currentX()
        walk = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { spot = .at(x) }
    }

    func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    func feed() {
        care.fillFood()
        guard isHome else { return }
        care.played()
        run { await eat(at: .food) }
    }

    func water() {
        care.fillWater()
        guard isHome else { return }
        care.played()
        run { await eat(at: .water) }
    }

    func go(to target: Spot, running: Bool = true) async {
        stopWalking()
        if onBed {
            // Off the bed first, then away.
            withAnimation(.easeOut(duration: 0.2)) { onBed = false }
            await wait(0.2)
            guard !Task.isCancelled else { return }
        }
        let from = currentX()
        let to = layout.pashaX(target)
        guard abs(to - from) > 1 else {
            spot = target
            return
        }
        facesLeft = to < from
        let gait: PetAnimation = running ? .run : .walk
        let speed: CGFloat = running ? 180 : PetLogic.walkSpeed
        show(gait, rate: PetLogic.gaitRate(gait, speed: speed, height: layout.pashaSize))
        let seconds = Double(abs(to - from) / speed)
        walk = Walk(from: from, to: to, start: Date(), seconds: seconds)
        withAnimation(.linear(duration: seconds)) { spot = target }
        await wait(seconds)
        if !Task.isCancelled { walk = nil }
    }

    private func eat(at bowl: Spot, cheering: Bool = true) async {
        await go(to: bowl)
        guard !Task.isCancelled else { return }
        facesLeft = bowl == .food
        show(.eat)
        await wait(2.6)
        guard !Task.isCancelled, cheering else { return }
        hearts += 1
        await go(to: .middle)
        guard !Task.isCancelled else { return }
        show(.alert, loops: false)
        await wait(PetSheet.duration(of: .alert))
    }

    /// Throws the ball across the lawn; he runs after it and brings it back.
    func play(with plaything: PetPlaything) async {
        care.played()
        toy = plaything
        let layout = self.layout
        let floor = layout.floor - 10
        let here = currentX()
        show(.playBow)
        await wait(0.7)
        guard !Task.isCancelled else { return }
        // Anywhere on the lawn, a little way off: somewhere new each time.
        let lawn = layout.lawn
        let target = PetLogic.landing(from: here, in: lawn, gap: layout.pashaSize * 0.6, roll: .random(in: 0..<1))
        // Up and over (a frisbee glides, flatter and slower), then a bounce.
        let gliding = plaything == .frisbee
        let rise = gliding ? 0.5 : 0.35
        ball = CGPoint(x: here, y: floor - layout.pashaSize * 0.6)
        withAnimation(.easeOut(duration: rise)) { ball = CGPoint(x: (here + target) / 2, y: floor - layout.pashaSize * (gliding ? 0.8 : 1.1)) }
        await wait(rise)
        withAnimation(.easeIn(duration: rise)) { ball = CGPoint(x: target, y: floor) }
        await wait(rise)
        withAnimation(.easeOut(duration: 0.2)) { ball = CGPoint(x: target + (target > here ? 10 : -10), y: floor - 12) }
        await wait(0.2)
        withAnimation(.easeIn(duration: 0.2)) { ball = CGPoint(x: target + (target > here ? 16 : -16), y: floor) }
        guard !Task.isCancelled else {
            ball = nil
            return
        }
        let ballX = target + (target > here ? 16 : -16)
        let reach = layout.pashaSize * 0.42
        await go(to: .at(ballX > here ? ballX - reach : ballX + reach))
        guard !Task.isCancelled else {
            ball = nil
            return
        }
        // Back in his mouth. The carry pictures have the ball; any other toy is held in front.
        let there = currentX()
        facesLeft = here < there
        let mouth = layout.pashaSize * 0.42
        let mouthY = layout.floor - layout.pashaSize * 0.42
        let drawnInMouth = plaything == .ball && PetSheet.golden?.has(.carry) == true
        let pace = PetLogic.gaitRate(.walk, speed: PetLogic.walkSpeed, height: layout.pashaSize)
        if drawnInMouth {
            ball = nil
            show(.carry, rate: pace)
        } else {
            ball = CGPoint(x: there + (facesLeft ? -mouth : mouth), y: mouthY)
            show(.walk, rate: pace)
        }
        // The carry walk at the walk's pace, so his paws keep up with the ground.
        let back = Double(abs(there - here) / PetLogic.walkSpeed)
        walk = Walk(from: there, to: here, start: Date(), seconds: back)
        withAnimation(.linear(duration: back)) {
            spot = .at(here)
            if !drawnInMouth { ball = CGPoint(x: here + (facesLeft ? -mouth : mouth), y: mouthY) }
        }
        await wait(back)
        if !Task.isCancelled { walk = nil }
        guard !Task.isCancelled else {
            ball = nil
            return
        }
        // Dropped at his feet.
        if !drawnInMouth {
            withAnimation(.easeIn(duration: 0.2)) { ball = CGPoint(x: ball?.x ?? here, y: floor) }
        }
        await cheer()
        withAnimation(.easeOut(duration: 0.3)) { ball = nil }
    }

    /// A trick, where he stands.
    func perform(_ trick: PetAnimation) async {
        facesLeft = false
        show(trick, loops: trick.trickCycles > 1)
        await wait(PetSheet.duration(of: trick) * Double(trick.trickCycles))
        guard !Task.isCancelled else { return }
        hearts += 1
    }

    func cheer() async {
        care.played()
        hearts += 1
        show(.happy)
        await wait(1.8)
    }

    /// Off to bed for a while.
    func nap(for seconds: Double) async {
        guard isHome else { return }
        await go(to: .bed, running: false)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { onBed = true }
        care.napUntil = Date().addingTimeInterval(seconds)
        // On his belly first, his eyes closing.
        show(.lieDown, loops: false)
        let down = PetSheet.duration(of: .lieDown)
        await wait(down)
        guard !Task.isCancelled else { return }
        show(.sleep)
        await wait(max(0, seconds - down))
        guard !Task.isCancelled else { return }
        care.napUntil = nil
        await go(to: .middle, running: false)
    }

    /// Into his house, a while inside, and out again.
    func visitHouse(for seconds: Double) async {
        await go(to: .door, running: false)
        guard !Task.isCancelled else { return }
        show(.idle, playing: false)
        withAnimation(.easeIn(duration: 0.4)) { inHouse = true }
        care.insideUntil = Date().addingTimeInterval(0.4 + seconds)
        await wait(0.4 + seconds)
        guard !Task.isCancelled else { return }
        care.insideUntil = nil
        await leaveHouse()
        await go(to: .middle, running: false)
    }

    private func leaveHouse() async {
        spot = .door
        show(.alert, loops: false)
        withAnimation(Motion.spring(response: 0.4, damping: 0.7)) { inHouse = false }
        await wait(PetSheet.duration(of: .alert))
    }

    /// While nothing else is going on, every few seconds: a little idle cycle most often,
    /// now and then a wander, a drink or a meal from a full bowl, a nap, a visit to his house.
    func potter() async {
        while !Task.isCancelled {
            await wait(.random(in: 4...8))
            guard !Task.isCancelled, isHome, !busy else { continue }
            // With Reduce Motion only the first: small things, where he sits.
            let roll = Double.random(in: 0..<(Motion.isReduced ? 0.4 : 1))
            switch roll {
            case ..<0.4:
                // A scratch, a sniff, a head tilt or a yawn now and then (once the art has
                // them), else a fidget.
                if Bool.random(), let pick = PetAnimation.moments.filter({ PetSheet.golden?.has($0) == true }).randomElement() {
                    run {
                        show(pick, loops: false)
                        await wait(PetSheet.duration(of: pick) * (pick == .scratch ? 2 : 1))
                    }
                } else {
                    show(.idle, loops: false)
                    await wait(PetSheet.duration(of: .idle))
                    if animation == .idle, !busy { isPlaying = false }
                }
            case ..<0.6:
                let lawn = layout.lawn
                run { await go(to: .at(.random(in: lawn)), running: false) }
            case ..<0.68 where care.hasWater():
                run { await eat(at: .water, cheering: false); await go(to: .middle, running: false) }
            case ..<0.76 where care.hasFood():
                run { await eat(at: .food, cheering: false); await go(to: .middle, running: false) }
            case ..<0.84:
                run { await visitHouse(for: .random(in: 6...14)) }
            case ..<0.9:
                run { await nap(for: .random(in: 8...16)) }
            case ..<0.95:
                // A trick of his own now and then.
                if let trick = PetAnimation.tricks.randomElement() { run { await perform(trick) } }
            default:
                run {
                    show(.playBow)
                    await wait(1.4)
                }
            }
        }
    }
}
