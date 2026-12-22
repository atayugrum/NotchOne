import AppKit
import SwiftUI

/// Short-lived event shown in the notch's "ears" for a couple of seconds.
enum Peek: Equatable, Sendable {
    case power(pluggedIn: Bool, percent: Int)
    case lowBattery(percent: Int)
    case volume(level: Float, muted: Bool)
    case brightness(level: Float)
    case keyboardBacklight(level: Float)
    case bluetooth(symbol: String, connected: Bool, battery: Int?, name: String = "")
    /// A Focus was turned on or off.
    case focus(on: Bool)
    /// Keep Awake was turned on or off.
    case keepAwake(on: Bool)
    /// Sound moved to another output.
    case output(name: String)
    /// A new screenshot or download; drag the thumbnail out of the notch.
    case newFile(URL, isScreenshot: Bool)
}

/// What the closed notch shows, always under the notch: an event, Pasha for a moment, or the
/// sound bars while music plays. Other things that last (Keep Awake, a running job, a call)
/// don't show while it's closed; those are in the open notch.
enum EarContent: Equatable {
    case peek(Peek)
    case live(LiveActivity)
    /// Pasha, living in the notch, peeking out under it for a moment.
    case pet
    /// Music is playing: the sound bars, in a thin strip under the notch.
    case music
}

/// What the closed notch shows only ever opens downward, at the notch's own width.
enum EarLayout {
    /// How far each event reaches below the closed notch.
    static let levelDrop: CGFloat = 26
    static let fileDrop: CGFloat = 34
    static let islandDrop: CGFloat = 46
    /// An event with several gauges (AirPods' parts) puts them on a row of their own.
    static let islandGaugesDrop: CGFloat = 78
    static let petDrop: CGFloat = 36
    static let musicDrop: CGFloat = 26
    /// How tall Pasha is when he peeks out.
    static let petHeight: CGFloat = 30

    /// `width` is the closed notch's, `scale` the text size's: a long notification reaches
    /// further down, and larger text needs taller rows.
    static func drop(
        for content: EarContent?, devices: [DeviceBattery] = [], width: CGFloat = 188, scale: CGFloat = 1
    ) -> CGFloat {
        switch content {
        case nil: return 0
        case .pet: return petDrop
        case .music: return musicDrop
        case .live(let item) where item.source == .notification:
            return notificationDrop(item, width: width, scale: scale)
        case .peek(.volume), .peek(.brightness), .peek(.keyboardBacklight): return levelDrop
        case .peek(.newFile): return fileDrop * scale
        default:
            let island = EarIsland.make(for: content, devices: devices)
            return ((island?.gauges.count ?? 0) > 1 ? islandGaugesDrop : islandDrop) * scale
        }
    }

    // MARK: Notifications (drawn by `NotificationText`)

    static let notificationIcon: CGFloat = 26
    static let notificationLines = 2
    /// Clear below the text.
    static let notificationBottom: CGFloat = 17

    /// As tall as the title and the message, up to two lines each.
    static func notificationDrop(_ item: LiveActivity, width: CGFloat, scale: CGFloat) -> CGFloat {
        // The row's gaps: icon, text, spacer and, for an app to open, the chevron.
        let chevron = item.appPID == nil ? 0 : 10 * scale + Space.s
        let room = width - Space.m * 2 - notificationIcon - Space.s * 2 - chevron
        var text = height(of: item.title, font: .systemFont(ofSize: 13 * scale, weight: .semibold), width: room)
        if let detail = item.detail, detail != item.appName {
            text += 1 + height(of: detail, font: .systemFont(ofSize: 11 * scale), width: room)
        }
        return max(notificationIcon, text).rounded(.up) + notificationBottom
    }

    private static func height(of text: String, font: NSFont, width: CGFloat) -> CGFloat {
        let line = font.ascender - font.descender + font.leading
        // Two lines never hold more than this.
        let full = (String(text.prefix(200)) as NSString).boundingRect(
            with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        ).height
        let lines = min(CGFloat(notificationLines), max(1, (full / line).rounded()))
        return lines * line.rounded(.up)
    }

    /// Only events show in the closed notch: a finished or failed job, a message, a
    /// notification. Ones that run on (a job in progress, a call) don't.
    static func isEvent(_ item: LiveActivity) -> Bool {
        switch item.status {
        case .running, .meeting: false
        case .succeeded, .failed, .info: true
        }
    }
}

/// When the sound bars show under the closed notch.
enum MusicBarsLogic {
    /// Music started playing, or a new song came on while playing.
    static func shows(was old: NowPlayingInfo?, now new: NowPlayingInfo?) -> Bool {
        guard let new, new.isPlaying else { return false }
        return old?.isPlaying != true || old?.trackKey != new.trackKey
    }
}

/// Live data from services, shared by every notch view. Services write, views read.
@MainActor
@Observable
final class ActivityState {
    var nowPlaying: NowPlayingInfo? {
        didSet {
            if MusicBarsLogic.shows(was: oldValue, now: nowPlaying) { showMusicBars() }
            if nowPlaying?.isPlaying != true, isShowingMusic { hideMusicBars() }
        }
    }

    /// The sound bars show for a moment when music starts or the song changes, then go.
    private(set) var isShowingMusic = false
    @ObservationIgnored private var musicTask: Task<Void, Never>?
    nonisolated static let musicBarsSeconds: Double = 5

    /// How long the bars wait for a new song's cover, so they come in its colours, not white.
    nonisolated static let musicBarsCoverWait: Duration = .seconds(1)

    private func showMusicBars() {
        musicTask?.cancel()
        musicTask = Task { [weak self] in
            // A new song's cover is fetched after the song is known (artwork is nil meanwhile).
            let deadline = ContinuousClock.now + Self.musicBarsCoverWait
            while self?.artwork == nil, ContinuousClock.now < deadline, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled, let self else { return }
            withAnimation(Motion.peekIn) { self.isShowingMusic = true }
            try? await Task.sleep(for: .seconds(Self.musicBarsSeconds))
            guard !Task.isCancelled else { return }
            self.hideMusicBars()
        }
    }

    private func hideMusicBars() {
        musicTask?.cancel()
        musicTask = nil
        withAnimation(Motion.peekOut) { isShowingMusic = false }
    }

    /// Brings the playing app forward (opens it if it has quit since).
    func openPlayingApp() {
        guard let id = nowPlaying?.playerBundleID else { return }
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            running.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
    var artwork: NSImage? {
        didSet {
            guard artwork !== oldValue else { return }
            accent = ArtworkColor.accent(for: artwork)
            palette = ArtworkColor.palette(for: artwork)
        }
    }
    /// The cover's colours, in hue order, for the sound bars; empty without colour.
    private(set) var palette: [AccentColor] = []
    /// Tint taken from the artwork (album colour), nil without artwork.
    private(set) var accent: AccentColor?
    /// Set when the user denied Automation access for this player.
    var automationDenied: PlayerApp?
    /// Set when a control press for another app failed because Accessibility is off.
    var controlsNeedAccessibility = false
    var battery: BatteryStatus?
    private(set) var peek: Peek?
    /// The only display whose notch shows `peek`; nil for every notch.
    private(set) var peekDisplay: CGDirectDisplayID?
    /// Thumbnail for a `.newFile` peek.
    private(set) var peekThumbnail: NSImage?

    let shelf = ShelfStore()
    let clipboard = ClipboardStore()
    let live = LiveActivityStore()
    let weather = WeatherStore()
    let translate = TranslateStore()
    let updates = UpdateStore()
    let devices = DeviceBatteryStore()
    let calendar = CalendarStore()
    let system = SystemMonitorStore()
    let notes = NotesStore()
    let keepAwake = KeepAwakeStore()
    let pet = PetBrain()
    let pasha = PashaCare()
    /// The main notch on screen (menu bar's display), for Pasha to land in.
    @ObservationIgnored var notchRect: CGRect?
    /// The tour under way and its step. Kept here, not in a notch, so a notch window that's
    /// remade (choosing which displays get a notch, in the tour itself) carries on from it.
    @ObservationIgnored var tourInProgress: (steps: [OnboardingStep], index: Int)?
    /// The release notes the "What's new" card shows, set when it opens after an update.
    @ObservationIgnored var whatsNewNotes: [ReleaseNotes] = []
    /// The notch is open (any tab), so its closed shape isn't on screen.
    @ObservationIgnored var notchIsOpen = false
    /// Whether a closed notch is on screen: on that display, or on any for nil. Set by
    /// `NotchScreens`; without one, a monitor's level shows in a HUD on the monitor instead.
    @ObservationIgnored var showsClosedNotch: (CGDirectDisplayID?) -> Bool = { _ in false }
    /// Pasha is on his way up into the notch: it stays on its display until he's in.
    @ObservationIgnored var petIsArriving = false
    let drops: DropActionRunner
    /// Set by meeting mode while it runs.
    @ObservationIgnored var onToggleMicMute: (() -> Void)?
    /// True while the Mirror tab has the camera on (so it isn't taken for a meeting).
    var isUsingCamera = false
    /// A Focus mode is on (only when the Focus indicator is enabled and allowed).
    var isFocused = false

    @ObservationIgnored weak var player: (any PlayerControlling)?
    @ObservationIgnored private var peekTask: Task<Void, Never>?

    init() {
        drops = DropActionRunner(shelf: shelf, live: live)
        pet.care = pasha
        pet.onWish = { [weak self] wish in
            self?.live.handle(.say(text: "\(RoamingPet.name): \(PetLogic.text(for: wish))"))
        }
        devices.onLow = { [weak self] device in
            self?.live.handle(.say(text: String(localized: "\(device.name) battery is low: \(device.lowest ?? 0)%")))
        }
        updates.onFound = { [weak self] update in
            self?.live.handle(.say(text: String(localized: "NotchOne \(UpdateLogic.label(update.version)) is available. Settings → About")))
        }
    }

    /// A peek first, then the most important live event, then Pasha if he's peeking out,
    /// then the sound bars for a moment after music starts.
    var ears: EarContent? { ears(on: nil) }

    /// What the closed notch on `display` shows; nil for any notch.
    func ears(on display: CGDirectDisplayID?) -> EarContent? {
        if let peek, peekDisplay == nil || display == nil || peekDisplay == display { return .peek(peek) }
        if let event = LiveActivityLogic.top(live.items.filter(EarLayout.isEvent)) { return .live(event) }
        if petInNotch && isPetPeeking { return .pet }
        return isShowingMusic && nowPlaying?.isPlaying == true ? .music : nil
    }

    /// Pasha lives in the closed notch (Settings → Appearance, or a visit of his own). He
    /// doesn't sit beside it: when he arrives, and now and then after, he peeks out under
    /// the notch for a few seconds.
    var petInNotch = false {
        didSet {
            guard petInNotch != oldValue else { return }
            if petInNotch { schedulePetPeeks(firstAfter: Self.petArrivalDelay) } else { stopPetPeeks() }
        }
    }
    private(set) var isPetPeeking = false
    @ObservationIgnored private var petPeekTask: Task<Void, Never>?
    nonisolated static let petPeekSeconds: Double = 6
    nonisolated static let petPeekEvery: ClosedRange<Double> = 60...150
    /// Seen coming home, he stays in sight for a while before the peeks now and then.
    nonisolated static let petArrivalSeconds: Double = 30

    /// How long he shows at first: a while if he was just seen coming in, else (NotchOne
    /// started with him already living there) only a peek.
    nonisolated static func petFirstStay(arriving: Bool) -> Double {
        arriving ? petArrivalSeconds : petPeekSeconds
    }
    /// Almost at once: the Pasha on the screen has just settled into his seat under the
    /// notch, and this one takes over there.
    nonisolated static let petArrivalDelay: Double = 0.2

    private func schedulePetPeeks(firstAfter delay: Double) {
        petPeekTask?.cancel()
        let stay = Self.petFirstStay(arriving: petIsArriving)
        petPeekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            // Called home from the open notch, he's in his garden there: he comes out under
            // the notch once it closes. An event covers him meanwhile (see `ears`).
            while !Task.isCancelled, self?.notchIsOpen == true {
                try? await Task.sleep(for: .seconds(0.2))
            }
            guard !Task.isCancelled, self != nil else { return }
            withAnimation(Motion.peekIn) { self?.isPetPeeking = true }
            try? await Task.sleep(for: .seconds(stay))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.peekOut) { self?.isPetPeeking = false }

            var wait = Double.random(in: Self.petPeekEvery)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(wait))
                wait = Double.random(in: Self.petPeekEvery)
                guard !Task.isCancelled, let self else { return }
                // Not over the open notch, and not over an event; he can stand in for the music.
                guard !self.notchIsOpen, self.ears == nil || self.ears == .music else { continue }
                withAnimation(Motion.peekIn) { self.isPetPeeking = true }
                try? await Task.sleep(for: .seconds(Self.petPeekSeconds))
                guard !Task.isCancelled else { return }
                withAnimation(Motion.peekOut) { self.isPetPeeking = false }
            }
        }
    }

    private func stopPetPeeks() {
        petPeekTask?.cancel()
        petPeekTask = nil
        isPetPeeking = false
    }

    func toggleKeepAwake() {
        keepAwake.toggle()
        showPeek(.keepAwake(on: keepAwake.isOn))
    }

    /// How far the closed notch reaches below the hardware notch for `ears`.
    var earDrop: CGFloat { earDrop(on: nil) }

    func earDrop(on display: CGDirectDisplayID?, width: CGFloat = 188) -> CGFloat {
        let content = ears(on: display), scale = TypeScale.shared.factor
        guard case .live(let item) = content, item.source == .notification else {
            return EarLayout.drop(for: content, devices: devices.devices, width: width, scale: scale)
        }
        // Asked for on every pointer move: its text is measured once.
        let key = MeasuredDrop.Key(title: item.title, detail: item.detail, hasApp: item.appPID != nil, width: width, scale: scale)
        if let measuredDrop, measuredDrop.key == key { return measuredDrop.drop }
        let drop = EarLayout.drop(for: content, width: width, scale: scale)
        measuredDrop = MeasuredDrop(key: key, drop: drop)
        return drop
    }

    private struct MeasuredDrop {
        struct Key: Equatable {
            let title: String, detail: String?, hasApp: Bool, width: CGFloat, scale: CGFloat
        }
        let key: Key
        let drop: CGFloat
    }
    @ObservationIgnored private var measuredDrop: MeasuredDrop?

    /// While a new file peeks, hovering doesn't open the notch, so the thumbnail can be dragged.
    var isShowingFilePeek: Bool {
        if case .newFile = peek { return true }
        return false
    }

    /// A notification waits for its click: hovering it doesn't open the notch either.
    var isShowingNotification: Bool {
        if case .live(let item) = ears { return item.source == .notification }
        return false
    }

    #if DEBUG
    /// Screenshots: as if AirPods Pro connected.
    func debugShowAirPods() {
        devices.debugSet([DeviceBattery(name: "AirPods Pro", symbol: "airpodspro", levels: [.left: 80, .right: 78, .case: 100])])
        showPeek(.bluetooth(symbol: "airpodspro", connected: true, battery: 78, name: "AirPods Pro"), seconds: 30)
    }
    #endif

    static let filePeekSeconds: Double = 6

    func showFilePeek(url: URL, isScreenshot: Bool, thumbnail: NSImage?) {
        peekThumbnail = thumbnail
        showPeek(.newFile(url, isScreenshot: isScreenshot), seconds: Self.filePeekSeconds)
        // Pasha out on the screen fetches it to the Shelf.
        pasha.onNewFile?(url, thumbnail)
    }

    /// With `display`, only the notch on that display shows it (a monitor's own brightness).
    func showPeek(_ peek: Peek, seconds: Double = 2.5, on display: CGDirectDisplayID? = nil) {
        peekTask?.cancel()
        withAnimation(Motion.peekIn) {
            self.peek = peek
            peekDisplay = display
        }
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.peekOut) { self?.peek = nil }
        }
    }
}
