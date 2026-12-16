import AppKit
import QuartzCore

/// Ticks with the display's refresh, so Pasha and his toys move smoothly (60 or 120 times a
/// second) instead of on a coarse timer. It only runs while something is waiting for the
/// next frame.
@MainActor
final class FrameClock: NSObject {
    private var link: CADisplayLink?
    private var waiters: [UUID: CheckedContinuation<Void, Never>] = [:]
    private var lastFrame: CFTimeInterval?

    init(view: NSView) {
        super.init()
        let link = view.displayLink(target: self, selector: #selector(tick(_:)))
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Waits for the next frame; returns the seconds since the last one (at most a twentieth,
    /// so a stall doesn't turn into a jump).
    func nextFrame() async -> CGFloat {
        guard let link else {
            try? await Task.sleep(for: .milliseconds(16))
            return 1.0 / 60
        }
        let id = UUID()
        await withCheckedContinuation { continuation in
            waiters[id] = continuation
            if link.isPaused {
                lastFrame = nil
                link.isPaused = false
            }
            // A display asleep or a window on no screen sends no frames: don't wait forever.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(50))
                self?.waiters.removeValue(forKey: id)?.resume()
            }
        }
        let now = CACurrentMediaTime()
        defer { lastFrame = now }
        guard let lastFrame else { return 1.0 / 60 }
        return CGFloat(min(0.05, max(0.001, now - lastFrame)))
    }

    @objc private func tick(_ link: CADisplayLink) {
        let ready = waiters.values
        waiters.removeAll()
        if ready.isEmpty {
            link.isPaused = true
            return
        }
        ready.forEach { $0.resume() }
    }

    func stop() {
        link?.invalidate()
        link = nil
        let ready = waiters.values
        waiters.removeAll()
        ready.forEach { $0.resume() }
    }
}
