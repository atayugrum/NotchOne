import SwiftUI

/// Content of the expanded notch: a tab bar and the selected tab.
struct OpenNotchContent: View {
    @Bindable var model: NotchViewModel
    /// Album tint for the artwork glow, or nil.
    let accent: Color?

    var body: some View {
        Group {
            if let page = model.settingsPage {
                NotchSettingsView(model: model, page: page)
                    .transition(.blurReplace)
            } else if model.showsCompact {
                CompactNotchContent(model: model)
                    .transition(.blurReplace)
            } else {
                tabs
            }
        }
        .foregroundStyle(.white)
    }

    private var tabs: some View {
        let activity = model.activity
        let forward = model.tabMovesForward
        return VStack(spacing: Space.s) {
            ZStack(alignment: .topLeading) {
                if model.isDropTargeted {
                    DropZonesView(model: model)
                        .transition(.blurReplace)
                } else if !model.convertURLs.isEmpty {
                    ConvertPicker(model: model)
                        .transition(.blurReplace)
                } else if let step = model.tourStep {
                    OnboardingCard(model: model, step: step)
                        .transition(.blurReplace)
                } else {
                    Group {
                        switch model.selectedTab {
                        case .home: IslandHome(model: model)
                        case .nowPlaying: NowPlayingPanel(activity: activity, glow: accent)
                        case .weather: WeatherPanel(weather: activity.weather)
                        case .shelf: ShelfView(shelf: activity.shelf, isDropTargeted: model.isDropTargeted) {
                            FilePicker.chooseFiles { [weak model] urls in
                                activity.shelf.add(urls)
                                // The notch closed when the pointer went to the dialog: bring the
                                // shelf back to show what was added.
                                model?.show(.shelf)
                                model?.hold()
                            }
                        }
                        case .clipboard: ClipboardPanel(clipboard: activity.clipboard, notes: activity.notes, translate: activity.translate, model: model)
                        case .search: SearchPanel(model: model)
                        case .translate: TranslatePanel(store: activity.translate, model: model)
                        case .system: SystemPanel(system: activity.system, devices: activity.devices)
                        case .notes: NotesPanel(notes: activity.notes, model: model)
                        case .notifications: NotificationsPanel(live: activity.live)
                        case .mirror: MirrorPanel(activity: activity)
                        case .displays: DisplaysPanel(model: model)
                        case .pasha: PashaPanel(activity: activity)
                        }
                    }
                    .id(model.selectedTab)
                    // The tab slides away and the next one slides in, the way the dock moved.
                    // With Reduce Motion they cross-fade.
                    .transition(Motion.isReduced ? .opacity : .asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity).combined(with: .scale(scale: 0.94)),
                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity).combined(with: .scale(scale: 0.94))
                    ))
                }
            }
            // minHeight 0: a tab taller than its room is cut off above the bottom bar. Without
            // it the frame grows to the tab, and the whole page slides down off the notch.
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            // A tab taller than its room stops above the bottom bar instead of running into it.
            // Now Playing always fits, and the glow round its artwork needs the room.
            .clipShape(Rectangle().inset(by: model.selectedTab == .nowPlaying ? -80 : -6))

            Group {
                if model.isDropTargeted {
                    DragHeader(urls: model.dragURLs)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                } else {
                    bottomBar
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Status on the left (Home has its own), the page dots in the middle, Settings on
    /// the right.
    private var bottomBar: some View {
        // Three columns: the sides share what the dots leave, so nothing runs into them.
        HStack(spacing: Space.s) {
            // A ZStack, not a Group: on Home the column is empty, and an empty Group drops
            // its frame, which pushed the icons off centre.
            ZStack(alignment: .leading) {
                Color.clear.frame(height: 0)
                if model.selectedTab != .home {
                    ViewThatFits(in: .horizontal) {
                        HeaderStatus(model: model, clock: .time)
                        HeaderStatus(model: model, clock: .none)
                        Color.clear.frame(width: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PageDots(model: model)
                .fixedSize()
                .layoutPriority(1)
                .spotlight(.tabBar, in: model)
            HStack(spacing: 0) {
                if model.mode == .compact {
                    IconButton(symbol: "rectangle.compress.vertical", size: 11, frame: 24, label: "Back to compact") {
                        model.collapse()
                    }
                }
                IconButton(symbol: "gearshape", size: 12, frame: 24, label: "Settings") {
                    model.openSettings(.general)
                }
            }
            .foregroundStyle(Palette.dim)
            .spotlight(.actions, in: model)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 22)
    }
}

/// Focus, weather, battery and the clock, on the right of the header.
struct HeaderStatus: View {
    enum Clock { case full, time, none }

    let model: NotchViewModel
    let clock: Clock
    @AppStorage(SettingsKey.hiddenHeaderItems) private var hidden = ""

    private func shows(_ item: HeaderItem) -> Bool {
        !LayoutLogic.contains(item.rawValue, in: hidden)
    }

    var body: some View {
        let activity = model.activity
        HStack(spacing: Space.m) {
            if activity.isFocused, shows(.focus) {
                Image(systemName: "moon.fill")
                    .font(Typo.icon(12))
                    .foregroundStyle(.indigo)
                    .help("A Focus is on")
                    .accessibilityLabel("Focus is on")
            }
            if shows(.weather), model.selectedTab != .weather, model.selectedTab != .home, model.tabs.contains(.weather),
               let snapshot = activity.weather.badgeSnapshot() {
                WeatherBadge(snapshot: snapshot) {
                    withAnimation(Motion.tab) { model.show(.weather) }
                }
            }
            if let battery = activity.battery, shows(.battery) {
                BatteryBadge(status: battery)
            }
            if clock != .none, shows(.clock) {
                TimelineView(.everyMinute) { context in
                    Group {
                        if clock == .full {
                            Text(context.date, format: .dateTime.weekday(.abbreviated).day().month().hour().minute())
                        } else {
                            Text(context.date, format: .dateTime.hour().minute())
                        }
                    }
                    .font(Typo.number(12, weight: .medium))
                    .foregroundStyle(Palette.dim)
                }
            }
        }
        .fixedSize()
    }
}

struct BatteryBadge: View {
    let status: BatteryStatus

    var body: some View {
        HStack(spacing: Space.xs) {
            Text("\(status.percent)%")
                .font(Typo.number(12, weight: .medium))
            Image(systemName: status.symbolName)
                .font(Typo.text(14))
                .symbolRenderingMode(.hierarchical)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery")
        .accessibilityValue("\(status.percent)%")
    }

    private var color: Color {
        if status.isPluggedIn { return .green }
        if status.isLow { return .red }
        return Palette.dim
    }
}
