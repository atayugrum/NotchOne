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
    static let notificationDrop: CGFloat = 62
    static let petDrop: CGFloat = 36
    static let musicDrop: CGFloat = 26
    /// How tall Pasha is when he peeks out.
    static let petHeight: CGFloat = 30

    static func drop(for content: EarContent?, devices: [DeviceBattery] = []) -> CGFloat {
        switch content {
        case nil: return 0
        case .pet: return petDrop
        case .music: return musicDrop
        case .live(let item) where item.source == .notification: return notificationDrop
        case .peek(.volume), .peek(.brightness), .peek(.keyboardBacklight): return levelDrop
        case .peek(.newFile): return fileDrop
        default:
            let island = EarIsland.make(for: content, devices: devices)
            return (island?.gauges.count ?? 0) > 1 ? islandGaugesDrop : islandDrop
        }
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
    var ears: EarContent? {
        if let peek { return .peek(peek) }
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
    nonisolated static let petPeekEvery: ClosedRange<Double> = 180...480
    /// Almost at once: the Pasha on the screen has just settled into his seat under the
    /// notch, and this one takes over there.
    nonisolated static let petArrivalDelay: Double = 0.2

    private func schedulePetPeeks(firstAfter delay: Double) {
        petPeekTask?.cancel()
        petPeekTask = Task { [weak self] in
            var wait = delay
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(wait))
                wait = Double.random(in: Self.petPeekEvery)
                guard !Task.isCancelled, let self else { return }
                // Not over the open notch, and not over an event; he can stand in for the music.
                guard !self.notchIsOpen, self.ears == nil || self.ears == .music else { continue }
                withAnimation(Motion.peekIn) { self.isPetPeeking = true }
                try? await Task.sleep(for: .seconds(Self.petPeekSeconds))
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
    var earDrop: CGFloat { EarLayout.drop(for: ears, devices: devices.devices) }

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

    func showPeek(_ peek: Peek, seconds: Double = 2.5) {
        peekTask?.cancel()
        withAnimation(Motion.peekIn) { self.peek = peek }
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.peekOut) { self?.peek = nil }
        }
    }
}
