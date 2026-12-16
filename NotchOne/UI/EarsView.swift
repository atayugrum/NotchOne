import SwiftUI

/// Small indicators either side of the closed notch.
struct EarsView: View {
    let content: EarContent
    let activity: ActivityState
    let notchSize: CGSize
    let earWidth: CGFloat
    /// The ears slide out of the notch when they appear.
    @State private var isShown = false

    var body: some View {
        VStack(spacing: 0) {
            if case .live(let item) = content, item.source == .notification {
                // Opens downward: nothing beside the notch but the pet, startled; everything under it.
                Color.clear.frame(height: notchSize.height)
                    .overlay(alignment: .leading) {
                        if activity.petInNotch {
                            PetMoment(animation: .alert, loops: false, height: notchSize.height)
                                .padding(.leading, Space.s)
                        }
                    }
                NotificationText(item: item)
            } else if let island = EarIsland.make(for: content, devices: activity.devices.devices) {
                Color.clear.frame(height: notchSize.height)
                EarIslandView(island: island)
            } else if case .nowPlaying = content, activity.earPreview, let info = activity.nowPlaying {
                sides
                TrackPreview(info: info, activity: activity)
            } else {
                sides
            }
        }
        .foregroundStyle(.white)
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.74).delay(0.04)) { isShown = true }
        }
    }

    /// A second activity, small, beside the main one.
    @ViewBuilder
    private var extra: some View {
        switch activity.earExtra {
        case .music:
            ArtworkView(image: activity.artwork, size: 14, cornerRadius: 3)
        case .live(let item):
            Image(systemName: item.symbol)
                .font(Typo.icon(10))
                .foregroundStyle(LiveStyle.tint(for: item))
        case .keepAwake:
            Image(systemName: "cup.and.saucer.fill")
                .font(Typo.icon(10))
                .foregroundStyle(.secondary)
        case nil:
            EmptyView()
        }
    }

    private var sides: some View {
        HStack(spacing: 0) {
            left
                .frame(width: earWidth, height: notchSize.height)
                .offset(x: isShown ? 0 : earWidth * 0.6)
                .opacity(isShown ? 1 : 0)
                .blur(radius: isShown ? 0 : 3)
            Color.clear.frame(width: notchSize.width)
            HStack(spacing: Space.xs) {
                right
                extra
            }
            .frame(width: earWidth, height: notchSize.height)
            .offset(x: isShown ? 0 : -earWidth * 0.6)
            .opacity(isShown ? 1 : 0)
            .blur(radius: isShown ? 0 : 3)
        }
    }

    @ViewBuilder
    private var left: some View {
        switch content {
        case .nowPlaying:
            let isPlaying = activity.nowPlaying?.isPlaying == true
            ArtworkView(image: activity.artwork, size: 21, cornerRadius: 6)
                // Paused: the cover settles back a little, like the Music app's.
                .scaleEffect(isPlaying ? 1 : 0.84)
                .opacity(isPlaying ? 1 : 0.6)
                .shadow(color: (activity.accent?.color ?? .clear).opacity(isPlaying ? 0.6 : 0), radius: 4)
                .id(activity.nowPlaying?.trackKey)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: isPlaying)
                .animation(.spring(response: 0.45, dampingFraction: 0.75), value: activity.nowPlaying?.trackKey)
        case .peek(.newFile(let url, _)):
            FileThumbnail(url: url, image: activity.peekThumbnail)
        case .live(let item):
            LiveLeading(item: item)
        case .keepAwake:
            Image(systemName: "cup.and.saucer.fill")
                .font(Typo.icon(11))
                .foregroundStyle(.secondary)
        case .pet:
            PetEar(brain: activity.pet, height: notchSize.height, outfit: activity.pashaOutfit)
        case .peek(.volume(let level, let muted)):
            Image(systemName: LevelSymbols.volume(level: level, muted: muted))
                .font(Typo.icon(13))
                .contentTransition(.symbolEffect(.replace))
        case .peek(.keyboardBacklight(let level)):
            Image(systemName: level <= 0 ? "light.min" : "light.max")
                .font(Typo.icon(13))
        case .peek(.brightness(let level)):
            Image(systemName: LevelSymbols.brightness(level: level))
                .font(Typo.icon(13))
                .contentTransition(.symbolEffect(.replace))
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var right: some View {
        switch content {
        case .nowPlaying:
            if activity.nowPlaying?.isPlaying == true, activity.petInNotch, PetSheet.golden != nil {
                PetMoment(animation: .music, height: notchSize.height)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else if activity.nowPlaying?.isPlaying == true {
                AudioBarsView(isPlaying: true, tint: activity.accent.map { NSColor($0.color) })
                    .frame(width: 20, height: 16)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else {
                Image(systemName: "pause.fill")
                    .font(Typo.icon(11))
                    .foregroundStyle(.secondary)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        case .peek(.newFile(let url, let isScreenshot)):
            Text(isScreenshot ? String(localized: "Screenshot") : url.lastPathComponent)
                .font(Typo.captionStrong)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, Space.xs)
                .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                .help("Drag into another app")
        case .live(let item):
            LiveTrailing(item: item)
        case .peek(.volume(let level, let muted)):
            LevelBar(level: muted ? 0 : level)
        case .peek(.brightness(let level)):
            LevelBar(level: level)
        case .peek(.keyboardBacklight(let level)):
            LevelBar(level: level)
        default:
            EmptyView()
        }
    }
}

/// A mini player below the closed notch while an ear is hovered: the track, the controls
/// and a thin progress line along the bottom.
private struct TrackPreview: View {
    let info: NowPlayingInfo
    let activity: ActivityState

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: Space.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(info.title).font(.system(size: 12, weight: .semibold))
                    if !info.artist.isEmpty {
                        Text(info.artist).font(Typo.micro).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: Space.xs)
                IconButton(symbol: "backward.fill", size: 10, frame: 24, label: "Previous") {
                    activity.player?.perform(.previous)
                }
                IconButton(symbol: info.isPlaying ? "pause.fill" : "play.fill", size: 13, frame: 26,
                           label: info.isPlaying ? "Pause" : "Play") {
                    activity.player?.perform(.playPause)
                }
                .contentTransition(.symbolEffect(.replace))
                IconButton(symbol: "forward.fill", size: 10, frame: 24, label: "Next") {
                    activity.player?.perform(.next)
                }
            }
            TimelineView(.animation(minimumInterval: 1, paused: !info.isPlaying)) { context in
                let position = info.position(at: context.date)
                let fraction = info.duration.map { $0 > 0 ? min(1, position / $0) : 0 } ?? 0
                GeometryReader { proxy in
                    Capsule()
                        .fill(.white.opacity(0.16))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(activity.accent?.color ?? .white)
                                .frame(width: proxy.size.width * fraction)
                        }
                }
                .frame(height: 3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: EarLayout.previewDrop)
        .padding(.horizontal, Space.m)
        .transition(.move(edge: .top).combined(with: .opacity))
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
        HStack(spacing: Space.s + 2) {
            Image(systemName: island.symbol)
                .font(.system(size: 20, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(island.title)
                    .font(Typo.body)
                    .lineLimit(1)
                if let detail = island.detail {
                    Text(detail)
                        .font(Typo.micro)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Space.s)
            ForEach(island.gauges) { gauge in
                VStack(spacing: 2) {
                    ZStack {
                        ProgressRing(fraction: Double(gauge.value) / 100, tint: gaugeTint(gauge), lineWidth: 2)
                        Text("\(gauge.value)")
                            .font(Typo.number(9, weight: .semibold))
                    }
                    .frame(width: 26, height: 26)
                    Text(gauge.label)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, Space.m + 2)
        .frame(maxWidth: .infinity, maxHeight: EarLayout.islandDrop)
    }

    private func gaugeTint(_ gauge: EarIsland.Gauge) -> Color {
        gauge.value <= DeviceBatteryLogic.lowLevel ? .red : .white
    }
}
