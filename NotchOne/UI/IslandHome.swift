import SwiftUI

/// Home in the "Ada" style: no boxes, one thing large (what's playing, a live activity,
/// or the time) and a quiet line of status under it.
struct IslandHome: View {
    let model: NotchViewModel

    private var activity: ActivityState { model.activity }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            hero
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            IslandStatusLine(model: model)
        }
        .padding(.horizontal, Space.xs)
    }

    @ViewBuilder
    private var hero: some View {
        if let info = activity.nowPlaying {
            IslandMusic(activity: activity, info: info) { model.selectTab(.nowPlaying) }
        } else if let top = activity.live.top {
            IslandLive(item: top, count: activity.live.items.count)
        } else {
            IslandToday(model: model)
        }
    }
}

// MARK: - Heroes

private struct IslandMusic: View {
    let activity: ActivityState
    let info: NowPlayingInfo
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.l) {
                ArtworkView(image: activity.artwork, size: 64, cornerRadius: 16, glow: activity.accent?.color)
                    .opensPlayer(activity)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(.system(size: 18, weight: .semibold))
                    Text(info.artist.isEmpty ? (AppInfo.name(for: info.appBundleID) ?? "") : info.artist)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .contentShape(Rectangle())
                .onTapGesture(perform: open)
                Spacer(minLength: Space.s)
                HStack(spacing: 2) {
                    IconButton(symbol: info.isPlaying ? "pause.fill" : "play.fill", size: 22, frame: 40,
                               label: info.isPlaying ? "Pause" : "Play") {
                        activity.player?.perform(.playPause)
                    }
                    IconButton(symbol: "forward.fill", size: 16, frame: 36, label: "Next") {
                        activity.player?.perform(.next)
                    }
                }
            }
            IslandProgress(info: info)
        }
    }
}

/// A thin bar across the width; the time left at its end.
private struct IslandProgress: View {
    let info: NowPlayingInfo

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !info.isPlaying)) { context in
            let position = info.position(at: context.date)
            let fraction = info.duration.map { $0 > 0 ? min(1, position / $0) : 0 } ?? 0
            HStack(spacing: Space.s) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(.white.opacity(0.18))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.white).frame(width: proxy.size.width * fraction)
                        }
                }
                .frame(height: 4)
                Text(info.duration.map { "-" + TimeFormatting.clock($0 - position) } ?? "")
                    .font(Typo.number(11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct IslandLive: View {
    let item: LiveActivity
    let count: Int

    var body: some View {
        HStack(spacing: Space.l) {
            LiveLeading(item: item)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 18, weight: .semibold))
                Text(count > 1 ? String(localized: "+\(count - 1) more") : LiveStyle.subtitle(for: item))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
    }
}

/// Nothing playing: today at a glance (the time, the next event, the coming hours) and
/// big buttons for what you reach for most.
private struct IslandToday: View {
    let model: NotchViewModel
    @AppStorage(SettingsKey.weatherUnit) private var unit = SettingsDefault.weatherUnit

    private var activity: ActivityState { model.activity }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .top) {
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(context.date, format: .dateTime.hour().minute())
                            .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                        Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: Space.l)
                NextEvent(calendar: activity.calendar)
            }
            if let snapshot = activity.weather.snapshot, !snapshot.hours.isEmpty {
                HourStrip(snapshot: snapshot, unit: unit)
                    .contentShape(Rectangle())
                    .onTapGesture { model.selectTab(.weather) }
            }
            QuickActions(model: model)
        }
    }
}

/// The event on now or next, with how long until it starts; or a button to show it.
private struct NextEvent: View {
    let calendar: CalendarStore

    var body: some View {
        switch calendar.access {
        case .granted:
            if let event = calendar.next {
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(event.title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(when(event, now: context.date))
                            .font(.system(size: 12))
                            .foregroundStyle(event.start <= context.date ? Color.orange : .secondary)
                    }
                }
                .frame(maxWidth: 220, alignment: .trailing)
            } else {
                Label("Nothing else today", systemImage: "calendar")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        case .notAsked:
            PillButton(title: "Show my next event", symbol: "calendar") { calendar.requestAccess() }
        case .denied:
            EmptyView()
        }
    }

    private func when(_ event: UpcomingEvent, now: Date) -> String {
        let start = event.start.formatted(.dateTime.hour().minute())
        if event.start <= now {
            return String(localized: "Now · until \(event.end.formatted(.dateTime.hour().minute()))")
        }
        let minutes = Int(event.start.timeIntervalSince(now) / 60)
        if minutes < 60 { return String(localized: "\(start) · in \(minutes) min") }
        return start
    }
}

/// The next hours of weather in one row.
private struct HourStrip: View {
    let snapshot: WeatherSnapshot
    let unit: WeatherUnit

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(snapshot.hours.prefix(7).enumerated()), id: \.offset) { index, hour in
                VStack(spacing: 3) {
                    Text(index == 0 ? String(localized: "weather.now", defaultValue: "Now") : label(hour.time))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Image(systemName: hour.condition.symbol(isDay: hour.isDay))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 14))
                        .frame(height: 16)
                    Text(WeatherLogic.format(hour.temperature, unit: unit))
                        .font(Typo.number(13, weight: .medium))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func label(_ time: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .abbreviated))
        style.timeZone = TimeZone(secondsFromGMT: snapshot.utcOffsetSeconds) ?? .current
        return time.formatted(style)
    }
}

/// Big round buttons, Control Center style: filled while on.
private struct QuickActions: View {
    let model: NotchViewModel

    private var activity: ActivityState { model.activity }

    var body: some View {
        HStack(spacing: 0) {
            button("cup.and.saucer.fill", String(localized: "Keep Awake"), isOn: activity.keepAwake.isOn, tint: .green) {
                activity.toggleKeepAwake()
            }
            button("lock.fill", String(localized: "Lock")) {
                model.close()
                MacLock.lock()
            }
            if let console = consoleAction {
                button(console.symbol, console.title, isOn: console.isOn, tint: .blue) {
                    Task { await DisplayController.shared.toggleConsole() }
                }
            }
            button("magnifyingglass", String(localized: "Search")) {
                if let openSearch = model.openSearch { openSearch() } else { model.show(.search) }
            }
            button("doc.on.clipboard", String(localized: "Clipboard")) { model.selectTab(.clipboard) }
            button("tray.full", String(localized: "Shelf")) { model.selectTab(.shelf) }
        }
    }

    /// "PS5" while the monitor shows the Mac, "Mac" while it shows the console.
    private var consoleAction: (symbol: String, title: String, isOn: Bool)? {
        guard DisplayControl.isEnabled else { return nil }
        let controller = DisplayController.shared
        guard let display = controller.displays.first(where: { controller.consoleInput(of: $0) != nil }),
              let console = controller.consoleInput(of: display) else { return nil }
        return display.isOnConsole
            ? ("laptopcomputer", String(localized: "Back to Mac"), true)
            : ("gamecontroller.fill", console.name, false)
    }

    private func button(_ symbol: String, _ title: String, isOn: Bool = false, tint: Color = .white, action: @escaping () -> Void) -> some View {
        QuickActionButton(symbol: symbol, title: title, isOn: isOn, tint: tint, action: action)
            .frame(maxWidth: .infinity)
    }
}

private struct QuickActionButton: View {
    let symbol: String
    let title: String
    let isOn: Bool
    let tint: Color
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isOn ? .white : .primary)
                    .frame(width: 38, height: 38)
                    .background(
                        isOn ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.white.opacity(isHovering ? 0.2 : 0.12)),
                        in: Circle()
                    )
                    .scaleEffect(isHovering ? 1.06 : 1)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
        .accessibilityLabel(title)
    }
}

// MARK: - Status line

/// Weather, battery, Keep Awake and the time in one quiet line, like the Ada mock-up.
private struct IslandStatusLine: View {
    let model: NotchViewModel
    @AppStorage(SettingsKey.weatherUnit) private var unit = SettingsDefault.weatherUnit

    private var activity: ActivityState { model.activity }
    /// The clock hero already shows the time and weather.
    private var heroIsClock: Bool { activity.nowPlaying == nil && activity.live.top == nil }

    var body: some View {
        HStack(spacing: Space.l) {
            if !heroIsClock, let snapshot = activity.weather.badgeSnapshot() {
                item(snapshot.condition.symbol(isDay: snapshot.isDay), multicolor: true) {
                    Text(WeatherLogic.format(snapshot.temperature, unit: unit)) +
                        Text(activity.weather.placeName.map { " \($0)" } ?? "")
                }
            }
            if let battery = activity.battery {
                item(battery.symbolName, tint: battery.isPluggedIn ? .green : battery.isLow ? .red : nil) {
                    Text(battery.isPluggedIn ? "\(battery.percent)% · charging" : "\(battery.percent)%")
                }
            }
            ForEach(activity.devices.devices.prefix(2)) { device in
                item(device.symbol) { Text(device.lowest.map { "\(device.name) \($0)%" } ?? device.name) }
            }
            if activity.keepAwake.isOn, !heroIsClock {
                item("cup.and.saucer.fill", tint: .green) { Text("Awake") }
            }
            Spacer(minLength: 0)
            if !heroIsClock {
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(Typo.number(12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func item(_ symbol: String, tint: Color? = nil, multicolor: Bool = false, @ViewBuilder text: () -> Text) -> some View {
        HStack(spacing: Space.xs + 1) {
            Image(systemName: symbol)
                .symbolRenderingMode(multicolor ? .multicolor : .hierarchical)
                .foregroundStyle(tint ?? .secondary)
            text()
        }
    }
}
