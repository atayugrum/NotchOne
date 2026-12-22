import AppKit
import CoreGraphics
import Observation

/// Monitor control (DDC/CI, gamma fallback). Off until turned on in Settings → Displays:
/// it talks to the monitors and takes the brightness and volume keys for them.
enum DisplayControl {
    static let enabledKey = "displayControlEnabled"
    /// Software brightness per display UUID, for displays without DDC.
    static let softwareBrightnessKey = "displaySoftwareBrightness"
    /// The first Disconnect was confirmed, so later ones go straight away.
    static let disconnectConfirmedKey = "displayDisconnectConfirmed"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// A display other than the Mac's own screen is connected.
    static var hasExternalDisplay: Bool {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return false }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    /// The brightness and volume keys work (Accessibility is allowed).
    static var keysAllowed: Bool {
        #if DEBUG
        // The sample monitors are for screenshots, where the hint would only be in the way.
        if UserDefaults.standard.bool(forKey: "debugDisplays") { return true }
        #endif
        return AccessibilityAccess.isAllowed
    }

    /// Turns monitor control on or off and starts or stops everything that goes with it.
    @MainActor
    static func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        apply()
    }

    /// Brings the running parts in line with the setting (at launch, and on a change).
    @MainActor
    static func apply() {
        let controller = DisplayController.shared
        if isEnabled {
            controller.start()
        } else {
            // Nothing stays out of the layout or dimmed once it's off.
            controller.reconnectAll()
            controller.stop()
        }
        DisplayShortcuts.shared.registerAll()
    }
}

enum DisplayFeature: CaseIterable, Sendable {
    case brightness, volume

    var code: VCPCode {
        switch self {
        case .brightness: .brightness
        case .volume: .volume
        }
    }
}

/// An external display NotchOne can adjust.
struct ManagedDisplay: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let uuid: String
    let name: String
    /// Still asking the monitor what it supports.
    var probing: Bool
    /// Answers DDC; otherwise only software brightness works.
    var hasDDC: Bool
    /// 0...1 for each feature the display supports.
    var levels: [DisplayFeature: Float]
    var maxima: [DisplayFeature: UInt16]
    /// Mute is emulated (many monitors have no working 0x8D): the volume to go back to.
    var volumeBeforeMute: Float?
    /// The monitor answers DDC but ignores brightness writes (HDR or a picture mode),
    /// so brightness dims the picture instead.
    var brightnessLocked = false
    var vendor: UInt32 = 0
    var model: UInt32 = 0
    /// Out of the macOS layout (by NotchOne): shown greyed until it's put back.
    var isConnected = true
    /// Taken out by "Switch to the console".
    var isOnConsole = false
    /// The monitor's current input (VCP 0x60), when it answers DDC.
    var input: UInt8?

    /// Brightness goes through the gamma table rather than DDC.
    var usesSoftwareBrightness: Bool { !hasDDC || brightnessLocked }

    var isMuted: Bool { volumeBeforeMute != nil }
}

@MainActor
@Observable
final class DisplayController {
    static let shared = DisplayController()

    private(set) var displays: [ManagedDisplay] = []
    /// Something to tell in the Displays tab (an action that didn't work).
    private(set) var notice: String?
    /// Bumped when input names or the Mac's/console's input change, so views reread them.
    private(set) var portsVersion = 0
    @ObservationIgnored private var ports: [CGDirectDisplayID: DDCPort] = [:]
    @ObservationIgnored let store = DisplayStore()
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?
    @ObservationIgnored private var pendingSaves: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingChecks: [CGDirectDisplayID: Task<Void, Never>] = [:]
    /// Monitors asked for their capabilities this launch (a failed read is tried again
    /// on the next launch, not on every refresh).
    @ObservationIgnored private var askedCapabilities: Set<String> = []

    private init() {}

    var isStarted: Bool { !observers.isEmpty }

    func start() {
        guard !isStarted else { return }
        let local = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        observers = [
            (local, local.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { DisplayController.shared.scheduleRefresh(after: .milliseconds(800)) }
            }),
            // The monitors take a moment to answer DDC after the Mac wakes.
            (workspace, workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { DisplayController.shared.scheduleRefresh(after: .seconds(3)) }
            }),
        ]
        // Anything still out from a crash goes back first.
        reconnectAll()
        refresh()
    }

    func stop() {
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        pendingRefresh?.cancel()
        generation += 1
        GammaDimmer.resetAll()
        displays = []
        ports = [:]
    }

    // MARK: - Discovery

    func scheduleRefresh(after delay: Duration) {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    func refresh() {
        generation += 1
        let current = generation
        #if DEBUG
        // `-debugDisplays YES`: two made-up monitors for screenshots; nothing talks DDC.
        if UserDefaults.standard.bool(forKey: "debugDisplays") {
            displays = Self.sampleDisplays
            return
        }
        #endif
        GammaDimmer.resetAll()
        let ids = Self.externalDisplays()
        // A display macOS brought back by itself (wake, replugged) is connected again.
        let activeUUIDs = Set(ids.map(Self.uuid(of:)))
        store.disconnected.filter { activeUUIDs.contains($0.uuid) }.forEach { store.removeDisconnected($0.uuid) }
        let previous = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0) })

        Task {
            let endpoints = await Task.detached(priority: .userInitiated) { DDCChannel.endpoints() }.value
            guard current == generation else { return }
            var ports: [CGDirectDisplayID: DDCPort] = [:]
            // Each endpoint goes to one display: two identical monitors (same serial, often 0)
            // mustn't end up driving the same one.
            var unused = endpoints
            displays = ids.map { id in
                let endpoint = unused.firstIndex { $0.matches(id) }.map { unused.remove(at: $0) }
                if let endpoint { ports[id] = DDCPort(endpoint: endpoint) }
                let uuid = Self.uuid(of: id)
                // Keep showing the last known levels while the monitor is asked again.
                var display = previous[id] ?? ManagedDisplay(
                    id: id, uuid: uuid, name: Self.name(of: id, fallback: endpoint?.name),
                    probing: false, hasDDC: false, levels: [:], maxima: [:]
                )
                display.probing = endpoint != nil
                display.vendor = CGDisplayVendorNumber(id)
                display.model = CGDisplayModelNumber(id)
                display.isConnected = true
                display.isOnConsole = false
                if endpoint == nil { display = Self.softwareOnly(display) }
                return display
            }
            displays += store.disconnected.map { saved in
                ManagedDisplay(
                    id: DisplayConnection.displayID(forUUID: saved.uuid) ?? saved.id,
                    uuid: saved.uuid, name: saved.name, probing: false, hasDDC: false, levels: [:], maxima: [:],
                    vendor: saved.vendor, model: saved.model, isConnected: false, isOnConsole: saved.forConsole
                )
            }
            self.ports = ports
            displays.filter { $0.usesSoftwareBrightness && !$0.probing }.forEach(applySoftwareBrightness)
            for (id, port) in ports { await probe(id, port: port, generation: current) }
            guard current == generation else { return }
            // Whether the quick switch has somewhere to go may have changed.
            DisplayShortcuts.shared.registerAll()
            for (id, port) in ports { await readCapabilities(id, port: port, generation: current) }
        }
    }

    private func probe(_ id: CGDirectDisplayID, port: DDCPort, generation probeGeneration: Int) async {
        var levels: [DisplayFeature: Float] = [:]
        var maxima: [DisplayFeature: UInt16] = [:]
        // Brightness first: a monitor that doesn't answer it is treated as having no DDC.
        for feature in DisplayFeature.allCases {
            guard let value = await port.read(feature.code), let level = value.level else {
                if feature == .brightness { break } else { continue }
            }
            levels[feature] = level
            maxima[feature] = value.maximum
        }
        let input = levels[.brightness] == nil ? nil : await port.read(.input).map { InputLogic.input(from: $0.current) }
        guard probeGeneration == generation, let index = displays.firstIndex(where: { $0.id == id }) else { return }
        var display = displays[index]
        display.probing = false
        if levels[.brightness] != nil {
            display.hasDDC = true
            display.input = input
            // The input this Mac shows up on, the first time it's seen.
            if let input, store.macInput(display.uuid) == nil { store.setMacInput(input, uuid: display.uuid) }
            if display.brightnessLocked { levels[.brightness] = display.levels[.brightness] }
            display.levels = levels
            display.maxima = maxima
            display.volumeBeforeMute = levels[.volume] == 0 ? display.volumeBeforeMute : nil
            if display.brightnessLocked { applySoftwareBrightness(display) }
        } else {
            ports[id] = nil
            display = Self.softwareOnly(display)
            applySoftwareBrightness(display)
        }
        displays[index] = display
    }

    /// Asks a monitor which inputs it has, once; the answer is kept per display.
    private func readCapabilities(_ id: CGDirectDisplayID, port: DDCPort, generation probeGeneration: Int) async {
        guard let display = display(id), display.hasDDC,
              store.capabilityInputs(display.uuid) == nil,
              !askedCapabilities.contains(display.uuid) else { return }
        askedCapabilities.insert(display.uuid)
        guard let text = await port.capabilities() else { return }
        let inputs = InputLogic.inputs(fromCapabilities: text)
        guard !inputs.isEmpty, probeGeneration == generation else { return }
        store.setCapabilityInputs(inputs, uuid: display.uuid)
        portsChanged()
    }

    // MARK: - Changing levels

    func display(_ id: CGDirectDisplayID) -> ManagedDisplay? {
        displays.first { $0.id == id }
    }

    func set(_ feature: DisplayFeature, to level: Float, on id: CGDirectDisplayID) {
        guard let index = displays.firstIndex(where: { $0.id == id }),
              displays[index].levels[feature] != nil else { return }
        let level = min(1, max(0, level.isFinite ? level : 0))
        displays[index].levels[feature] = level
        if feature == .volume { displays[index].volumeBeforeMute = nil }
        write(feature, level: level, display: displays[index])
    }

    /// One key press: returns the new level, or nil if the display can't do it.
    func step(_ feature: DisplayFeature, up: Bool, fine: Bool, on id: CGDirectDisplayID) -> Float? {
        guard let display = display(id) else { return nil }
        if feature == .volume, let restored = display.volumeBeforeMute {
            // Any volume key unmutes first, like macOS.
            set(.volume, to: restored, on: id)
        }
        guard let current = self.display(id)?.levels[feature] else { return nil }
        let next = LevelMath.step(current, up: up, fine: fine)
        set(feature, to: next, on: id)
        return next
    }

    /// Returns the new (volume, muted) state, or nil if the display has no volume.
    func toggleMute(on id: CGDirectDisplayID) -> (level: Float, muted: Bool)? {
        guard let index = displays.firstIndex(where: { $0.id == id }),
              let volume = displays[index].levels[.volume] else { return nil }
        if let restored = displays[index].volumeBeforeMute {
            set(.volume, to: restored, on: id)
            return (restored, false)
        }
        displays[index].volumeBeforeMute = volume
        displays[index].levels[.volume] = 0
        write(.volume, level: 0, display: displays[index])
        return (volume, true)
    }

    private func write(_ feature: DisplayFeature, level: Float, display: ManagedDisplay) {
        if feature == .brightness, display.brightnessLocked {
            applySoftwareBrightness(display)
            saveSoftwareBrightness(level, uuid: display.uuid)
        } else if display.hasDDC, let port = ports[display.id], let maximum = display.maxima[feature] {
            let value = UInt16((level * Float(maximum)).rounded())
            port.write(feature.code, value: value)
            if feature == .brightness { checkBrightnessSticks(display.id, port: port, expected: value) }
        } else if feature == .brightness {
            applySoftwareBrightness(display)
            saveSoftwareBrightness(level, uuid: display.uuid)
        }
    }

    /// Once the brightness has settled, reads it back: a monitor that kept its old value
    /// has brightness locked, and from then on it's dimmed in software.
    private func checkBrightnessSticks(_ id: CGDirectDisplayID, port: DDCPort, expected: UInt16) {
        pendingChecks[id]?.cancel()
        pendingChecks[id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled, let value = await port.read(.brightness), !Task.isCancelled,
                  let self, value.current != expected,
                  let index = displays.firstIndex(where: { $0.id == id }) else { return }
            var display = displays[index]
            display.brightnessLocked = true
            // The panel stays as bright as the monitor is; software dimming starts from there.
            display.levels[.brightness] = Self.savedSoftwareBrightness(uuid: display.uuid)
            displays[index] = display
            applySoftwareBrightness(display)
        }
    }

    private func applySoftwareBrightness(_ display: ManagedDisplay) {
        GammaDimmer.apply(display.levels[.brightness] ?? 1, to: display.id)
    }

    #if DEBUG
    /// A monitor on HDMI with a console and a PC on its other inputs, and one without DDC.
    /// Name the inputs with `-displayPortNames '{ sample-main = { 17 = PS5; … }; }'`.
    private static let sampleDisplays: [ManagedDisplay] = [
        ManagedDisplay(
            id: 9001, uuid: "sample-main", name: "LG UltraFine", probing: false, hasDDC: true,
            levels: [.brightness: 0.7, .volume: 0.35], maxima: [.brightness: 100, .volume: 100], input: InputLogic.hdmi2
        ),
        ManagedDisplay(
            id: 9002, uuid: "sample-side", name: "DELL P2422H", probing: false, hasDDC: false,
            levels: [.brightness: 0.85], maxima: [:]
        ),
    ]
    #endif

    // MARK: - Inputs

    /// The inputs to show and switch between (hidden ones left out).
    func inputPorts(of display: ManagedDisplay) -> [InputPort] {
        allInputPorts(of: display).filter { !store.hiddenInputs(display.uuid).contains($0.code) }
    }

    /// Every input, hidden ones too (for Settings).
    func allInputPorts(of display: ManagedDisplay) -> [InputPort] {
        _ = portsVersion
        return InputLogic.ports(
            defaults: InputLogic.defaultPorts(capabilities: store.capabilityInputs(display.uuid), current: display.input),
            names: store.portNames(display.uuid)
        )
    }

    func isHidden(_ port: InputPort, of display: ManagedDisplay) -> Bool {
        _ = portsVersion
        return store.hiddenInputs(display.uuid).contains(port.code)
    }

    func setHidden(_ hidden: Bool, port: InputPort, of display: ManagedDisplay) {
        store.setHidden(hidden, code: port.code, uuid: display.uuid)
        portsChanged()
    }

    /// Adds an input the monitor didn't report, under its usual name.
    func addInput(_ code: UInt8, to display: ManagedDisplay) {
        store.setPortName(InputPortLabel.code(code), code: code, uuid: display.uuid)
        store.setHidden(false, code: code, uuid: display.uuid)
        portsChanged()
    }

    /// A display has an input the quick switch goes to (or is there now).
    var hasQuickSwitch: Bool {
        displays.contains { !$0.isConnected && $0.isOnConsole }
            || displays.contains { $0.hasDDC && consoleInput(of: $0) != nil }
    }

    /// The input this Mac is plugged into: chosen in Settings, else the port named "Mac",
    /// else the one it was first seen on.
    func macInput(of display: ManagedDisplay) -> UInt8? {
        if let chosen = store.chosenMacInput(display.uuid) { return chosen }
        return inputPorts(of: display).first { $0.name.caseInsensitiveCompare("Mac") == .orderedSame }?.code
            ?? store.macInput(display.uuid)
    }

    func setMacInput(_ code: UInt8, of display: ManagedDisplay) {
        store.setChosenMacInput(code, uuid: display.uuid)
        portsChanged()
    }

    func setConsoleInput(_ code: UInt8?, of display: ManagedDisplay) {
        store.setConsoleInput(code, uuid: display.uuid)
        portsChanged()
    }

    func portsChanged() {
        portsVersion += 1
        DisplayShortcuts.shared.registerAll()
    }

    /// Where the quick switch goes: the input chosen in Settings, else one named after a
    /// console; never this Mac's own input.
    func consoleInput(of display: ManagedDisplay) -> InputPort? {
        guard !store.consoleInputIsNone(display.uuid) else { return nil }
        let ports = inputPorts(of: display)
        guard let code = store.consoleInput(display.uuid) ?? InputLogic.defaultConsole(in: ports),
              code != macInput(of: display) else { return nil }
        return ports.first { $0.code == code }
    }

    @discardableResult
    func switchInput(_ code: UInt8, on id: CGDirectDisplayID) async -> Bool {
        guard let port = ports[id], display(id)?.hasDDC == true else {
            tell(String(localized: "This display doesn't answer DDC, so its input can't be changed from the Mac."))
            return false
        }
        let sent = await port.send(.input, value: UInt16(code))
        if sent, let index = displays.firstIndex(where: { $0.id == id }) { displays[index].input = code }
        if !sent { tell(String(localized: "The monitor didn't take the input change.")) }
        return sent
    }

    // MARK: - Connecting and disconnecting

    /// Takes the display out of the macOS layout; its windows move to the other displays.
    @discardableResult
    func disconnect(_ id: CGDirectDisplayID, forConsole: Bool = false) -> Bool {
        guard let display = display(id), display.isConnected else { return false }
        guard ConnectionGuard.canDisconnect(id, active: DisplayConnection.activeDisplays()) else {
            tell(String(localized: "That's the only display left on, so it stays connected."))
            return false
        }
        // Saved first, so a crash right after still brings it back on the next launch.
        store.addDisconnected(DisconnectedDisplay(
            uuid: display.uuid, id: id, name: display.name,
            vendor: display.vendor, model: display.model, forConsole: forConsole
        ))
        guard DisplayConnection.setEnabled(false, display: id) else {
            store.removeDisconnected(display.uuid)
            tell(String(localized: "macOS didn't let NotchOne disconnect this display."))
            return false
        }
        if let index = displays.firstIndex(where: { $0.id == id }) {
            displays[index].isConnected = false
            displays[index].isOnConsole = forConsole
        }
        ports[id] = nil
        scheduleRefresh(after: .milliseconds(800))
        return true
    }

    @discardableResult
    func reconnect(_ uuid: String) -> Bool {
        let saved = store.disconnected.first { $0.uuid == uuid }
        guard let id = DisplayConnection.displayID(forUUID: uuid) ?? saved?.id else {
            store.removeDisconnected(uuid)
            scheduleRefresh(after: .zero)
            return false
        }
        let done = DisplayConnection.setEnabled(true, display: id)
        // Kept when macOS says no: a display out of the layout isn't found by its UUID, so
        // that can't tell it from one that was unplugged. Forgetting it here once left a
        // monitor out of the layout for good.
        if done { store.removeDisconnected(uuid) }
        if !done { tell(String(localized: "macOS didn't let NotchOne connect this display again.")) }
        scheduleRefresh(after: .milliseconds(800))
        return done
    }

    /// On quit, and on launch after a crash: nothing stays out of the layout.
    func reconnectAll() {
        for saved in store.disconnected {
            // A display out of the layout isn't found by its UUID on current macOS, so its
            // saved id is the way back. Only a display that came back is forgotten: one that
            // was unplugged stays listed and comes back when it's plugged in again.
            let id = DisplayConnection.displayID(forUUID: saved.uuid) ?? saved.id
            if DisplayConnection.setEnabled(true, display: id) { store.removeDisconnected(saved.uuid) }
        }
    }

    // MARK: - Console

    /// Quick switch: the monitor goes to the chosen input, then leaves the macOS layout
    /// (in that order: DDC needs the Mac's link to still be up).
    func switchToConsole(_ id: CGDirectDisplayID) async {
        guard let display = display(id), let console = consoleInput(of: display) else { return }
        await switchAway(to: console.code, on: id)
    }

    /// The monitor goes to another input (a PC, a console), and this Mac lets go of it so
    /// the windows move to the displays still here. "Back to Mac" brings it back.
    func switchAway(to code: UInt8, on id: CGDirectDisplayID) async {
        guard let display = display(id), display.isConnected else { return }
        guard ConnectionGuard.canDisconnect(id, active: DisplayConnection.activeDisplays()) else {
            tell(String(localized: "That's the only display left on, so it stays connected."))
            return
        }
        guard await switchInput(code, on: id) else { return }
        try? await Task.sleep(for: .milliseconds(600))
        disconnect(id, forConsole: true)
    }

    /// The inputs a display can be handed to: every one but this Mac's and the one it's on.
    func otherInputs(of display: ManagedDisplay) -> [InputPort] {
        let mac = macInput(of: display)
        return inputPorts(of: display).filter { $0.code != mac && $0.code != display.input }
    }

    /// "Back to Mac": the display joins the layout again, then the monitor goes back to the
    /// Mac's input once it answers DDC.
    func returnToMac(_ uuid: String) async {
        guard reconnect(uuid) else { return }
        guard let display = await waitForDDC(uuid), let mac = macInput(of: display) else {
            tell(String(localized: "Connected again. Switch the monitor to this Mac's input with its buttons."))
            return
        }
        // Some monitors ignore the first command while they wake up the link.
        for attempt in 0..<3 {
            if await switchInput(mac, on: display.id) { break }
            try? await Task.sleep(for: .seconds(1 + attempt))
        }
    }

    /// One shortcut for both: back to the Mac if a display was handed over, else to the
    /// quick switch input.
    func toggleConsole() async {
        if let away = displays.first(where: { !$0.isConnected && $0.isOnConsole }) {
            await returnToMac(away.uuid)
        } else if let target = displays.first(where: { $0.isConnected && $0.hasDDC && consoleInput(of: $0) != nil }) {
            await switchToConsole(target.id)
        }
    }

    private func waitForDDC(_ uuid: String, timeout: Duration = .seconds(12)) async -> ManagedDisplay? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if let display = displays.first(where: { $0.uuid == uuid && $0.isConnected && !$0.probing }),
               display.hasDDC, ports[display.id] != nil {
                return display
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
        return nil
    }

    func tell(_ message: String) {
        notice = message
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    // MARK: - Targets for the keys

    /// The external display under the pointer, if it's one NotchOne manages.
    func displayUnderPointer() -> ManagedDisplay? {
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }),
              let id = screen.displayID else { return nil }
        return display(id)
    }

    /// The display whose speakers (or headphone jack) the given audio output is: macOS
    /// names an HDMI/DisplayPort output after the monitor.
    func display(forAudioOutput outputName: String) -> ManagedDisplay? {
        let output = outputName.lowercased()
        return displays.first { display in
            guard display.levels[.volume] != nil else { return false }
            let name = display.name.lowercased()
            return !name.isEmpty && (output.contains(name) || name.contains(output))
        }
    }

    // MARK: - Helpers

    private static func softwareOnly(_ display: ManagedDisplay) -> ManagedDisplay {
        var display = display
        display.hasDDC = false
        display.probing = false
        display.maxima = [:]
        display.volumeBeforeMute = nil
        display.brightnessLocked = false
        display.levels = [.brightness: savedSoftwareBrightness(uuid: display.uuid)]
        return display
    }

    private static func externalDisplays() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 && CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
    }

    private static func uuid(of id: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(nil, uuid) as String? else { return "display-\(id)" }
        return string
    }

    private static func name(of id: CGDirectDisplayID, fallback: String?) -> String {
        if let screen = NSScreen.screens.first(where: { $0.displayID == id }) { return screen.localizedName }
        return fallback ?? "Display \(id)"
    }

    private static func savedSoftwareBrightness(uuid: String) -> Float {
        let saved = UserDefaults.standard.dictionary(forKey: DisplayControl.softwareBrightnessKey) as? [String: Double]
        return Float(saved?[uuid] ?? 1)
    }

    /// Saved once the slider or key settles: every write wakes all UserDefaults observers.
    private func saveSoftwareBrightness(_ level: Float, uuid: String) {
        pendingSaves[uuid]?.cancel()
        pendingSaves[uuid] = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            Self.persistSoftwareBrightness(level, uuid: uuid)
        }
    }

    private static func persistSoftwareBrightness(_ level: Float, uuid: String) {
        var saved = UserDefaults.standard.dictionary(forKey: DisplayControl.softwareBrightnessKey) as? [String: Double] ?? [:]
        saved[uuid] = Double(level)
        UserDefaults.standard.set(saved, forKey: DisplayControl.softwareBrightnessKey)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
