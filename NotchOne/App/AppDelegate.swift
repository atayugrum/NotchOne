import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: ServiceCoordinator?
    private var notches: NotchScreens?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AppLanguage.atLaunch
        // Unit tests launch the app as a host; don't put a window on screen then.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        #if DEBUG
        if let zip = UserDefaults.standard.string(forKey: "debugUpdateZip"),
           let target = UserDefaults.standard.string(forKey: "debugUpdateTarget") {
            UpdateStore.debugInstall(zip: URL(fileURLWithPath: zip), target: URL(fileURLWithPath: target))
            exit(0)
        }
        #endif
        LaunchAtLogin.refreshIfMoved()
        CommandLineTool.relinkIfStale()

        let services = ServiceCoordinator()
        services.start()
        self.services = services

        let notches = NotchScreens(activity: services.activity)
        notches.start()
        self.notches = notches
        // Shortcuts and Settings links go to the notch on the pointer's display.
        SettingsOpener.handler = { [weak notches] page in notches?.active?.openSettings(page) }

        if Translator.isSupported {
            HotKeyCenter.shared.register(.translate) { [weak notches] in notches?.active?.translateSelection() }
        }
        HotKeyCenter.shared.register(.palette) { [weak notches] in notches?.active?.toggleSearch() }
        // After a crash: displays NotchOne took out come back even if monitor control was
        // turned off since.
        DisplayController.shared.reconnectAll()
        if DisplayControl.isEnabled {
            DisplayController.shared.start()
            DisplayShortcuts.shared.registerAll()
        }
    }

    /// `notchone://` URLs (Shortcuts, scripts, hooks).
    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach { services?.input.receive(url: $0) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregisterAll()
        // Displays taken out of the layout come back when NotchOne quits.
        DisplayController.shared.reconnectAll()
        if DisplayController.shared.isStarted { DisplayController.shared.stop() }
        notches?.stop()
        services?.stop()
    }
}
