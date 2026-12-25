// Draws the same hint in several ways, one under the other, to see which macOS keeps its colour.
import AppKit
import SwiftUI

let hintColor = Color.white.opacity(0.58)
func coloured(_ s: String) -> AttributedString { var a = AttributedString(s); a.foregroundColor = hintColor; return a }
func appKit(_ s: String) -> AttributedString { var a = AttributedString(s); a.appKit.foregroundColor = NSColor.white.withAlphaComponent(0.58); return a }

struct Hints: View {
    @State var text = ""
    var axis: Axis
    let s = "Search clipboard, shelf"
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                TextField(LocalizedStringKey(s), text: $text, axis: axis)                                                          // 0 plain
                TextField(LocalizedStringKey(s), text: $text, prompt: Text(s).foregroundStyle(hintColor), axis: axis)              // 1 the fix today
                TextField(LocalizedStringKey(s), text: $text, prompt: Text(s).foregroundColor(hintColor), axis: axis)              // 2
                TextField(LocalizedStringKey(s), text: $text, prompt: Text(coloured(s)), axis: axis)                               // 3
                TextField(LocalizedStringKey(s), text: $text, prompt: Text(appKit(s)), axis: axis)                                 // 4
                TextField(LocalizedStringKey(s), text: $text, prompt: Text(s).foregroundStyle(.white), axis: axis)                 // 5
                TextField(LocalizedStringKey(s), text: $text, prompt: Text(verbatim: ""), axis: axis)                              // 6 drawn by us
                    .overlay(alignment: .topLeading) { if text.isEmpty { Text(s).foregroundStyle(hintColor).allowsHitTesting(false) } }
                Text(s).foregroundStyle(hintColor)                                                                                  // 7 the aim
            }
            .frame(width: 300, height: 40, alignment: .leading)
        }
        .textFieldStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
        .background(.black).environment(\.colorScheme, .dark)
    }
}

@MainActor func draw(_ axis: Axis, to path: String) {
    let view = NSHostingView(rootView: Hints(axis: axis))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 320), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(1))
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    // And as it's on the screen.
    guard CommandLine.arguments.contains("screen") else { return }
    window.level = .screenSaver
    window.setFrameOrigin(NSPoint(x: 200, y: 200)); window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    let shot = Process(); shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path.replacingOccurrences(of: ".png", with: "-screen.png")]
    try! shot.run(); shot.waitUntilExit()
    window.orderOut(nil)
}
@main struct Probe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(CommandLine.arguments.contains("screen") ? .accessory : .prohibited)
        let out = CommandLine.arguments[1]
        draw(.horizontal, to: out + "/hints-line.png")
        draw(.vertical, to: out + "/hints-box.png")
    }
}
