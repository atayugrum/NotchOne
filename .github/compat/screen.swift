import AppKit

// wallpaper <file.png>   a busy, colourful wallpaper, so what shows through the glass can be seen
// wait <pid> <seconds>   until that app has a window at the top of the screen; prints how long it took
// point <dx> <y>         moves the pointer there, dx from the middle of the screen
// scroll <lines>         turns the wheel where the pointer is
// copy <file>            puts a file on the clipboard, as Finder does
// transparency           true when the Mac reduces transparency
let args = CommandLine.arguments
switch args[1] {
case "wallpaper":
    let size = NSSize(width: 1920, height: 1080)
    let image = NSImage(size: size, flipped: false) { rect in
        NSGradient(colors: [.systemOrange, .systemPink, .systemBlue, .systemTeal])!.draw(in: rect, angle: -20)
        for i in 0..<24 {
            NSColor(white: i.isMultiple(of: 2) ? 1 : 0, alpha: 0.55).setFill()
            NSRect(x: CGFloat(i) * 80, y: 0, width: 26, height: size.height).fill()
        }
        for y in stride(from: 40.0, to: 1080, by: 60) {
            ("NotchOne glass test 0123456789 " as NSString).draw(at: NSPoint(x: 300, y: y), withAttributes: [
                .font: NSFont.boldSystemFont(ofSize: 34), .foregroundColor: NSColor.white,
            ])
        }
        return true
    }
    let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    let url = URL(fileURLWithPath: args[2])
    try! png.write(to: url)
    for screen in NSScreen.screens { try! NSWorkspace.shared.setDesktopImageURL(url, for: screen) }
case "wait":
    let pid = Int(args[2])!, limit = Double(args[3])!, start = Date()
    while Date().timeIntervalSince(start) < limit {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let there = windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? Int == pid,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return bounds["Y"]! < 60 && bounds["Width"]! > 100
        }
        if there { print(String(format: "%.1f", Date().timeIntervalSince(start))); exit(0) }
        usleep(100_000)
    }
    exit(1)
case "point":
    let middle = CGDisplayBounds(CGMainDisplayID()).midX
    let to = CGPoint(x: middle + Double(args[2])!, y: Double(args[3])!)
    let from = CGEvent(source: nil)!.location
    for step in 1...20 {
        let part = Double(step) / 20
        let at = CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: at, mouseButton: .left)!.post(tap: .cghidEventTap)
        usleep(15_000)
    }
case "scroll":
    let at = CGEvent(source: nil)!.location
    for _ in 0..<abs(Int(args[2])!) {
        let turn = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int(args[2])! < 0 ? -30 : 30, wheel2: 0, wheel3: 0)!
        turn.location = at
        turn.post(tap: .cgSessionEventTap)
        usleep(20_000)
    }
    usleep(500_000)
case "copy":
    let started = Date()
    let count = NSPasteboard.general.clearContents()
    let cleared = Date().timeIntervalSince(started)
    let written = NSPasteboard.general.writeObjects([URL(fileURLWithPath: args[2]) as NSURL])
    print("copied: \(written), change \(count), cleared after \(Int(cleared * 1000)) ms, written after \(Int(Date().timeIntervalSince(started) * 1000)) ms")
    // Here until the app has read it.
    RunLoop.main.run(until: Date().addingTimeInterval(3))
case "transparency": print(NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)
default: exit(64)
}
