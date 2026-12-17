import SwiftUI

/// Settings → Layout: what goes where, in every state of the notch.
struct LayoutPage: View {
    @AppStorage(SettingsKey.hiddenHeaderItems) private var hiddenHeader = ""
    @AppStorage(SettingsKey.hiddenCompactItems) private var hiddenCompact = ""
    @AppStorage(SettingsKey.earPriority) private var earPriority = SettingsDefault.earPriority
    @AppStorage(SettingsKey.leftEarClick) private var leftEar = SettingsDefault.leftEarClick
    @AppStorage(SettingsKey.rightEarClick) private var rightEar = SettingsDefault.rightEarClick

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            TabsGroup()

            SettingsGroup(title: "Bottom bar") {
                ForEach(Array(HeaderItem.allCases.enumerated()), id: \.element) { index, item in
                    if index > 0 { RowDivider() }
                    ToggleRow(title: .verbatim(item.title), isOn: shown(item.rawValue, hiddenIn: $hiddenHeader))
                }
            }

            SettingsGroup(title: "Closed notch", footer: "Clicking the middle of the notch always opens it.") {
                ChoiceRow(title: "While music plays", options: EarPriority.allCases, selection: $earPriority) { $0.title }
                RowDivider()
                earRow("Left side click", value: leftEar) { leftEar = $0 }
                RowDivider()
                earRow("Right side click", value: rightEar) { rightEar = $0 }
            }

            SettingsGroup(title: "Compact row") {
                ForEach(Array(CompactItem.allCases.enumerated()), id: \.element) { index, item in
                    if index > 0 { RowDivider() }
                    ToggleRow(title: .verbatim(item.title), isOn: shown(item.rawValue, hiddenIn: $hiddenCompact))
                }
            }
        }
    }

    // MARK: - Shared rows

    private func earRow(_ title: LocalizedStringKey, value: EarClick, choose: @escaping (EarClick) -> Void) -> some View {
        SettingsRow(title: title) {
            PillMenu(value: value.title, options: EarClick.allCases.map { ($0.rawValue, $0.title) }) { name in
                if let click = EarClick(rawValue: name) { choose(click) }
            }
        }
    }

    private func shown(_ name: String, hiddenIn list: Binding<String>) -> Binding<Bool> {
        Binding {
            !LayoutLogic.contains(name, in: list.wrappedValue)
        } set: { visible in
            list.wrappedValue = LayoutLogic.setting(name, in: list.wrappedValue, to: !visible)
        }
    }
}

/// The tab bar's tabs: show or hide each, and their order. In Settings → Layout and the tour.
struct TabsGroup: View {
    @AppStorage(SettingsKey.tabOrder) private var tabOrder = SettingsDefault.tabOrder
    @AppStorage(SettingsKey.hiddenTabs) private var hiddenTabs = SettingsDefault.hiddenTabs
    var footer: LocalizedStringKey = "Drag to reorder. Hidden tabs stay out of the tab bar. With more than six, the rest go into the … menu."

    var body: some View {
        SettingsGroup(title: "Tabs", footer: footer) {
            let tabs = AppearanceLogic.allTabs(order: tabOrder).filter(\.inTabBar)
            ForEach(Array(tabs.enumerated()), id: \.element) { index, tab in
                if index > 0 { RowDivider() }
                HStack(spacing: Space.s) {
                    Image(systemName: tab.symbol).frame(width: 18).foregroundStyle(.secondary)
                    Text(tab.title).font(Typo.body)
                    Spacer()
                    reorderButtons(index: index, count: tabs.count, title: tab.title) { offset in
                        tabOrder = AppearanceLogic.order(saved: tabOrder, rearranged: AppearanceLogic.move(tab, by: offset, in: tabs))
                    }
                    Toggle(tab.title, isOn: visibility(of: tab))
                        .toggleStyle(GlassSwitchStyle())
                        .labelsHidden()
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
                .draggable(tab.rawValue)
                .dropDestination(for: String.self) { names, _ in
                    guard let moved = names.first.flatMap(NotchTab.init(rawValue:)) else { return false }
                    tabOrder = AppearanceLogic.order(saved: tabOrder, rearranged: LayoutLogic.move(moved, before: tab, in: tabs))
                    return true
                }
            }
        }
    }

    private func visibility(of tab: NotchTab) -> Binding<Bool> {
        Binding {
            !LayoutLogic.contains(tab.rawValue, in: hiddenTabs)
        } set: { visible in
            if let hidden = Self.hidden(tab, visible: visible, in: hiddenTabs) { hiddenTabs = hidden }
        }
    }

    /// The hidden list with `tab` shown or hidden; nil when that would hide the last tab.
    static func hidden(_ tab: NotchTab, visible: Bool, in hiddenTabs: String) -> String? {
        let hidden = LayoutLogic.setting(tab.rawValue, in: hiddenTabs, to: !visible)
        // Only tabs that could show count: a hidden tab that isn't available now (Pasha
        // while he's off) mustn't stop the last real one from being hidden or shown.
        let available = NotchTab.allCases.filter { $0.inTabBar && !AppearanceLogic.unavailableTabs.contains($0) }
        let hiddenCount = available.filter { LayoutLogic.contains($0.rawValue, in: hidden) }.count
        guard hiddenCount < available.count else { return nil }
        return hidden
    }
}

/// Up and down buttons for a row in a list you can reorder.
@MainActor func reorderButtons(index: Int, count: Int, title: String, move: @escaping (Int) -> Void) -> some View {
    Group {
        IconButton(symbol: "chevron.up", size: 10, frame: 22, label: "Move \(title) up") { move(-1) }
            .disabled(index == 0)
            .opacity(index == 0 ? 0.3 : 1)
        IconButton(symbol: "chevron.down", size: 10, frame: 22, label: "Move \(title) down") { move(1) }
            .disabled(index == count - 1)
            .opacity(index == count - 1 ? 0.3 : 1)
    }
}
