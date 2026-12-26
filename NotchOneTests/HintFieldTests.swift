import AppKit
import SwiftUI
import Testing
@testable import NotchOne

@MainActor
@Suite struct HintFieldTests {
    @MainActor @Observable final class Typed { var text = "" }

    struct Field: View {
        @Bindable var typed: Typed
        var drawsHint: Bool?

        var body: some View {
            field
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 300, height: 40)
                .background(.black)
                .environment(\.colorScheme, .dark)
        }

        @ViewBuilder private var field: some View {
            if let drawsHint {
                HintField(hint: "Search for a city", text: $typed.text, drawsHint: drawsHint)
            } else {
                HintField(hint: "Search for a city", text: $typed.text)
            }
        }
    }

    /// Borderless windows take no typing unless they say so.
    final class TypingWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    /// Off the screen, but laid out and drawn.
    @MainActor struct Drawn {
        let window: NSWindow
        let view: NSView

        init(_ field: Field) async throws {
            window = TypingWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            view = NSHostingView(rootView: field)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(300))
        }

        /// Clicking the field, without a mouse.
        func edit() async throws -> NSTextView {
            var views = [view], field: NSTextField?
            while field == nil, let next = views.popLast() {
                field = next as? NSTextField
                views += next.subviews
            }
            window.makeFirstResponder(try #require(field))
            try await Task.sleep(for: .milliseconds(200))
            return try #require(window.firstResponder as? NSTextView)
        }

        /// How white the whitest pixel is from `x` on. The hint reaches past 30, a single letter doesn't.
        func whitest(from x: CGFloat) throws -> CGFloat {
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            var most: CGFloat = 0
            for px in Int(x * scale)..<Int(140 * scale) {
                for py in 0..<rep.pixelsHigh {
                    most = max(most, rep.colorAt(x: px, y: py)?.usingColorSpace(.deviceRGB)?.greenComponent ?? 0)
                }
            }
            return most
        }
    }

    @Test func theHintIsReadableOnThisMacOS() async throws {
        let field = try await Drawn(Field(typed: Typed()))
        #expect(try field.whitest(from: 30) > 0.5)
    }

    @Test func theHintMakesWayForLettersStillBeingTyped() async throws {
        let typed = Typed()
        let field = try await Drawn(Field(typed: typed, drawsHint: true))
        let editor = try await field.edit()
        #expect(try field.whitest(from: 30) > 0.5)

        editor.setMarkedText("¨", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(200))
        #expect(typed.text.isEmpty)
        #expect(try field.whitest(from: 30) < 0.1)

        // Taken back, and typed again.
        editor.setMarkedText("", selectedRange: NSRange(location: 0, length: 0), replacementRange: editor.markedRange())
        try await Task.sleep(for: .milliseconds(200))
        #expect(try field.whitest(from: 30) > 0.5)
        editor.setMarkedText("¨", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))

        editor.insertText("ü", replacementRange: editor.markedRange())
        try await Task.sleep(for: .milliseconds(200))
        #expect(typed.text == "ü")
        #expect(try field.whitest(from: 30) < 0.1)

        editor.selectAll(nil)
        editor.delete(nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect(typed.text.isEmpty)
        #expect(try field.whitest(from: 30) > 0.5)
    }
}
