import CoreAudio
import SwiftUI

struct NowPlayingPanel: View {
    let activity: ActivityState
    /// Album tint for the glow behind the artwork, or nil.
    var glow: Color?

    /// The cover fills the tab's height (within reason), so a large notch isn't a small
    /// player stuck to the top with empty glass below.
    static func artworkSize(for room: CGSize) -> CGFloat {
        min(max(132, room.height - 16), 220, room.width * 0.34)
    }

    var body: some View {
        GeometryReader { room in
            let art = Self.artworkSize(for: room.size)
            player(artwork: art)
                .frame(width: room.size.width, height: room.size.height, alignment: .leading)
        }
    }

    private func player(artwork art: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let info = activity.nowPlaying {
                HStack(spacing: Space.l + 2) {
                    ArtworkView(image: activity.artwork, size: art, cornerRadius: art * 0.18, glow: glow)
                        .opensPlayer(activity)
                        .id(info.trackKey)
                        .transition(.scale(scale: Motion.isReduced ? 1 : 0.85).combined(with: .opacity))
                        .animation(Motion.spring(response: 0.45, damping: 0.75), value: info.trackKey)
                    VStack(alignment: .leading, spacing: Space.s) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(info.title)
                                    .font(Typo.text(art >= 170 ? 24 : 20, weight: .semibold))
                                Text(subtitle(for: info))
                                    .font(Typo.text(art >= 170 ? 15 : 13))
                                    .foregroundStyle(Palette.dim)
                            }
                            .lineLimit(1)
                            Spacer(minLength: Space.s)
                            OutputPicker(activity: activity)
                        }

                        PlaybackProgress(info: info)
                        PlayerControls(isPlaying: info.isPlaying) { command in
                            activity.player?.perform(command)
                        }
                    }
                }
            } else {
                CardMessage(
                    symbol: "music.note", tint: .pink, title: "Nothing playing",
                    detail: "Play something in Music, Spotify or a browser"
                )
            }

            if let denied = activity.automationDenied {
                AutomationHint(app: denied)
            } else if activity.controlsNeedAccessibility, !AccessibilityAccess.isAllowed, let info = activity.nowPlaying {
                AccessibilityHint(appName: AppInfo.name(for: info.appBundleID) ?? "this app")
            }
        }
    }

    private func subtitle(for info: NowPlayingInfo) -> String {
        let parts = [info.artist, info.album].filter { !$0.isEmpty }
        if !parts.isEmpty { return parts.joined(separator: " — ") }
        // Web video often has no artist or album; show which app is playing instead.
        return AppInfo.name(for: info.appBundleID) ?? ""
    }
}

private struct PlaybackProgress: View {
    let info: NowPlayingInfo

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !info.isPlaying)) { context in
            let position = info.position(at: context.date)
            let fraction = info.duration.map { $0 > 0 ? position / $0 : 0 } ?? 0

            HStack(spacing: 8) {
                Text(TimeFormatting.clock(position))
                ProgressBar(fraction: fraction)
                Text(info.duration.map { "-" + TimeFormatting.clock($0 - position) } ?? "--:--")
            }
            .font(Typo.number(10, weight: .medium))
            .foregroundStyle(Palette.dim)
        }
    }
}

private struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Palette.track)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.9))
                        .frame(width: proxy.size.width * min(1, max(0, fraction)))
                }
        }
        .frame(height: 4)
    }
}

private struct PlayerControls: View {
    let isPlaying: Bool
    let action: (PlayerCommand) -> Void

    var body: some View {
        HStack(spacing: Space.l) {
            IconButton(symbol: "backward.fill", size: 18, frame: 40, label: "Previous track") { action(.previous) }
            IconButton(
                symbol: isPlaying ? "pause.fill" : "play.fill",
                size: 28,
                frame: 52,
                label: isPlaying ? "Pause" : "Play"
            ) { action(.playPause) }
            IconButton(symbol: "forward.fill", size: 18, frame: 40, label: "Next track") { action(.next) }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct AccessibilityHint: View {
    let appName: String

    private var text: Text {
        if let steps = AccessibilityAccess.steps(for: .current) {
            return Text("To control \(appName)") + Text(verbatim: ": ") + Text(steps)
        }
        return Text("Allow NotchOne in Privacy & Security → Accessibility to control \(appName)")
    }

    var body: some View {
        Button {
            AccessibilityAccess.openList()
        } label: {
            Label { text } icon: { Image(systemName: "lock.shield") }
                .font(Typo.micro)
                .multilineTextAlignment(.leading)
                .lineLimit(AccessibilityAccess.addedByHand ? 3 : 1)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.orange)
    }
}

private struct AutomationHint: View {
    let app: PlayerApp

    var body: some View {
        Button {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            Label("Allow NotchOne to control \(app.displayName) in Privacy & Security → Automation", systemImage: "lock.shield")
                .font(Typo.micro)
                .lineLimit(1)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.orange)
    }
}

extension View {
    /// Clicking the album art opens the app that's playing.
    func opensPlayer(_ activity: ActivityState) -> some View {
        let label: LocalizedStringKey = "Open \(AppInfo.name(for: activity.nowPlaying?.playerBundleID) ?? String(localized: "the player"))"
        return clickable(label) { activity.openPlayingApp() }
            .help(label)
    }
}

/// Picks where sound plays.
struct OutputPicker: View {
    let activity: ActivityState
    @State private var devices: [AudioOutput.Device] = []
    @State private var current: AudioDeviceID?

    var body: some View {
        Menu {
            ForEach(devices) { device in
                Button {
                    AudioOutput.setDefault(device.id)
                    current = device.id
                    activity.showPeek(.output(name: device.name))
                } label: {
                    if device.id == current {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Text(device.name)
                    }
                }
            }
        } label: {
            Image(systemName: "hifispeaker")
                .font(Typo.icon(12))
                .foregroundStyle(Palette.dim)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Sound output")
        .accessibilityLabel("Sound output")
        .onAppear(perform: refresh)
        .onHover { if $0 { refresh() } }
    }

    private func refresh() {
        devices = AudioOutput.devices()
        current = AudioOutput.defaultDevice()
    }
}
