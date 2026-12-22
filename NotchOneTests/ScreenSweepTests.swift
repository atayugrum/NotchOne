import AppKit
import SwiftUI
import Testing
@testable import NotchOne

/// Draws every tab at every size, compact mode and every Settings page to PNG files, to look
/// over before a release. Skipped unless asked for:
///
///     TEST_RUNNER_NOTCHONE_SWEEP=/path/to/folder xcodebuild test … -testLanguage tr \
///         -only-testing:NotchOneTests/ScreenSweepTests
///
/// Each tab is drawn the size it opens at, with the margins of NotchRootView; a Settings page
/// at the width it gets beside the page list, its full height (it scrolls in the notch).
/// sweep-report.txt lists each one's natural height against its room.
@MainActor
struct ScreenSweepTests {
    nonisolated private static let folder = ProcessInfo.processInfo.environment["NOTCHONE_SWEEP"]

    private let notchHeight: CGFloat = 32

    @Test(.enabled(if: folder != nil)) func sweep() throws {
        let folder = try #require(Self.folder)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        var report: [String] = []
        for size in PanelSize.allCases {
            for playing in [false, true] {
                let model = makeModel(size: size, playing: playing)
                for tab in NotchTab.allCases where tab.inTabBar && (playing ? [.home, .nowPlaying].contains(tab) : true) {
                    model.show(tab)
                    let name = "tab-\(size.rawValue)-\(tab.rawValue)\(playing ? "-playing" : "")"
                    report.append(try drawTab(model, name: name, folder: folder))
                }
            }
        }
        TypeScale.shared.size = .large
        for size in [PanelSize.compact, .regular] {
            for playing in [false, true] {
                let model = makeModel(size: size, playing: playing)
                for tab in NotchTab.allCases where tab.inTabBar && (playing ? [.home, .nowPlaying].contains(tab) : true) {
                    model.show(tab)
                    report.append(try drawTab(model, name: "largetext-\(size.rawValue)-\(tab.rawValue)\(playing ? "-playing" : "")", folder: folder))
                }
            }
        }
        report.append(try drawTab(makeModel(size: .regular, playing: true, mode: .compact), name: "largetext-compactmode", folder: folder))
        TypeScale.shared.size = .regular
        let compact = makeModel(size: .regular, playing: true, mode: .compact)
        report.append(try drawTab(compact, name: "compact-playing", folder: folder))

        let settingsModel = makeModel(size: .regular, playing: false)
        let width = NotchLayout.settingsSize(base: PanelSize.regular.openSize).width - 2 * (19 + 18) - 156 - Space.m
        for page in SettingsPage.allCases {
            let view = NotchSettingsView.page(page, model: settingsModel)
            let height = try draw(view, width: width, height: nil, name: "settings-\(page.rawValue)", folder: folder)
            report.append("settings-\(page.rawValue): \(Int(height)) tall at \(Int(width)) wide")
        }
        try report.joined(separator: "\n").write(toFile: "\(folder)/sweep-report.txt", atomically: true, encoding: .utf8)
    }

    // MARK: - Drawing

    private func makeModel(size: PanelSize, playing: Bool, mode: NotchMode = .full) -> NotchViewModel {
        let activity = ActivityState()
        activity.battery = BatteryStatus(percent: 84, isPluggedIn: true, isCharging: true, isCharged: false)
        if playing {
            activity.nowPlaying = NowPlayingInfo(
                source: .spotify, title: "Mr. Saxobeat - Radio Edit", artist: "Alexandra Stan", album: "Saxobeats",
                duration: 186, position: 7, isPlaying: true, updatedAt: Date()
            )
            activity.artwork = NSImage(size: NSSize(width: 300, height: 300), flipped: false) { rect in
                NSColor.systemPink.setFill()
                rect.fill()
                return true
            }
        }
        let metrics = NotchMetrics(notchRect: CGRect(x: 865, y: 1050, width: 190, height: notchHeight), hasHardwareNotch: true)
        let model = NotchViewModel(activity: activity, metrics: metrics, panelFrame: CGRect(x: 576, y: 600, width: 768, height: 480))
        let name = "notchone-sweep-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.set(size.rawValue, forKey: SettingsKey.panelSize)
        defaults.set(mode.rawValue, forKey: SettingsKey.notchMode)
        defaults.set(NotchOutline.notch.rawValue, forKey: SettingsKey.notchOutline)
        model.applySettings(defaults)
        defaults.removePersistentDomain(forName: name)
        model.open()
        return model
    }

    /// The tab inside the open shape's margins, the size it opens at.
    private func drawTab(_ model: NotchViewModel, name: String, folder: String) throws -> String {
        let size = model.openSize
        let top = NotchLayout.contentTopInset(outline: .notch, notchHeight: notchHeight)
        let content = OpenNotchContent(model: model, accent: nil)
            .padding(.top, top)
            .padding(.horizontal, 19 + 18)
            .padding(.bottom, Space.l)
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(
                LinearGradient(colors: [.black, Color(white: 0.16)], startPoint: .top, endPoint: .bottom)
            )
        _ = try draw(content, width: size.width, height: size.height, name: name, folder: folder)
        return "\(name): \(Int(size.width))×\(Int(size.height))"
    }

    /// Draws `view` through AppKit (so text fields, sliders and scroll views look real) and
    /// returns the height it took.
    @discardableResult
    private func draw(_ view: some View, width: CGFloat, height: CGFloat?, name: String, folder: String) throws -> CGFloat {
        let root = view
            .frame(width: width, height: height, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: height == nil)
            .background(Color(white: 0.13))
            .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: root)
        let fitting = host.fittingSize
        host.frame = CGRect(origin: .zero, size: CGSize(width: width, height: height ?? fitting.height))
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
        return host.frame.height
    }
}
