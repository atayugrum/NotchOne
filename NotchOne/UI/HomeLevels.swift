import CoreAudio
import SwiftUI

/// Where Home's volume and brightness come from: the Mac's own output and panel, or a
/// monitor over DDC when the sound goes out through it or there's no built-in panel.
enum HomeLevelSource: Equatable {
    case systemVolume(AudioDeviceID)
    case builtInBrightness(CGDirectDisplayID)
    case monitor(DisplayFeature, CGDirectDisplayID)

    /// The default output's volume; a monitor's speakers when macOS can't set it.
    @MainActor
    static func volume() -> HomeLevelSource? {
        guard let device = AudioOutput.defaultDevice() else { return nil }
        if AudioOutput.canSetVolume(device) { return .systemVolume(device) }
        guard DisplayControl.isEnabled, let name = AudioOutput.name(of: device),
              let display = DisplayController.shared.display(forAudioOutput: name),
              display.levels[.volume] != nil else { return nil }
        return .monitor(.volume, display.id)
    }

    /// The built-in panel's brightness; the first monitor that has one otherwise.
    @MainActor
    static func brightness() -> HomeLevelSource? {
        if DisplayBrightness.isAvailable, let display = DisplayBrightness.builtInDisplay(),
           DisplayBrightness.brightness(of: display) != nil {
            return .builtInBrightness(display)
        }
        guard DisplayControl.isEnabled,
              let display = DisplayController.shared.displays.first(where: { $0.levels[.brightness] != nil })
        else { return nil }
        return .monitor(.brightness, display.id)
    }

    @MainActor
    var level: Float {
        switch self {
        case .systemVolume(let device): AudioOutput.volume(device) ?? 0
        case .builtInBrightness(let display): DisplayBrightness.brightness(of: display) ?? 0
        case .monitor(let feature, let id): DisplayController.shared.display(id)?.levels[feature] ?? 0
        }
    }

    @MainActor
    var isMuted: Bool {
        switch self {
        case .systemVolume(let device): AudioOutput.isMuted(device)
        case .monitor(.volume, let id): DisplayController.shared.display(id)?.isMuted ?? false
        default: false
        }
    }

    @MainActor
    func set(_ level: Float) {
        switch self {
        case .systemVolume(let device):
            AudioOutput.setVolume(level, device: device)
            // Turning it up unmutes, like the keys.
            if level > 0, AudioOutput.isMuted(device) { AudioOutput.setMuted(false, device: device) }
        case .builtInBrightness(let display):
            DisplayBrightness.setBrightness(level, of: display)
        case .monitor(let feature, let id):
            DisplayController.shared.set(feature, to: level, on: id)
        }
    }
}

/// Volume and brightness side by side on Home, Control Center style. Read again twice a
/// second while Home is open, so the keys and other apps show up here too.
struct HomeLevels: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let volume = HomeLevelSource.volume()
            let brightness = HomeLevelSource.brightness()
            if volume != nil || brightness != nil {
                HStack(spacing: QuickTileMetrics.spacing) {
                    if let volume {
                        HomeLevelSlider(source: volume, label: "Volume") {
                            LevelSymbols.volume(level: $0, muted: volume.isMuted)
                        }
                    }
                    if let brightness {
                        HomeLevelSlider(source: brightness, label: "Brightness") {
                            LevelSymbols.brightness(level: $0)
                        }
                    }
                }
            }
        }
    }
}

/// One tall bar, Control Center style: filled from the bottom, the symbol at its foot.
/// While dragged it shows the finger's level, not the last one read.
private struct HomeLevelSlider: View {
    let source: HomeLevelSource
    let label: LocalizedStringKey
    let symbol: (Float) -> String
    @State private var dragged: Float?

    var body: some View {
        let level = dragged ?? source.level
        let shape = RoundedRectangle(cornerRadius: QuickTileMetrics.radius, style: .continuous)
        GeometryReader { proxy in
            let height = max(proxy.size.height, 1)
            let fill = height * CGFloat(min(1, max(0, level)))
            ZStack(alignment: .bottom) {
                shape.fill(.white.opacity(0.1))
                Rectangle()
                    .fill(.white)
                    .frame(height: fill)
                    .animation(.easeOut(duration: 0.08), value: level)
                // Light on the empty bar, dark where the white fill has reached it.
                icon(level).foregroundStyle(.white)
                icon(level).foregroundStyle(.black.opacity(0.75))
                    .mask(alignment: .bottom) {
                        Rectangle()
                            .frame(height: fill)
                            .animation(.easeOut(duration: 0.08), value: level)
                    }
            }
            .clipShape(shape)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let next = Float(min(1, max(0, 1 - value.location.y / height)))
                        dragged = next
                        source.set(next)
                    }
                    .onEnded { _ in dragged = nil }
            )
        }
        .frame(width: 34)
        .accessibilityElement()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text("\(Int((level * 100).rounded()))%"))
        .accessibilityAdjustableAction { direction in
            source.set(LevelMath.step(level, up: direction == .increment, fine: false))
        }
    }

    private func icon(_ level: Float) -> some View {
        Image(systemName: symbol(level))
            .font(Typo.text(12, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .padding(.bottom, 8)
    }
}
