import SwiftUI

/// The icons macOS draws for files and apps. A service of macOS makes them, and asking waits for
/// its answer; on a Mac where it never answered, the whole notch froze. So they're asked for on a
/// queue of their own and never on the main thread.
@MainActor
final class SystemIcons {
    static let shared = SystemIcons()

    /// Draws the icon of the file at a path, this many pixels wide.
    typealias Draw = @Sendable (_ path: String, _ pixels: Int) -> CGImage?

    private struct Key: Hashable {
        let path: String
        let pixels: Int
    }

    private let draw: Draw
    /// One at a time: when one question hangs, the next would only hang too.
    private let queue = DispatchQueue(label: "com.atayug.notchone.icons", qos: .userInitiated)
    private var drawn: [Key: NSImage] = [:]
    private var loading: [Key: Task<NSImage?, Never>] = [:]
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
                queue.async { done.resume(returning: draw(key.path, key.pixels)) }
            }
            return image.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        }
        loading[key] = task
        let image = await task.value
        loading[key] = nil
        if drawn.count >= Self.maxKept { drawn.removeAll() }
        drawn[key] = image
        return image
    }

    /// Drawn to pixels here: the image from NSWorkspace asks the service again when it's shown.
    nonisolated static func fromMacOS(path: String, pixels: Int) -> CGImage? {
        var frame = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        return NSWorkspace.shared.icon(forFile: path).cgImage(forProposedRect: &frame, context: nil, hints: nil)
    }
}

/// The icon of a file or an app. A plain symbol stands in when macOS takes long to draw it.
struct SystemIcon: View {
    let url: URL
    let size: CGFloat
    var symbol = "doc"
    @State private var icon: NSImage?
    @State private var isLate = false

    var body: some View {
        Group {
            if let image = icon ?? SystemIcons.shared.last(url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: symbol)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(size * 0.15)
                    .foregroundStyle(Palette.dim)
                    .opacity(isLate ? 1 : 0)
            }
        }
        .frame(width: size, height: size)
        .task(id: url) {
            icon = SystemIcons.shared.last(url)
            icon = await SystemIcons.shared.icon(for: url)
        }
        .task(id: url) {
            isLate = false
            try? await Task.sleep(for: .milliseconds(300))
            isLate = !Task.isCancelled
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
