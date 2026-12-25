import AppKit
import SwiftUI

/// What's written over Pasha's run, and what plays it: the keyboard and the mouse.
struct PashaRunPanel: View {
    let run: PashaRun
    /// The panel has the keyboard, so the space bar works.
    let hasKeyboard: Bool
    let leave: () -> Void
    @AppStorage(SettingsKey.petAccessory) private var accessory = SettingsDefault.petAccessory

    var body: some View {
        ZStack(alignment: .topTrailing) {
            PashaRunKeys(run: run, leave: leave)
                .accessibilityElement()
                .accessibilityLabel(action)
                .accessibilityValue("\(run.score) points")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    run.press()
                    // A short hop: there's no letting go to wait for.
                    run.release()
                }
            HStack(spacing: Space.s) {
                if run.phase != .ready { count }
                IconButton(symbol: "xmark", size: 11, frame: 26, label: "Back", action: leave)
                    .background(.black.opacity(0.35), in: Circle())
            }
            if run.phase != .running {
                // Home, it leaves his house in view, on the left.
                card
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: run.phase == .won ? .topTrailing : .top)
                    .padding(.top, 32)
                    .transition(.opacity)
            }
        }
        .animation(Motion.quick, value: run.phase)
        .onDisappear { run.pause() }
        .onChange(of: run.phase) { _, phase in
            switch phase {
            case .over:
                let text = run.course == .endless ? String(localized: "\(run.score) points") : String(localized: "\(percent)% of the way home")
                AccessibilityNotification.Announcement(text).post()
            case .won:
                var text = [String(localized: "\(run.starsWon) of 3 stars"), caughtText]
                if run.hasWonCape { text.append(String(localized: "All the stars! The superhero cape is his.")) }
                AccessibilityNotification.Announcement(text.joined(separator: ". ")).post()
            case .ready, .running, .paused: break
            }
        }
    }

    private var action: LocalizedStringKey {
        switch run.phase {
        case .running: "Jump"
        case .ready: "Start"
        case .paused: "Go on"
        case .over: "Play again"
        case .won: "Next level"
        }
    }

    /// How far through the level he got.
    private var percent: Int { Int((run.progress * 100).rounded()) }

    private func caught(_ toy: some View, _ text: String) -> some View {
        HStack(spacing: 3) {
            toy
            Text(verbatim: text).font(Typo.number(12))
        }
    }

    private var caughtText: String {
        String(localized: "\(run.balls) of \(run.game.ballsLaid) balls, \(run.bones) of \(PashaRunGame.bonesInLevel) bones")
    }

    private var ball: some View { PlaythingView(toy: .ball).frame(width: 13, height: 13) }

    @ViewBuilder private var bone: some View {
        if let picture = PetArt.image("pet-bone") {
            Image(nsImage: picture).resizable().scaledToFit().frame(width: 20, height: 11)
        }
    }

    /// The balls and bones, and how far it still is; the score where there's no end.
    private var count: some View {
        HStack(spacing: Space.s) {
            caught(ball, "\(run.balls)")
            if run.course != .endless { caught(bone, "\(run.bones)/\(PashaRunGame.bonesInLevel)") }
            if run.course == .endless {
                Text(verbatim: "\(run.score)").font(Typo.number(15, weight: .bold))
            } else {
                Capsule().fill(Palette.track)
                    .frame(width: 84, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(.white).frame(width: max(5, 84 * run.progress))
                    }
                Image(systemName: "house.fill").font(Typo.icon(10))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(.black.opacity(0.35), in: Capsule())
        .fixedSize()
        .accessibilityHidden(true)
    }

    private var card: some View {
        VStack(spacing: 4) {
            Group {
                switch run.phase {
                case .over:
                    if run.course == .endless {
                        Text("\(run.score) points").font(Typo.number(18, weight: .bold))
                        if run.isNewBest {
                            Text("New best!").font(Typo.captionStrong).foregroundStyle(.yellow)
                        } else {
                            Text("Best: \(run.best)").font(Typo.captionStrong)
                        }
                    } else {
                        Text(percent >= 80 ? "So close!" : "Good try!").font(Typo.title)
                        Text("\(percent)% of the way home").font(Typo.captionStrong)
                    }
                    hint(hasKeyboard ? "Space or a click to play again" : "Click to play again")
                case .won:
                    Text("Home!").font(Typo.title)
                    StarsView(count: run.starsWon, size: 17)
                    // What the stars are for.
                    HStack(spacing: Space.m) {
                        caught(ball, "\(run.balls)/\(run.game.ballsLaid)")
                        caught(bone, "\(run.bones)/\(PashaRunGame.bonesInLevel)")
                    }
                    .accessibilityElement()
                    .accessibilityLabel(caughtText)
                    if run.hasWonCape {
                        Text("All the stars! The superhero cape is his.").font(Typo.captionStrong).foregroundStyle(.yellow)
                    } else {
                        if !run.hasCape { hint("\(run.starsSoFar) of \(PashaRun.starsForCape) stars for a superhero cape") }
                        hint(hasKeyboard ? "Space or a click for the next level" : "Click for the next level")
                    }
                case .paused:
                    Text("Paused").font(Typo.title)
                    hint(hasKeyboard ? "Space or a click to go on" : "Click to go on")
                case .ready, .running:
                    Text(run.course.title).font(Typo.title)
                    if run.course == .endless, run.best > 0 { hint("Best: \(run.best)") }
                    hint("Space or a click jumps. Hold it to jump higher.")
                }
            }
            .allowsHitTesting(false)
            if run.hasWonCape {
                let isOn = accessory == .cape
                Button { run.putCapeOn() } label: {
                    Label(isOn ? "He's wearing it" : "Put it on", systemImage: isOn ? "checkmark" : "sparkles")
                        .font(Typo.captionStrong)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.white.opacity(0.2), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isOn)
            }
            if run.isPicking { picker.padding(.top, 3) }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
        .padding(.horizontal, Space.l)
        .padding(.vertical, 9)
        .background {
            RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                .fill(.black.opacity(0.55))
                .allowsHitTesting(false)
        }
    }

    /// The levels, each with its stars, and the endless run.
    private var picker: some View {
        HStack(spacing: 5) {
            ForEach(Array(PashaRun.courses.enumerated()), id: \.offset) { index, course in
                let isOpen = run.isOpen(course)
                let isPicked = course == run.course
                let stars = course == .endless ? 0 : run.stars[index]
                Button { run.pick(course) } label: {
                    VStack(spacing: 1) {
                        Group {
                            if course == .endless {
                                Image(systemName: "infinity")
                            } else if isOpen {
                                Text(verbatim: "\(index + 1)")
                            } else {
                                Image(systemName: "lock.fill").font(Typo.icon(9))
                            }
                        }
                        .font(Typo.number(12, weight: .bold))
                        .frame(height: 14)
                        StarsView(count: stars, size: 6).opacity(stars > 0 ? 1 : 0)
                    }
                    .frame(width: 30, height: 28)
                    .background(.white.opacity(isPicked ? 0.28 : 0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isOpen)
                .opacity(isOpen ? 1 : 0.45)
                .help(course.title)
                .accessibilityLabel(course.title)
                .accessibilityValue(isOpen ? (course == .endless ? "" : String(localized: "\(stars) of 3 stars")) : String(localized: "Locked"))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text).font(Typo.caption).foregroundStyle(Palette.dim)
    }
}

/// Stars out of three.
private struct StarsView: View {
    let count: Int
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.15) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: "star.fill")
                    .font(.system(size: size))
                    .foregroundStyle(index < count ? Color.yellow : .white.opacity(0.22))
            }
        }
        .accessibilityHidden(true)
    }
}

extension PashaRunGame.Course {
    var title: String {
        guard case .level(let index) = self else { return String(localized: "Endless run") }
        let names = [
            String(localized: "Garden walk"), String(localized: "Walk in the park"), String(localized: "Ducks in the rain"),
            String(localized: "Into the forest"), String(localized: "Snow day"), String(localized: "Evening at the beach"),
            String(localized: "Street party"), String(localized: "The big run"),
        ]
        return "\(index + 1). \(names[index])"
    }
}

/// Takes the space bar, the up arrow and clicks. An `NSView`, because a jump lasts as long as
/// the key is down: SwiftUI's key presses need its focus, and draw it.
private struct PashaRunKeys: NSViewRepresentable {
    let run: PashaRun
    let leave: () -> Void

    func makeNSView(context: Context) -> KeysView { KeysView() }

    func updateNSView(_ view: KeysView, context: Context) {
        view.run = run
        view.leave = leave
    }

    final class KeysView: NSView {
        var run: PashaRun?
        var leave: (() -> Void)?

        override var acceptsFirstResponder: Bool { true }
        override var focusRingType: NSFocusRingType { get { .none } set {} }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }

        private enum Key { static let space: UInt16 = 49, up: UInt16 = 126, left: UInt16 = 123, right: UInt16 = 124, escape: UInt16 = 53 }

        override func keyDown(with event: NSEvent) {
            switch event.keyCode {
            case Key.space, Key.up:
                if !event.isARepeat { run?.press() }
            case Key.left, Key.right: run?.pickNeighbour(forward: event.keyCode == Key.right)
            case Key.escape: leave?()
            // Tab still gets to the buttons.
            default: super.keyDown(with: event)
            }
        }

        override func keyUp(with event: NSEvent) {
            switch event.keyCode {
            case Key.space, Key.up: run?.release()
            default: super.keyUp(with: event)
            }
        }

        override func mouseDown(with event: NSEvent) { run?.press() }
        override func mouseUp(with event: NSEvent) { run?.release() }
    }
}
