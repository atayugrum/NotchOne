import Foundation

/// Something the header can show on its right.
enum HeaderItem: String, CaseIterable, Identifiable, Sendable {
    case focus, weather, battery, clock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: String(localized: "Focus")
        case .weather: String(localized: "Weather")
        case .battery: String(localized: "Battery")
        case .clock: String(localized: "Clock")
        }
    }
}

/// Something the compact row can show beside what's playing.
enum CompactItem: String, CaseIterable, Identifiable, Sendable {
    case live, weather, battery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: String(localized: "Notifications")
        case .weather: String(localized: "Weather")
        case .battery: String(localized: "Battery")
        }
    }
}

/// Pure helpers for the comma-separated lists the layout is saved in.
enum LayoutLogic {
    static func contains(_ name: String, in list: String) -> Bool {
        list.split(separator: ",").contains(Substring(name))
    }

    static func setting(_ name: String, in list: String, to isIn: Bool) -> String {
        var names = Set(list.split(separator: ",").map(String.init))
        if isIn { names.insert(name) } else { names.remove(name) }
        return names.sorted().joined(separator: ",")
    }

    /// `item` moved to just before `target`.
    static func move<T: Equatable>(_ item: T, before target: T, in order: [T]) -> [T] {
        guard item != target, order.contains(item), order.contains(target) else { return order }
        var copy = order.filter { $0 != item }
        copy.insert(item, at: copy.firstIndex(of: target) ?? copy.endIndex)
        return copy
    }
}
