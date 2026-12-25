import SwiftUI

/// The icons macOS draws for files and apps. A service of macOS makes them, and asking waits for
/// its answer; on a Mac where it never answered, the whole notch froze. So they're asked for on a
/// queue of their own and never on the main thread.
@MainActor
@Observable
final class SystemIcons {
    static let shared = SystemIcons()

    /// Draws the icon of the file at a path, this many pixels wide.
    typealias Draw = @Sendable (_ path: String, _ pixels: Int) -> CGImage?

    private struct Key: Hashable {
        let path: String
        let pixels: Int
    }

    /// The service has answered once. Before that, nothing that asks it by itself on the main thread
    /// (AirDrop does) may be used: macOS makes its icon manager once, and everyone waits for that.
    private(set) var hasAnswered = false

    @ObservationIgnored private let draw: Draw
    /// A few at a time, so a file on a disk that doesn't answer doesn't hold up the others.
    @ObservationIgnored private let queue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 3
        queue.qualityOfService = .userInitiated
        return queue
    }()
    @ObservationIgnored private var drawn: [Key: NSImage] = [:]
    @ObservationIgnored private var loading: [Key: Task<NSImage?, Never>] = [:]
    private static let maxKept = 200

    init(draw: @escaping Draw = SystemIcons.fromMacOS) {
        self.draw = draw
    }

    /// The icon as it was last drawn, for showing at once.
    func last(_ url: URL, pixels: Int = 128) -> NSImage? {
        drawn[Key(path: url.path, pixels: pixels)]
    }

    /// The icon as it is now: a file's can change.
    func icon(for url: URL, pixels: Int = 128) async -> NSImage? {
        let key = Key(path: url.path, pixels: pixels)
        if let task = loading[key] { return await task.value }
        let task = Task { [draw, queue] in
            let image = await withCheckedContinuation { done in
                queue.addOperation { done.resume(returning: draw(key.path, key.pixels)) }
            }
            return image.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        }
        loading[key] = task
        let image = await task.value
        loading[key] = nil
        if !hasAnswered { hasAnswered = true }
        if drawn.count >= Self.maxKept { drawn.removeAll() }
        drawn[key] = image
        return image
    }

    /// Whether the service answers, asking it when nothing has yet; false when that takes longer than `wait`.
    func answers(within wait: Duration = .seconds(2)) async -> Bool {
        if hasAnswered { return true }
        Task { await icon(for: URL(fileURLWithPath: "/")) }
        let deadline = ContinuousClock.now + wait
        while !hasAnswered, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return hasAnswered
    }

    /// Drawn to pixels here: the image from NSWorkspace asks the service again when it's shown.
    nonisolated static func fromMacOS(path: String, pixels: Int) -> CGImage? {
        let whole = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        var frame = whole
        guard let icon = NSWorkspace.shared.icon(forFile: path).cgImage(forProposedRect: &frame, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(icon, in: whole)
        return context.makeImage()
    }
}

/// The icon of a file or an app. A plain symbol stands in when macOS takes long to draw it.
struct SystemIcon: View {
    let url: URL
    let size: CGFloat
    var symbol = "doc"
    /// With the file it's of: the view can be given another one while the first is still drawn.
    @State private var drawn: (url: URL, image: NSImage)?
    /// The file whose icon takes long.
    @State private var late: URL?

    var body: some View {
        Group {
            if let image = (drawn?.url == url ? drawn?.image : nil) ?? SystemIcons.shared.last(url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: symbol)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(size * 0.15)
                    .foregroundStyle(Palette.dim)
                    .opacity(late == url ? 1 : 0)
            }
        }
        .frame(width: size, height: size)
        .task(id: url) {
            guard let image = await SystemIcons.shared.icon(for: url), !Task.isCancelled else { return }
            drawn = (url, image)
        }
        .task(id: url) {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { late = url }
        }
    }
}

/// A file's preview when there is one, else its icon.
struct FileImage: View {
    let url: URL
    let preview: NSImage?
    let size: CGFloat

    var body: some View {
        if let preview {
            Image(nsImage: preview)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            SystemIcon(url: url, size: size)
        }
    }
}
