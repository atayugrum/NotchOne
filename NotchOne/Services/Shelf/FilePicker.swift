import AppKit

/// The standard Open dialog, for adding files to the Shelf without dragging them.
@MainActor
enum FilePicker {
    /// Shows the dialog (files and folders, several at once) and hands back what was chosen.
    /// Nothing is called when it's cancelled.
    static func chooseFiles(_ chosen: @escaping @MainActor ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = true
        panel.prompt = String(localized: "Add to Shelf")
        panel.message = String(localized: "Choose files or folders to keep on the Shelf.")
        // NotchOne lives in the menu bar: without this the dialog opens behind other apps.
        NSApp.activate()
        panel.begin { response in
            guard response == .OK, !panel.urls.isEmpty else { return }
            MainActor.assumeIsolated { chosen(panel.urls) }
        }
    }
}
