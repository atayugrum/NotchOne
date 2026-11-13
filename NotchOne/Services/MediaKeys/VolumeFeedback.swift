import AppKit

/// The "pop" macOS plays after a volume change, through the current output (so it comes
/// out of the monitor at its new volume).
@MainActor
enum VolumeFeedback {
    private static let path = "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff"
    private static let sound = NSSound(contentsOfFile: path, byReference: true)

    /// System Settings → Sound → "Play feedback when volume is changed".
    static var isOn: Bool {
        UserDefaults.standard.integer(forKey: "com.apple.sound.beep.feedback") == 1
    }

    static func play() {
        guard let sound else { return }
        if sound.isPlaying { sound.stop() }
        sound.play()
    }
}
