import SwiftUI

/// An event under the closed notch, at the notch's width: nothing ever shows beside it.
struct EarsView: View {
    let content: EarContent
    let activity: ActivityState
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)
            event
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var event: some View {
        switch content {
        case .music:
            // Across the whole strip, in the album's colours.
            AudioBarsView(isPlaying: true, palette: activity.palette.map { NSColor($0.color) })
                .frame(maxWidth: .infinity)
                .frame(height: 16)
                .padding(.horizontal, Space.m)
                .padding(.bottom, Space.xs)
                .accessibilityElement()
                .accessibilityLabel(Text("Now Playing") + Text(verbatim: ", \(activity.nowPlaying?.title ?? "")"))
        case .pet:
            PetEar(brain: activity.pet, height: EarLayout.petHeight, outfit: activity.pashaOutfit)
                .frame(width: EarLayout.petHeight * 1.6, height: EarLayout.petHeight)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: RoamingPet.name))
        case .live(let item) where item.source == .notification:
            NotificationText(item: item)
        case .peek(.volume(let level, let muted)):
            LevelRow(name: "Volume", symbol: LevelSymbols.volume(level: level, muted: muted), level: muted ? 0 : level)
        case .peek(.brightness(let level)):
            LevelRow(name: "Brightness", symbol: LevelSymbols.brightness(level: level), level: level)
        case .peek(.keyboardBacklight(let level)):
            LevelRow(name: "Keyboard light", symbol: level <= 0 ? "light.min" : "light.max", level: level)
        case .peek(.newFile(let url, let isScreenshot)):
            HStack(spacing: Space.s) {
                FileThumbnail(url: url, image: activity.peekThumbnail)
                Text(isScreenshot ? String(localized: "Screenshot") : url.lastPathComponent)
                    .font(Typo.captionStrong)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.m)
            .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            .help("Drag into another app")
        default:
            // Everything else, a finished job or a message included: a title and its detail
            // (a link's "From a link" too, so a web page can't pass for the system).
            if let island = EarIsland.make(for: content, devices: activity.devices.devices) {
                EarIslandView(island: island)
            }
        }
    }
}

/// A level (volume, brightness) as its symbol and a bar across the notch.
private struct LevelRow: View {
    let name: LocalizedStringKey
    let symbol: String
    let level: Float

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: Space.s) {
                Image(systemName: symbol)
                    .font(Typo.icon(12))
                    .frame(width: 18)
                    .contentTransition(.symbolEffect(.replace))
                LevelBar(level: level, width: max(20, proxy.size.width - 18 - Space.s - Space.m * 2))
            }
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(name) + Text(verbatim: " ") + Text("\(Int((level * 100).rounded()))%"))
    }
}

/// A short event under the closed notch, in the same rings the System tab's language uses.
private struct EarIslandView: View {
    let island: EarIsland

    private var tint: Color {
        switch island.tint {
        case .neutral: .white
        case .green: .green
        case .red: .red
        case .indigo: .indigo
        }
    }

    var body: some View {
        // The notch is narrow: the event on one row; one gauge beside it, several on a row
        // of their own.
        VStack(spacing: Space.s) {
            HStack(spacing: Space.s) {
                Image(systemName: island.symbol)
                    .font(Typo.text(16, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(tint)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(island.title)
                        .font(Typo.captionStrong)
                        .lineLimit(1)
                    if let detail = island.detail {
                        Text(detail)
                            .font(Typo.micro)
                            .foregroundStyle(Palette.dim)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if island.gauges.count == 1, let gauge = island.gauges.first {
                    gaugeView(gauge)
                }
            }
            if island.gauges.count > 1 {
                HStack(spacing: Space.m) {
                    ForEach(island.gauges) { gaugeView($0) }
                }
            }
        }
        .padding(.horizontal, Space.m)
        .padding(.bottom, Space.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func gaugeView(_ gauge: EarIsland.Gauge) -> some View {
        VStack(spacing: 2) {
            ZStack {
                ProgressRing(fraction: Double(gauge.value) / 100, tint: gaugeTint(gauge), lineWidth: 2)
                Text("\(gauge.value)")
                    .font(Typo.number(9, weight: .semibold))
            }
            .frame(width: 26, height: 26)
            Text(gauge.label)
                .font(Typo.text(8, weight: .medium))
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
        }
    }

    private func gaugeTint(_ gauge: EarIsland.Gauge) -> Color {
        gauge.value <= DeviceBatteryLogic.lowLevel ? .red : .white
    }
}
