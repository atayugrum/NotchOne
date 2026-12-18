import AppKit
import SwiftUI

/// Pasha's pictures bundled with the app.
@MainActor
enum PetArt {
    private static var cache: [String: NSImage] = [:]

    static func image(_ name: String) -> NSImage? {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        cache[name] = image
        return image
    }
}

/// Pasha's garden behind his tab: day or night by the clock, darkened where the notch's
/// own controls sit so they stay readable. Nothing when the app has no garden picture.
struct PashaGarden: View {
    let activity: ActivityState

    var body: some View {
        TimelineView(.everyMinute) { context in
            let hour = Calendar.current.component(.hour, from: context.date)
            let night = hour >= 20 || hour < 7
            let sky = activity.pashaSky
            let name = switch sky {
            case .rain: "pet-garden-rain"
            case .snow: "pet-garden-snow"
            case .fair: night ? "pet-garden-night" : "pet-garden-day"
            }
            if let image = PetArt.image(name) ?? PetArt.image("pet-garden-day") {
                // Color.clear takes exactly the notch's size; the picture fills it from there and
                // never asks for room of its own (which would push the tab's content aside).
                Color.clear
                    .overlay(alignment: .bottom) {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black.opacity(0.15), location: 0.28),
                                .init(color: .black.opacity(0), location: 0.6),
                                .init(color: .black.opacity(0.45), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    // Snow is bright: darker, so the white buttons on it stay readable.
                    .overlay { if sky == .snow { Color.black.opacity(0.32) } }
                    .overlay {
                        if sky != .fair { Precipitation(snow: sky == .snow) }
                    }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Rain or snow falling over the garden, while his tab is open.
private struct Precipitation: View {
    let snow: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            Canvas { canvas, size in
                let time = context.date.timeIntervalSinceReferenceDate
                let count = snow ? 55 : 80
                for index in 0..<count {
                    let seed = Double(index) * 12.9898
                    let r1 = fraction(sin(seed) * 43_758.5453)
                    let r2 = fraction(sin(seed * 2.17) * 24_634.6345)
                    let r3 = fraction(sin(seed * 3.31) * 12_345.6789)
                    let speed = snow ? 16 + r2 * 16 : 280 + r2 * 140
                    let span = Double(size.height) + 20
                    let y = (time * speed + r3 * span).truncatingRemainder(dividingBy: span) - 10
                    var x = r1 * Double(size.width)
                    if snow {
                        x += sin(time * 1.1 + seed) * 8
                        let radius = 1 + r3 * 1.6
                        canvas.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.85)))
                    } else {
                        var drop = Path()
                        drop.move(to: CGPoint(x: x, y: y))
                        drop.addLine(to: CGPoint(x: x - 2.5, y: y + 9))
                        canvas.stroke(drop, with: .color(.white.opacity(0.35)), lineWidth: 1)
                    }
                }
            }
        }
    }

    private func fraction(_ value: Double) -> Double {
        value - value.rounded(.down)
    }
}

/// Pasha's corner in the open notch: his house, his bed and his bowls. Fill a bowl and he
/// goes to eat or drink; throw him the ball, send him to bed, pet him, or let him out on the
/// screen (and call him back). Left alone he potters about: wanders, has a drink, naps,
/// pops into his house for a while.
struct PashaPanel: View {
    let activity: ActivityState

    @AppStorage(SettingsKey.petHome) private var home = SettingsDefault.petHome
    /// Set while he's in the notch on a visit of his own (he'll leave again by himself).
    @AppStorage(SettingsKey.petVisitUntil) private var visitUntil: Double = 0

    private enum Spot: Equatable {
        case middle, food, water, bed, door
        case at(CGFloat)
    }

    @State private var spot: Spot = .middle
    @State private var animation: PetAnimation = .idle
    @State private var started = Date()
    @State private var isPlaying = false
    @State private var loops = true
    @State private var facesLeft = false
    @State private var hearts = 0
    @State private var inHouse = false
    @State private var onBed = false
    /// The walk under way, so a new action can stop him where he really is.
    @State private var walk: Walk?
    /// The toy lying about or flying, and which one.
    @State private var ball: CGPoint?
    @State private var toy: PetPlaything = .ball
    @State private var action: Task<Void, Never>?
    @State private var busy = false
    @State private var generation = 0
    @State private var petting = PettingDetector()
    @State private var sceneSize: CGSize = .zero
    /// The button row turned into a choice of tricks or toys, kept inside the notch (a pop-up
    /// menu would reach outside it, and leaving the notch closes it).
    @State private var choosing: Choice?

    private enum Choice {
        case tricks, toys
    }

    private struct Walk {
        let from: CGFloat
        let to: CGFloat
        let start: Date
        let seconds: Double

        func x(at now: Date) -> CGFloat {
            let t = seconds > 0 ? min(1, max(0, now.timeIntervalSince(start) / seconds)) : 1
            return from + (to - from) * CGFloat(t)
        }
    }

    private var care: PashaCare { activity.pasha }
    private var isHome: Bool { home == .notch || PetLogic.isVisiting(until: visitUntil, now: Date()) }

    /// Out on to the screen: a visit ends and he lives out there again.
    private func letOut() {
        visitUntil = 0
        UserDefaults.standard.removeObject(forKey: SettingsKey.petVisitUntil)
        home = .screen
    }

    var body: some View {
        VStack(spacing: Space.s) {
            TimelineView(.everyMinute) { context in
                GeometryReader { geometry in
                    // The timeline's date is the start of the minute, which can be before a
                    // bowl was just filled: the later of the two.
                    scene(size: geometry.size, now: max(context.date, Date()))
                }
                .onGeometryChange(for: CGSize.self, of: \.size) { sceneSize = $0 }
            }
            controls
        }
        .task(id: isHome) {
            reset()
            resume()
            await potter()
        }
        #if DEBUG
        .task {
            // Screenshots: do something right away.
            try? await Task.sleep(for: .seconds(0.8))
            switch UserDefaults.standard.string(forKey: "debugPashaAction") {
            case "feed": feed()
            case "water": water()
            case "nap": run { await nap(for: 3600) }
            case "play": run { await play(with: .ball) }
            case "frisbee": run { await play(with: .frisbee) }
            case "duck": run { await play(with: .duck) }
            case "spin": run { await perform(.spin) }
            case "tricksrow": choose(.tricks)
            case "toysrow": choose(.toys)
            case "roll": run { await perform(.rollOver) }
            case "house": run { await visitHouse(for: 3) }
            case "feedplay":
                // Interrupted on the way to the bowl: he should stop where he is.
                feed()
                try? await Task.sleep(for: .seconds(0.35))
                run { await play(with: .ball) }
            case "bed": run { await nap(for: 4) }
            case "letout":
                run {
                    await go(to: .middle)
                    show(.alert, loops: false)
                    await wait(0.3)
                    letOut()
                }
            default: break
            }
        }
        #endif
        .onDisappear {
            action?.cancel()
            care.gardenMarker = nil
        }
    }

    // MARK: - Scene

    private struct Layout {
        let size: CGSize
        var floor: CGFloat { size.height - 2 }
        var houseHeight: CGFloat { min(116, size.height - 8) }
        var houseWidth: CGFloat { houseHeight * 238 / 220 }
        var bedWidth: CGFloat { 76 }
        /// The toy box, between the house and the bed.
        var toyBoxHeight: CGFloat { houseHeight * 0.36 }
        var toyBoxWidth: CGFloat { toyBoxHeight * 159 / 150 }
        var toyBoxX: CGFloat { houseWidth + 6 + toyBoxWidth / 2 }
        var bedX: CGFloat { toyBoxX + toyBoxWidth / 2 + 8 + bedWidth / 2 }
        var bowlWidth: CGFloat { 52 }
        var foodX: CGFloat { bedX + bedWidth / 2 + 14 + bowlWidth / 2 }
        var waterX: CGFloat { size.width - bowlWidth / 2 - 4 }
        var pashaSize: CGFloat { min(88, size.height * 0.75) }
        /// The open lawn between the food and water bowls, where he plays.
        var lawn: ClosedRange<CGFloat> {
            let low = foodX + bowlWidth / 2 + pashaSize / 2
            let high = waterX - bowlWidth / 2 - pashaSize / 2
            return low...max(low, high)
        }

        func pashaX(_ spot: Spot) -> CGFloat {
            switch spot {
            case .middle: (foodX + waterX) / 2
            case .food: foodX + pashaSize * 0.46
            case .water: waterX - pashaSize * 0.46
            case .bed: bedX
            case .door: houseWidth / 2
            case .at(let x): x
            }
        }
    }

    private var layout: Layout { Layout(size: sceneSize) }

    private func scene(size: CGSize, now: Date) -> some View {
        let layout = Layout(size: size)
        return ZStack(alignment: .topLeading) {
            item("pet-house", height: layout.houseHeight)
                .position(x: layout.houseWidth / 2, y: layout.floor - layout.houseHeight / 2)
                .onTapGesture { run { await visitHouse(for: .random(in: 4...8)) } }
                .help("Into the house")
            item("pet-bed", width: layout.bedWidth)
                .position(x: layout.bedX, y: layout.floor - layout.bedWidth * 102 / 189 / 2)
                .onTapGesture { run { await nap(for: 3600) } }
                .help("Bedtime")
            item(care.hasFood(now: now) ? "pet-food-full" : "pet-food-empty", width: layout.bowlWidth)
                .position(x: layout.foodX, y: layout.floor - layout.bowlWidth * 84 / 142 / 2)
                .onTapGesture { feed() }
            item(care.hasWater(now: now) ? "pet-water-full" : "pet-water-empty", width: layout.bowlWidth)
                .position(x: layout.waterX, y: layout.floor - layout.bowlWidth * 80 / 143 / 2)
                .onTapGesture { water() }
            decorations(layout, now: now)
            toyBox(layout)
            // Where he stands in the middle, on screen, for Pasha coming home from the screen
            // or leaving for it.
            Color.clear
                .frame(width: layout.pashaSize, height: layout.pashaSize)
                .background(GardenMarker(care: care))
                .position(x: layout.pashaX(.middle), y: layout.floor - layout.pashaSize / 2)
                .allowsHitTesting(false)
            daysBadge(now: now)
                .position(x: layout.size.width - 70, y: 12)
            if isHome {
                pasha(layout)
                if let ball {
                    PlaythingView(toy: toy)
                        .frame(width: toy.width(for: layout.pashaSize))
                        .position(ball)
                        .allowsHitTesting(false)
                }
            } else {
                // Above the garden, where nothing stands: between the bowls it ran into the
                // seasonal decorations.
                awayNote
                    .position(x: size.width / 2, y: max(26, layout.floor - layout.houseHeight - 22))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func item(_ name: String, width: CGFloat? = nil, height: CGFloat? = nil) -> some View {
        if let image = PetArt.image(name) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: width, height: height)
        }
    }

    @ViewBuilder
    private func pasha(_ layout: Layout) -> some View {
        if let sheet = PetSheet.golden {
            let size = layout.pashaSize
            let lift: CGFloat = onBed ? size * 0.12 : 0
            ZStack(alignment: .bottom) {
                // His shadow on the lawn (not on the bed, not inside the house).
                Ellipse()
                    .fill(.black.opacity(0.22))
                    .frame(width: size * 0.5, height: size * 0.07)
                    .blur(radius: 2)
                    .offset(y: -size * 0.02)
                    .opacity(inHouse || onBed ? 0 : 1)
                PetSprite(sheet: sheet, animation: animation, started: started, isPlaying: isPlaying,
                          loops: loops, flipped: facesLeft && sideways, outfit: activity.pashaOutfit, height: size)
                    // Into the house: smaller and gone through the door.
                    .scaleEffect(inHouse ? 0.5 : 1, anchor: .bottom)
                    .opacity(inHouse ? 0 : 1)
                PetHearts(trigger: hearts)
                    .frame(width: size, height: size)
                    .offset(y: -size * 0.5)
                    .allowsHitTesting(false)
            }
            .frame(width: size, height: size)
            // Just Pasha himself, so a bowl or the bed under him still takes its click.
            .contentShape(Circle().inset(by: size * 0.2))
            .position(x: layout.pashaX(spot), y: layout.floor - size / 2 - lift)
            .onTapGesture { run { await cheer() } }
            .onContinuousHover { phase in
                guard case .active(let point) = phase else { return }
                if petting.moved(to: point.x, at: Date().timeIntervalSinceReferenceDate) { run { await cheer() } }
            }
            .help(RoamingPet.name)
            .allowsHitTesting(!inHouse)
        }
    }

    private var sideways: Bool {
        [.walk, .run, .carry, .jump, .eat].contains(animation)
    }

    /// "Day 12 with Pasha", and a little party on a special day.
    @ViewBuilder
    private func daysBadge(now: Date) -> some View {
        if let day = care.daysTogether(now: now) {
            let party = PetLogic.isMilestone(day: day)
            HStack(spacing: 4) {
                Image(systemName: party ? "party.popper.fill" : "heart.fill")
                    .font(Typo.icon(9))
                    .foregroundStyle(party ? Color.yellow : Color(red: 1, green: 0.45, blue: 0.55))
                Text("Day \(day) with Pasha")
                    .font(Typo.micro)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.black.opacity(0.35), in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
        }
    }

    private var awayNote: some View {
        VStack(spacing: 2) {
            Text("Pasha is out on your screen")
                .font(Typo.captionStrong)
            Text("Fill his bowls or call him home.")
                .font(Typo.micro)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize()
        .padding(.horizontal, Space.s)
        .padding(.vertical, Space.xs)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Buttons

    @ViewBuilder
    private var controls: some View {
        if let choosing, isHome {
            choices(choosing)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else {
            buttons
                .transition(.opacity)
        }
    }

    /// Tricks or toys to pick from, and a way back.
    private func choices(_ choice: Choice) -> some View {
        HStack(spacing: Space.xs) {
            Spacer(minLength: 0)
            switch choice {
            case .tricks:
                ForEach(PetAnimation.tricks, id: \.self) { trick in
                    PillButton(title: LocalizedStringKey(trick.trickTitle)) {
                        choose(nil)
                        care.played()
                        run { await perform(trick) }
                    }
                }
            case .toys:
                ForEach(PetPlaything.allCases) { plaything in
                    Button {
                        choose(nil)
                        run { await play(with: plaything) }
                    } label: {
                        PlaythingView(toy: plaything)
                            .frame(width: 22, height: 22)
                            .padding(5)
                            .background(.white.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(plaything.title)
                }
            }
            IconButton(symbol: "xmark", size: 11, frame: 26, label: "Back") { choose(nil) }
                .help("Back")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func choose(_ choice: Choice?) {
        withAnimation(.easeOut(duration: 0.18)) { choosing = choice }
    }

    private var buttons: some View {
        HStack(spacing: Space.xs) {
            Spacer(minLength: 0)
            PillButton(title: "Feed", symbol: "fork.knife") { feed() }
            PillButton(title: "Water", symbol: "drop.fill") { water() }
            if isHome {
                // A choice of toys, like the tricks: the toy box isn't the only way to them.
                PillButton(title: "pasha.play", symbol: "tennisball.fill") { choose(.toys) }
                PillButton(title: "Tricks", symbol: "sparkles") { choose(.tricks) }
                PillButton(title: "Let him out", symbol: "arrow.up.forward") {
                    // To the middle first: he leaves the garden from there.
                    run {
                        await go(to: .middle)
                        guard !Task.isCancelled else { return }
                        facesLeft = false
                        show(.alert, loops: false)
                        await wait(0.3)
                        guard !Task.isCancelled else { return }
                        letOut()
                    }
                }
            } else {
                PillButton(title: "Call him home", symbol: "house.fill") {
                    if let callHome = care.callHome { callHome() } else { home = .notch }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - What he does

    private func show(_ next: PetAnimation, loops: Bool = true, playing: Bool = true) {
        animation = next
        self.loops = loops
        started = Date()
        isPlaying = playing
    }

    /// Runs one thing at a time: a new one stops the last where he is. He wakes up or comes
    /// out of his house first, unless `keepingRest` (picking a nap back up).
    private func run(keepingRest: Bool = false, _ work: @escaping @MainActor () async -> Void) {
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
    private func reset() {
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
    private func resume() {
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

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func feed() {
        care.fillFood()
        guard isHome else { return }
        care.played()
        run { await eat(at: .food) }
    }

    private func water() {
        care.fillWater()
        guard isHome else { return }
        care.played()
        run { await eat(at: .water) }
    }

    private func go(to target: Spot, running: Bool = true) async {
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
        show(running ? .run : .walk)
        let seconds = Double(abs(to - from) / (running ? 180 : 70))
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
    private func play(with plaything: PetPlaything) async {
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
        if drawnInMouth {
            ball = nil
            show(.carry)
        } else {
            ball = CGPoint(x: there + (facesLeft ? -mouth : mouth), y: mouthY)
            show(.walk)
        }
        // The carry walk at the walk's pace, so his paws keep up with the ground.
        let back = Double(abs(there - here) / 70)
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
    private func perform(_ trick: PetAnimation) async {
        facesLeft = false
        show(trick, loops: trick.trickCycles > 1)
        await wait(PetSheet.duration(of: trick) * Double(trick.trickCycles))
        guard !Task.isCancelled else { return }
        hearts += 1
    }


    private func decorationItems(now: Date) -> [PetDecoration] {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugNoDecorations") { return [] }
        #endif
        return PetLogic.decorations(on: now, celebrating: PetLogic.isCelebrating(daysTogether: care.daysTogether(now: now)), sky: activity.pashaSky)
    }

    /// Seasonal and party things in the garden.
    @ViewBuilder
    private func decorations(_ layout: Layout, now: Date) -> some View {
        let items = decorationItems(now: now)
        let unit = layout.houseHeight
        ForEach(items, id: \.self) { decoration in
            switch decoration {
            case .tree:
                item(decoration.art, height: unit * 0.9)
                    .position(x: layout.waterX - layout.bowlWidth - unit * 0.25, y: layout.floor - 6 - unit * 0.45)
            case .snowman:
                item(decoration.art, height: unit * 0.62)
                    .position(x: layout.foodX + layout.bowlWidth + unit * 0.2, y: layout.floor - 6 - unit * 0.31)
            case .pumpkin:
                item(decoration.art, height: unit * 0.3)
                    .position(x: layout.houseWidth * 0.86, y: layout.floor - unit * 0.15)
            case .cake:
                item(decoration.art, height: unit * 0.34)
                    .position(x: layout.foodX + layout.bowlWidth * 1.3, y: layout.floor - unit * 0.17)
            case .gift:
                item(decoration.art, height: unit * 0.3)
                    .position(x: layout.waterX - layout.bowlWidth * 1.1, y: layout.floor - unit * 0.15)
            case .bunting:
                item(decoration.art, width: min(layout.size.width * 0.5, 240))
                    .position(x: layout.size.width * 0.55, y: 14)
            }
        }
        .allowsHitTesting(false)
    }

    /// The toy box: click it to pick a toy to play with.
    @ViewBuilder
    private func toyBox(_ layout: Layout) -> some View {
        if PetArt.image("pet-toybox") != nil {
            item("pet-toybox", height: layout.toyBoxHeight)
                .position(x: layout.toyBoxX, y: layout.floor - layout.toyBoxHeight / 2)
                .onTapGesture { if isHome { choose(.toys) } }
                .help("Toy box")
        }
    }


    private func cheer() async {
        care.played()
        hearts += 1
        show(.happy)
        await wait(1.8)
    }

    /// Off to bed for a while.
    private func nap(for seconds: Double) async {
        guard isHome else { return }
        await go(to: .bed, running: false)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { onBed = true }
        show(.sleep)
        care.napUntil = Date().addingTimeInterval(seconds)
        await wait(seconds)
        guard !Task.isCancelled else { return }
        care.napUntil = nil
        await go(to: .middle, running: false)
    }

    /// Into his house, a while inside, and out again.
    private func visitHouse(for seconds: Double) async {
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
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { inHouse = false }
        await wait(PetSheet.duration(of: .alert))
    }

    /// While nothing else is going on, every few seconds: a little idle cycle most often,
    /// now and then a wander, a drink or a meal from a full bowl, a nap, a visit to his house.
    private func potter() async {
        while !Task.isCancelled {
            await wait(.random(in: 4...8))
            guard !Task.isCancelled, isHome, !busy else { continue }
            let roll = Double.random(in: 0..<1)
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

/// Marks where Pasha stands in his garden, so Pasha out on the screen can measure it on
/// screen when he comes home or leaves.
private struct GardenMarker: NSViewRepresentable {
    let care: PashaCare

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        care.gardenMarker = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        care.gardenMarker = view
    }
}
