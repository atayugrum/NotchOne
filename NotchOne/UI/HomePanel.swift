import SwiftUI

/// Home tab: boxes laid out by a template, each holding the card chosen for it.
struct HomePanel: View {
    let model: NotchViewModel
    @AppStorage(SettingsKey.homeTemplate) private var template = SettingsDefault.homeTemplate
    @AppStorage(SettingsKey.homeSlots) private var savedSlots = SettingsDefault.homeSlots

    var body: some View {
        VStack(spacing: Space.s) {
            if model.isEditingHome {
                TemplatePicker(selection: $template)
            }
            boxes
        }
        .onDisappear { model.isEditingHome = false }
    }

    private var boxes: some View {
        let slots = HomeLogic.slots(savedSlots)
        return GeometryReader { proxy in
            VStack(spacing: Space.s) {
                ForEach(Array(template.rows.enumerated()), id: \.offset) { rowIndex, spans in
                    let first = HomeLogic.firstSlot(ofRow: rowIndex, in: template)
                    HStack(spacing: Space.s) {
                        ForEach(Array(spans.enumerated()), id: \.offset) { offset, span in
                            box(first + offset, span: span, card: slots[first + offset])
                                .frame(width: HomeLogic.width(span: span, count: spans.count, in: proxy.size.width, spacing: Space.s))
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }

    @ViewBuilder
    private func box(_ index: Int, span: Int, card: HomeCard?) -> some View {
        if model.isEditingHome {
            HomeBoxPicker(
                card: card,
                options: HomeLogic.options(forSlot: index, in: HomeLogic.slots(savedSlots), template: template)
            ) { chosen in
                savedSlots = HomeLogic.encode(HomeLogic.assign(chosen, to: index, in: HomeLogic.slots(savedSlots)))
            }
        } else if let card {
            HomeCardView(card: card, isWide: span >= 3, model: model)
        } else {
            Color.clear
        }
    }
}

/// Small drawings of the templates.
private struct TemplatePicker: View {
    @Binding var selection: HomeTemplate

    var body: some View {
        HStack(spacing: Space.s) {
            ForEach(HomeTemplate.allCases) { template in
                Button {
                    withAnimation(Motion.tab) { selection = template }
                } label: {
                    VStack(spacing: 2) {
                        ForEach(Array(template.rows.enumerated()), id: \.offset) { _, spans in
                            HStack(spacing: 2) {
                                ForEach(Array(spans.enumerated()), id: \.offset) { _, span in
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(.white.opacity(selection == template ? 0.9 : 0.4))
                                        .frame(width: CGFloat(span) * 5.5 + CGFloat(span / 2 - 1) * 2, height: 7)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Space.s)
                    .frame(height: 26)
                    .background(.white.opacity(selection == template ? 0.16 : 0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(template.title)
                .accessibilityLabel(template.title)
            }
            Spacer(minLength: 0)
            Text("Click a box to choose what goes in it")
                .font(Typo.micro)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// A box while Home is being edited: a menu of what can go in it.
private struct HomeBoxPicker: View {
    let card: HomeCard?
    let options: [HomeCard]
    let choose: (HomeCard?) -> Void

    var body: some View {
        Menu {
            ForEach(options) { option in
                Button {
                    choose(option)
                } label: {
                    Label(option.title, systemImage: option.symbol)
                }
            }
            Divider()
            Button("Empty") { choose(nil) }
        } label: {
            HStack(spacing: Space.xs) {
                Image(systemName: card?.symbol ?? "plus")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text(card?.title ?? String(localized: "Empty"))
                    .font(Typo.captionStrong)
                    .foregroundStyle(card == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassCard()
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
    }
}

private struct HomeCardView: View {
    let card: HomeCard
    let isWide: Bool
    let model: NotchViewModel
    @State private var isHovering = false

    private var activity: ActivityState { model.activity }

    var body: some View {
        content
            .padding(.horizontal, Space.s + 2)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .glassCard(highlighted: isHovering && isClickable)
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
            .onTapGesture {
                if let tab = card.tab {
                    withAnimation(Motion.tab) { model.show(tab) }
                } else if card == .keepAwake {
                    activity.toggleKeepAwake()
                } else if card == .activity, let top = activity.live.top, top.source != .meeting {
                    // A notification: go to its app. Anything else: clear it.
                    if top.appPID != nil {
                        activity.live.activate(top)
                    } else {
                        activity.live.dismiss(top.id)
                    }
                }
            }
            .help(card.tab.map { String(localized: "Open \($0.title)") } ?? card.title)
    }

    private var isClickable: Bool {
        card.tab != nil || card == .activity || card == .keepAwake
    }

    /// Every card has the same anatomy: a glyph on the left, a title and a detail line,
    /// and an optional control on the right. With nothing to show, it says what it's for.
    @ViewBuilder
    private var content: some View {
        switch card {
        case .nowPlaying:
            if let info = activity.nowPlaying {
                CardRow(
                    title: info.title,
                    detail: info.artist.isEmpty ? (AppInfo.name(for: info.appBundleID) ?? "") : info.artist
                ) {
                    ArtworkView(image: activity.artwork, size: isWide ? 40 : 30, cornerRadius: isWide ? 8 : 7)
                        .opensPlayer(activity)
                } accessory: {
                    HStack(spacing: 0) {
                        if isWide {
                            IconButton(symbol: "backward.fill", size: 12, frame: 30, label: "Previous") {
                                activity.player?.perform(.previous)
                            }
                        }
                        IconButton(symbol: info.isPlaying ? "pause.fill" : "play.fill", size: 15, frame: 32,
                                   label: info.isPlaying ? "Pause" : "Play") {
                            activity.player?.perform(.playPause)
                        }
                        if isWide {
                            IconButton(symbol: "forward.fill", size: 12, frame: 30, label: "Next") {
                                activity.player?.perform(.next)
                            }
                        }
                    }
                }
            } else {
                placeholder(String(localized: "Not playing"))
            }
        case .weather:
            if let snapshot = activity.weather.badgeSnapshot() {
                WeatherGlance(snapshot: snapshot)
            } else {
                placeholder(String(localized: "Not available yet"))
            }
        case .battery:
            if let battery = activity.battery {
                CardRow(
                    title: "\(battery.percent)%",
                    detail: battery.isPluggedIn ? String(localized: "Charging") : String(localized: "On battery"),
                    numeric: true
                ) {
                    CardGlyph(
                        symbol: battery.symbolName,
                        tint: battery.isPluggedIn ? .green : battery.isLow ? .red : .white,
                        isActive: battery.isPluggedIn || battery.isLow
                    )
                }
            } else {
                placeholder(String(localized: "No battery"))
            }
        case .activity:
            if let top = activity.live.top {
                CardRow(
                    title: top.title,
                    detail: activity.live.items.count > 1 ? String(localized: "+\(activity.live.items.count - 1) more") : LiveStyle.subtitle(for: top)
                ) {
                    LiveLeading(item: top).frame(width: CardGlyph.size, height: CardGlyph.size)
                } accessory: {
                    if case .meeting(let mic, _, let muted) = top.status, mic || muted, let toggle = activity.onToggleMicMute {
                        IconButton(symbol: muted ? "mic.slash.fill" : "mic.fill", size: 13, frame: 30,
                                   label: muted ? "Unmute" : "Mute", action: toggle)
                    }
                }
            } else {
                placeholder(String(localized: "You're all caught up"))
            }
        case .devices:
            let devices = activity.devices.devices
            if let first = devices.first {
                CardRow(
                    title: "\(first.name) \(first.lowest.map { "\($0)%" } ?? "")",
                    detail: devices.count > 1
                        ? devices.dropFirst().prefix(2).map { "\($0.name) \($0.lowest.map { "\($0)%" } ?? "")" }.joined(separator: " · ")
                        : String(localized: "Connected device")
                ) {
                    CardGlyph(symbol: first.symbol, tint: .blue, isActive: true)
                }
            } else {
                placeholder(String(localized: "No devices connected"))
            }
        case .system:
            SystemGlance(system: activity.system)
        case .notes:
            if !activity.notes.isEmpty {
                CardRow(
                    title: activity.notes.firstLine ?? "",
                    detail: String(localized: "\(activity.notes.text.count) characters")
                ) {
                    CardGlyph(symbol: "note.text", tint: .yellow, isActive: true)
                }
            } else {
                placeholder(String(localized: "Write a note"))
            }
        case .clipboard:
            if let item = activity.clipboard.items.first {
                CardRow(title: Self.preview(item), detail: item.copiedAt.formatted(.relative(presentation: .named))) {
                    CardGlyph(symbol: "doc.on.clipboard", tint: .orange, isActive: true)
                }
            } else {
                placeholder(String(localized: "Copied items show up here"))
            }
        case .keepAwake:
            let isOn = activity.keepAwake.isOn
            CardRow(
                title: String(localized: "Keep Awake"),
                detail: isOn ? String(localized: "On") : String(localized: "Off")
            ) {
                CardGlyph(symbol: isOn ? "cup.and.saucer.fill" : "cup.and.saucer", tint: .green, isActive: isOn)
            }
        case .shelf:
            if let first = activity.shelf.items.first {
                CardRow(title: String(localized: "\(activity.shelf.items.count) files"), detail: first.lastPathComponent) {
                    CardGlyph(symbol: "tray.full", tint: .teal, isActive: true)
                }
            } else {
                placeholder(String(localized: "Drop files to keep them here"))
            }
        }
    }

    /// The card's name and what it's for, while it has nothing to show.
    private func placeholder(_ detail: String) -> some View {
        CardRow(title: card.title, detail: detail, isQuiet: true) {
            CardGlyph(symbol: card.symbol, tint: card.tint, isActive: false)
        }
    }

    private static func preview(_ item: ClipboardItem) -> String {
        switch item.content {
        case .text(let text):
            text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        case .image: String(localized: "Image")
        case .files(let urls): urls.first?.lastPathComponent ?? String(localized: "Files")
        }
    }
}

private extension HomeCard {
    /// The card's colour, used for its glyph.
    var tint: Color {
        switch self {
        case .nowPlaying: .pink
        case .weather: .blue
        case .battery: .green
        case .activity: .red
        case .devices: .blue
        case .system: .green
        case .notes: .yellow
        case .clipboard: .orange
        case .shelf: .teal
        case .keepAwake: .green
        }
    }
}

/// Weather symbol, temperature and conditions, for Home.
struct WeatherGlance: View {
    let snapshot: WeatherSnapshot
    @AppStorage(SettingsKey.weatherUnit) private var unit = SettingsDefault.weatherUnit

    var body: some View {
        CardRow(
            title: WeatherLogic.format(snapshot.temperature, unit: unit),
            detail: snapshot.condition.title,
            numeric: true
        ) {
            Image(systemName: snapshot.condition.symbol(isDay: snapshot.isDay))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 15))
                .frame(width: CardGlyph.size, height: CardGlyph.size)
                .background(.white.opacity(0.1), in: Circle())
        }
    }
}

/// CPU and memory for the Home card; measures only while it shows.
private struct SystemGlance: View {
    let system: SystemMonitorStore

    var body: some View {
        CardRow(
            title: String(localized: "CPU \(percent(system.current?.cpu))"),
            detail: String(localized: "Memory \(percent(system.current?.memory))"),
            numeric: true
        ) {
            CardGlyph(symbol: "gauge.with.dots.needle.33percent", tint: .green, isActive: false)
        }
        .animation(Motion.quick, value: system.current?.cpu)
        .onAppear { system.startWatching() }
        .onDisappear { system.stopWatching() }
    }

    private func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "–"
    }
}
