import AppKit
import CoreAudio
import os

/// Listens to what the Mac is playing (a Core Audio process tap, macOS 14.2+) and hands
/// out five band levels for the sound bars. Runs only while a playing bar is on screen,
/// and only after you pressed its Allow button (tour, Settings → General or Privacy):
/// that's when macOS asks for "System Audio Recording". Nothing is recorded or kept.
@MainActor
final class SystemAudioMeter {
    static let shared = SystemAudioMeter()
    static let enabledKey = "soundBarsFollowAudio"
    /// Set when music played but the tap heard only silence for a while: what macOS does when
    /// System Audio Recording isn't allowed (it doesn't refuse the tap, it feeds it zeros).
    /// Cleared as soon as real sound arrives.
    static let silencedKey = "soundBarsSilenced"
    /// How long music must play into silence before it counts as not allowed.
    static let silencedAfter: TimeInterval = 8

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// The setting is on and you've allowed it; until then the bars run their own loops.
    static var isListening: Bool {
        isEnabled && PermissionGate.allows(.systemAudio)
    }

    /// Views that want levels, and whether each is showing music now.
    private let listeners = NSHashTable<AudioBarsNSView>.weakObjects()
    private var tap: AudioTap?
    private var stopTask: Task<Void, Never>?
    private var wasEnabled = SystemAudioMeter.isListening
    /// When the levels went silent while something was playing.
    private var silentSince: Date?

    private init() {
        // A new output (AirPods connecting, headphones out) moves the music: listen there.
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in
            MainActor.assumeIsolated { SystemAudioMeter.shared.outputChanged() }
        }
        // Settings → General → "Sound bars follow the music" takes effect at once.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SystemAudioMeter.shared.settingChanged() }
        }
    }

    private func outputChanged() {
        guard tap != nil else { return }
        stop()
        if !listeners.allObjects.isEmpty { start() }
    }

    private func settingChanged() {
        let enabled = Self.isListening
        guard enabled != wasEnabled else { return }
        wasEnabled = enabled
        if enabled {
            if !listeners.allObjects.isEmpty { start() }
        } else {
            stop()
            for view in listeners.allObjects { view.soundStopped() }
        }
    }

    /// A bar view came on screen playing, or stopped.
    func update(_ view: AudioBarsNSView, active: Bool) {
        if active { listeners.add(view) } else { listeners.remove(view) }
        if !listeners.allObjects.isEmpty {
            stopTask?.cancel()
            stopTask = nil
            start()
        } else if tap != nil, stopTask == nil {
            // Pauses and track changes come and go; don't tear the tap down for a blink.
            stopTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                self?.stop()
            }
        }
    }

    /// The Allow button: turns the setting on and listens for a moment, which is when macOS
    /// asks. With music playing the bars keep listening; otherwise it stops again.
    func requestAccess() {
        PermissionGate.markRequested(.systemAudio)
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        UserDefaults.standard.removeObject(forKey: Self.silencedKey)
        start()
        guard listeners.allObjects.isEmpty, tap != nil, stopTask == nil else { return }
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, self?.listeners.allObjects.isEmpty == true else { return }
            self?.stop()
        }
    }

    private func start() {
        guard tap == nil, Self.isListening else { return }
        guard #available(macOS 14.2, *) else { return }
        tap = AudioTap { [weak self] levels in
            self?.publish(levels)
        }
        if tap?.start() != true { tap = nil }
    }

    private func stop() {
        stopTask?.cancel()
        stopTask = nil
        tap?.stop()
        tap = nil
        silentSince = nil
    }

    private func publish(_ levels: [Float]) {
        // A delivery queued just before the tap stopped mustn't wake the bars again.
        guard tap != nil, Self.isListening else { return }
        noteSilence(levels)
        for view in listeners.allObjects { view.show(levels: levels) }
    }

    /// Music playing (a bar is listening) into nothing but zeros means macOS isn't letting
    /// the tap hear it; Settings says so. Real sound clears it.
    private func noteSilence(_ levels: [Float]) {
        let defaults = UserDefaults.standard
        if (levels.max() ?? 0) > AudioBarsNSView.silence {
            silentSince = nil
            if defaults.bool(forKey: Self.silencedKey) { defaults.removeObject(forKey: Self.silencedKey) }
            return
        }
        guard !listeners.allObjects.isEmpty else { return }
        let since = silentSince ?? Date()
        silentSince = since
        if Date().timeIntervalSince(since) >= Self.silencedAfter, !defaults.bool(forKey: Self.silencedKey) {
            defaults.set(true, forKey: Self.silencedKey)
        }
    }
}

/// The tap, its private aggregate device and the IO callback. Audio arrives on its own
/// queue; levels go to the main thread at most ~30 times a second.
private final class AudioTap: @unchecked Sendable {
    private let deliver: @MainActor ([Float]) -> Void
    private let queue = DispatchQueue(label: "notchone.audio-meter", qos: .userInteractive)
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    /// Touched only on `queue`.
    private var bands = AudioBands()
    private var lastDelivery: UInt64 = 0
    private let log = Logger(subsystem: "com.atayug.notchone", category: "AudioMeter")

    init(deliver: @escaping @MainActor ([Float]) -> Void) {
        self.deliver = deliver
    }

    @available(macOS 14.2, *)
    func start() -> Bool {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(description, &tapID) == noErr, tapID != kAudioObjectUnknown else {
            log.error("Couldn't create the audio tap")
            return false
        }
        guard let outputUID = Self.defaultOutputUID() else {
            stop()
            return false
        }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "NotchOne Sound Bars",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &deviceID) == noErr else {
            log.error("Couldn't create the aggregate device")
            stop()
            return false
        }
        let rate = Self.sampleRate(of: tapID)
        queue.sync { bands.sampleRate = rate }
        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, queue) { [weak self] _, input, _, _, _ in
            self?.process(input)
        }
        guard status == noErr, let procID, AudioDeviceStart(deviceID, procID) == noErr else {
            log.error("Couldn't start listening")
            stop()
            return false
        }
        return true
    }

    func stop() {
        if deviceID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(deviceID, procID)
                AudioDeviceDestroyIOProcID(deviceID, procID)
            }
            AudioHardwareDestroyAggregateDevice(deviceID)
            deviceID = AudioObjectID(kAudioObjectUnknown)
        }
        procID = nil
        if tapID != kAudioObjectUnknown {
            if #available(macOS 14.2, *) { AudioHardwareDestroyProcessTap(tapID) }
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    /// On `queue`: mixes the channels to mono, analyses, and passes levels on.
    private func process(_ input: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = buffers.first, let data = first.mData else { return }
        let channels = Int(max(1, first.mNumberChannels))
        let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / channels
        guard frames > 0 else { return }
        let samples = data.assumingMemoryBound(to: Float.self)
        var mono = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            var sum: Float = 0
            for channel in 0..<channels { sum += samples[frame * channels + channel] }
            mono[frame] = sum / Float(channels)
        }
        guard let levels = mono.withUnsafeBufferPointer({ bands.add($0) }) else { return }
        let now = DispatchTime.now().uptimeNanoseconds
        guard now - lastDelivery > 33_000_000 else { return }
        lastDelivery = now
        let deliver = deliver
        DispatchQueue.main.async {
            MainActor.assumeIsolated { deliver(levels) }
        }
    }

    private static func defaultOutputUID() -> String? {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else {
            return nil
        }
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioDevicePropertyDeviceUID
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }

    private static func sampleRate(of tap: AudioObjectID) -> Double {
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format) == noErr, format.mSampleRate > 0 else {
            return 48_000
        }
        return format.mSampleRate
    }
}
