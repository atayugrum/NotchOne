// A bare SwiftUI canvas without anything of NotchOne: does it survive on this Mac's GPU?
import AppKit
import Metal
import SwiftUI

@main struct Probe {
    @MainActor static func main() {
        let device = MTLCreateSystemDefaultDevice() as? NSObject
        print("GPU:", device?.value(forKey: "name") ?? "none", "architecture:", (device?.value(forKey: "architecture") as? NSObject)?.value(forKey: "name") ?? "nil")
        fflush(stdout)
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let view = TimelineView(.animation) { time in
            Canvas { canvas, size in
                let t = time.date.timeIntervalSinceReferenceDate
                for i in 0..<20 {
                    var c = canvas; c.addFilter(.blur(radius: 2)); c.opacity = 0.6
                    c.fill(Path(ellipseIn: CGRect(x: 10 * Double(i), y: 40 + 20 * sin(t + Double(i)), width: 14, height: 14)), with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                }
            }
        }.frame(width: 300, height: 120)
        let w = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 300, height: 120), styleMask: .borderless, backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: view); w.level = .floating; w.orderFrontRegardless()
        Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { _ in print("alive"); fflush(stdout); exit(0) }
        app.run()
    }
}
