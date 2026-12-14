import Foundation

/// How much the open notch shows.
enum NotchMode: String, CaseIterable, Identifiable, Sendable {
    /// Tab bar and the selected tab.
    case full
    /// One row of glanceable things; click to see everything.
    case compact

    var id: String { rawValue }
    var title: String { self == .full ? String(localized: "Full") : String(localized: "Compact") }
}
