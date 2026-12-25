import AppKit
import SwiftUI

/// Pasha's corner in the open notch: his house, his bed and his bowls. Fill a bowl and he
/// goes to eat or drink; throw him the ball, send him to bed, pet him, or let him out on the
/// screen (and call him back). Left alone he potters about: wanders, has a drink, naps,
/// pops into his house for a while.
struct PashaPanel: View {
    let model: NotchViewModel
    var activity: ActivityState { model.activity }

    @AppStorage(SettingsKey.petHome) private var home = SettingsDefault.petHome
    /// Set while he's in the notch on a visit of his own (he'll leave again by himself).
    @AppStorage(SettingsKey.petVisitUntil) private var visitUntil: Double = 0

    enum Spot: Equatable {
        case middle, food, water, bed, door
        case at(CGFloat)
    }

    @State var spot: Spot = .middle
    @State var animation: PetAnimation = .idle
    @State var started = Date()
    @State var isPlaying = false
    @State var loops = true
    /// How fast the cycle plays, so his paws keep up with the lawn.
    @State var rate = 1.0
    @State var facesLeft = false
    @State var hearts = 0
    @State var inHouse = false
    @State var onBed = false
    /// The walk under way, so a new action can stop him where he really is.
    @State var walk: Walk?
    /// The toy lying about or flying, and which one.
    @State var ball: CGPoint?
    @State var toy: PetPlaything = .ball
    @State var action: Task<Void, Never>?
    @State var busy = false
    @State var generation = 0
    @State private var petting = PettingDetector()
    @State private var sceneSize: CGSize = .zero
    /// The button row turned into a choice of tricks or toys, kept inside the notch (a pop-up
    /// menu would reach outside it, and leaving the notch closes it).
    @State private var choosing: Choice?

    private enum Choice {
        case tricks, toys
    }

    struct Walk {
        let from: CGFloat
        let to: CGFloat
        let start: Date
        let seconds: Double

        func x(at now: Date) -> CGFloat {
            let t = seconds > 0 ? min(1, max(0, now.timeIntervalSince(start) / seconds)) : 1
            return from + (to - from) * CGFloat(t)
        }
    }

    var care: PashaCare { activity.pasha }
    var isHome: Bool { home == .notch || PetLogic.isVisiting(until: visitUntil, now: Date()) }

    /// Out on to the screen: a visit ends and he lives out there again.
    private func letOut() {
        visitUntil = 0
        UserDefaults.standard.removeObject(forKey: SettingsKey.petVisitUntil)
        home = .screen
    }

    var body: some View {
        Group {
            if let run = model.pashaRun {
                PashaRunPanel(run: run, hasKeyboard: model.isKeyFocused, leave: model.endPashaRun)
            } else {
                garden
            }
        }
        // Gone out on the screen, or turned off: he can't be running in here too.
        .onChange(of: isHome, initial: true) { if !isHome { model.endPashaRun() } }
    }

    private var garden: some View {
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
            case "run": startRun()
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

    struct Layout {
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

    var layout: Layout { Layout(size: sceneSize) }

    private func scene(size: CGSize, now: Date) -> some View {
        let layout = Layout(size: size)
        return ZStack(alignment: .topLeading) {
            item("pet-house", height: layout.houseHeight)
                .position(x: layout.houseWidth / 2, y: layout.floor - layout.houseHeight / 2)
                .onTapGesture { run { await visitHouse(for: .random(in: 4...8)) } }
                .accessibilityButton("Into the house", isOn: isHome) { run { await visitHouse(for: .random(in: 4...8)) } }
                .help("Into the house")
            item("pet-bed", width: layout.bedWidth)
                .position(x: layout.bedX, y: layout.floor - layout.bedWidth * 102 / 189 / 2)
                .onTapGesture { run { await nap(for: 3600) } }
                .accessibilityButton("Bedtime", isOn: isHome) { run { await nap(for: 3600) } }
                .help("Bedtime")
            item(care.hasFood(now: now) ? "pet-food-full" : "pet-food-empty", width: layout.bowlWidth)
                .position(x: layout.foodX, y: layout.floor - layout.bowlWidth * 84 / 142 / 2)
                .onTapGesture { feed() }
                .accessibilityHidden(true)  // The Feed button says it.
            item(care.hasWater(now: now) ? "pet-water-full" : "pet-water-empty", width: layout.bowlWidth)
                .position(x: layout.waterX, y: layout.floor - layout.bowlWidth * 80 / 143 / 2)
                .onTapGesture { water() }
                .accessibilityHidden(true)
            decorations(layout, now: now)
                .accessibilityHidden(true)
            toyBox(layout)
                .accessibilityHidden(true)  // The Play button says it.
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
                          loops: loops, flipped: facesLeft && animation.isSideView, rate: rate, outfit: activity.pashaOutfit, height: size)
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
            .accessibilityButton("Pet Pasha", isOn: !inHouse) { run { await cheer() } }
            .onContinuousHover { phase in
                guard case .active(let point) = phase else { return }
                if petting.moved(to: point.x, at: Date().timeIntervalSinceReferenceDate) { run { await cheer() } }
            }
            .help(RoamingPet.name)
            .allowsHitTesting(!inHouse)
        }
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
            .accessibilityElement(children: .combine)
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
                .foregroundStyle(Palette.dim)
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

    private func startRun() {
        care.played()
        model.startPashaRun()
    }

    /// Where the row has no room for every word, the run's button is only its picture, and then
    /// the tricks' too.
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            buttonRow()
            buttonRow(shortRun: true)
            buttonRow(shortRun: true, shortTricks: true)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private func rowButton(_ title: LocalizedStringKey, symbol: String, isShort: Bool, action: @escaping () -> Void) -> some View {
        if isShort {
            IconButton(symbol: symbol, size: 11, label: title, action: action)
                .background(.white.opacity(0.13), in: Circle())
        } else {
            PillButton(title: title, symbol: symbol, action: action)
        }
    }

    private func buttonRow(shortRun: Bool = false, shortTricks: Bool = false) -> some View {
        HStack(spacing: Space.xs) {
            PillButton(title: "Feed", symbol: "fork.knife") { feed() }
            PillButton(title: "Water", symbol: "drop.fill") { water() }
            if isHome {
                // A choice of toys, like the tricks: the toy box isn't the only way to them.
                PillButton(title: "pasha.play", symbol: "tennisball.fill") { choose(.toys) }
                rowButton("pasha.run", symbol: "hare.fill", isShort: shortRun, action: startRun)
                rowButton("Tricks", symbol: "sparkles", isShort: shortTricks) { choose(.tricks) }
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
}

private extension View {
    /// A picture in the garden that does something, for VoiceOver; hidden when it can't.
    func accessibilityButton(_ label: LocalizedStringKey, isOn: Bool, action: @escaping () -> Void) -> some View {
        accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
            .accessibilityHidden(!isOn)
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
