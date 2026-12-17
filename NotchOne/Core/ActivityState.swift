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

/// What the closed notch shows on its left/right sides.
enum EarContent: Equatable {
    case nowPlaying
    case peek(Peek)
    case live(LiveActivity)
    /// Nothing else to show while Keep Awake is on.
    case keepAwake
    /// Nothing at all going on: the dog peeks out of the notch.
    case pet
}

/// A second thing going on, shown small beside the main ear.
enum EarExtra: Equatable {
    case music
    case live(LiveActivity)
    case keepAwake
}

enum EarLayout {
    static let nowPlayingWidth: CGFloat = 34
    /// Room for the dog's head on one side and its tail on the other.
    static let petWidth: CGFloat = 38
    /// The mini player needs room for the song and its buttons.
    static let previewWidth: CGFloat = 76
    /// Room for an `EarExtra` beside the main ear.
    static let extraWidth: CGFloat = 22
    static let peekWidth: CGFloat = 62
    /// Room for a level bar (volume, brightness).
    static let levelWidth: CGFloat = 76
    /// Room for a project name or "✓ 1m 4s".
    static let liveWidth: CGFloat = 84
    /// Room for a short message or a project name.
    static let liveTextWidth: CGFloat = 150

    /// Narrower than this, an ear can't show anything, so it isn't shown.
    static let minimumWidth: CGFloat = 20
    /// Space kept between an ear and macOS's own indicator.
    static let indicatorGap: CGFloat = 4

    /// The ear width, kept within `limit` (room left before macOS's mic or camera indicator).
    static func width(for content: EarContent?, limit: CGFloat?) -> CGFloat {
        width(for: width(for: content), limit: limit)
    }

    static func width(for width: CGFloat, limit: CGFloat?) -> CGFloat {
        guard let limit, limit < width else { return width }
        return limit >= minimumWidth ? limit : 0
    }

    /// How far a notification reaches below the closed notch, to fit its text.
    static let notificationDrop: CGFloat = 62
    /// A notification opens downward, so it only widens the notch a little.
    static let notificationWidth: CGFloat = 70

    /// How far the track's name reaches below the closed notch while an ear is hovered.
    static let previewDrop: CGFloat = 46

    /// A short event opens downward as a card under the notch.
    static let islandDrop: CGFloat = 50
    static let islandWidth: CGFloat = 104

    static func drop(for content: EarContent?, previewing: Bool = false) -> CGFloat {
        if case .live(let item) = content, item.source == .notification { return notificationDrop }
        if EarIsland.make(for: content, devices: []) != nil { return islandDrop }
        if case .nowPlaying = content, previewing { return previewDrop }
        return 0
    }

    /// Ears that stay for a long time step aside for the menu bar. Short or urgent ones don't.
    static func canTuck(_ content: EarContent?) -> Bool {
        switch content {
        case .nowPlaying, .keepAwake, .pet: true
        case .live(let item):
            if case .meeting = item.status { true } else { item.source == .job }
        default: false
        }
    }

    /// Room beside the notch before the app's menus. Macs hide the menus that would fall behind
    /// the notch, so anything over it isn't a menu that shows.
    static func menuLimit(notchRect: CGRect, menus: [CGRect], corner: CGFloat) -> CGFloat? {
        let visible = menus.filter { $0.width > 0 && !$0.intersects(notchRect) }
        return limit(notchRect: notchRect, indicators: visible, corner: corner)
    }

    /// Extra reach beside the ears that already counts as heading for the menu bar.
    static let tuckReach: CGFloat = 40
    /// The hover margin around the notch that still means the notch itself.
    static let notchMargin: CGFloat = 12

    /// True when the pointer is on the menu bar just past the ears, not on the notch or the
    /// ears themselves (those can be clicked).
    static func pointerNearEars(_ pointer: CGPoint, notchRect: CGRect, earWidth: CGFloat) -> Bool {
        let notch = notchRect.insetBy(dx: -(notchMargin + earWidth), dy: -6)
        let band = notchRect.insetBy(dx: -(earWidth + tuckReach), dy: -6)
        return band.contains(pointer) && !notch.contains(pointer)
    }

    /// True when a pointer already on the closed notch is beside it or below it.
    static func pointerOnEar(_ pointer: CGPoint, notchRect: CGRect) -> Bool {
        abs(pointer.x - notchRect.midX) > notchRect.width / 2 + notchMargin || pointer.y < notchRect.minY - 6
    }

    /// True while the pointer stays anywhere on the menu bar's row.
    static func pointerOnMenuBar(_ pointer: CGPoint, notchRect: CGRect) -> Bool {
        pointer.y >= notchRect.minY - 6
    }

    /// How wide an ear can be without covering an indicator next to the notch, or nil when
    /// none is close. `corner` is the notch's flared top corner, outside each ear.
    static func limit(notchRect: CGRect, indicators: [CGRect], corner: CGFloat) -> CGFloat? {
        let room = indicators
            .filter { $0.maxY > notchRect.minY && $0.minY < notchRect.maxY }
            .compactMap { rect -> CGFloat? in
                if rect.minX >= notchRect.maxX { return rect.minX - notchRect.maxX }
                if rect.maxX <= notchRect.minX { return notchRect.minX - rect.maxX }
                return 0
            }
            .min()
        return room.map { max(0, $0 - corner - indicatorGap) }
    }

    static func width(for content: EarContent?) -> CGFloat {
        if EarIsland.make(for: content, devices: []) != nil { return islandWidth }
        return switch content {
        case nil: 0
        case .nowPlaying, .keepAwake: nowPlayingWidth
        case .pet: petWidth
        case .peek(.volume), .peek(.brightness), .peek(.keyboardBacklight): levelWidth
        case .peek(.newFile): liveTextWidth
        case .peek: peekWidth
        case .live(let item) where item.source == .notification: notificationWidth
        case .live(let item): item.status == .info ? liveTextWidth : liveWidth
        }
    }
}

/// Live data from services, shared by every notch view. Services write, views read.
@MainActor
@Observable
final class ActivityState {
    var nowPlaying: NowPlayingInfo? {
        didSet { lingerAfterPause(was: oldValue?.isPlaying == true) }
    }

    /// The ear stays a moment after pausing, so playing again is one click away.
    private(set) var isLingering = false
    @ObservationIgnored private var lingerTask: Task<Void, Never>?
    private static let lingerSeconds: Double = 6

    private func lingerAfterPause(was playing: Bool) {
        guard nowPlaying?.isPlaying != true else {
            lingerTask?.cancel()
            isLingering = false
            return
        }
        guard playing, nowPlaying != nil else {
            if nowPlaying == nil { isLingering = false }
            return
        }
        isLingering = true
        lingerTask?.cancel()
        lingerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.lingerSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.peekOut) { self?.isLingering = false }
        }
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
        didSet { if artwork !== oldValue { accent = ArtworkColor.accent(for: artwork) } }
    }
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
    /// The pet lives in the closed notch rather than around the screen (Settings → Appearance).
    var petInNotch = false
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

    /// Priority: a peek, then live activities by their priority, with Now Playing at 10
    /// (see `LiveActivity.priority`).
    var ears: EarContent? {
        if let peek { return .peek(peek) }
        let top = live.top
        let priority = UserDefaults.standard.value(forKey: SettingsKey.earPriority, default: SettingsDefault.earPriority)
        let hasMusic = nowPlaying?.isPlaying == true
        if let top, top.priority > Self.nowPlayingPriority, !hasMusic || priority.beatsMusic(top.priority) { return .live(top) }
        if nowPlaying?.isPlaying == true || isLingering { return .nowPlaying }
        if let top { return .live(top) }
        if keepAwake.isOn { return .keepAwake }
        return petInNotch ? .pet : nil
    }

    /// What's going on besides the main ear, most important first.
    var earExtra: EarExtra? {
        switch ears {
        case .nowPlaying:
            if let top = live.top, top.source != .notification { return .live(top) }
            return keepAwake.isOn ? .keepAwake : nil
        case .live(let item) where item.source != .notification:
            if nowPlaying?.isPlaying == true { return .music }
            return keepAwake.isOn ? .keepAwake : nil
        default:
            return nil
        }
    }

    func toggleKeepAwake() {
        keepAwake.toggle()
        showPeek(.keepAwake(on: keepAwake.isOn))
    }

    nonisolated static let nowPlayingPriority = 10

    /// Room left before macOS's mic, camera or screen-recording indicator, when it's next to
    /// the notch (see `StatusIndicatorWatcher`).
    var earLimit: CGFloat?

    /// The pointer is on the menu bar beside the notch, so ears that would stay there step aside.
    var earsTucked = false

    /// An ear is hovered, so the track's name shows below the notch.
    var earPreview = false

    var earDrop: CGFloat { EarLayout.drop(for: ears, previewing: earPreview) }

    /// Room left before the front app's menus. Only ears that stay keep clear of them.
    var menuEarLimit: CGFloat?

    var earWidth: CGFloat {
        guard EarLayout.canTuck(ears) else { return EarLayout.width(for: ears, limit: earLimit) }
        if earsTucked { return 0 }
        let limit = [earLimit, menuEarLimit].compactMap { $0 }.min()
        if earPreview, ears == .nowPlaying { return EarLayout.width(for: EarLayout.previewWidth, limit: earLimit) }
        let width = EarLayout.width(for: ears) + (earExtra == nil ? 0 : EarLayout.extraWidth)
        return EarLayout.width(for: width, limit: limit)
    }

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
