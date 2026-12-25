import SwiftUI

/// A titled glass card of setting rows, with an optional note under it.
struct SettingsGroup<Content: View>: View {
    var title: LocalizedStringKey?
    var footer: LocalizedStringKey?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs + 2) {
            if let title {
                Text(title)
                    .textCase(.uppercase)
                    .font(Typo.text(10, weight: .semibold))
                    .foregroundStyle(Palette.dim)
                    .padding(.leading, Space.xs)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
            if let footer {
                Text(footer)
                    .font(Typo.micro)
                    .foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.xs)
            }
        }
    }
}

/// One line: a title (and a short note) on the left, a control on the right.
struct SettingsRow<Trailing: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Typo.body)
                if let detail {
                    Text(detail)
                        .font(Typo.micro)
                        .foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Space.s)
            trailing
        }
        .padding(.vertical, Space.s)
        .frame(minHeight: 34)
    }
}

/// A row with a switch.
struct ToggleRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(GlassSwitchStyle())
                .labelsHidden()
        }
    }
}

/// The system switch turns grey in the notch (the panel is never the active window), so
/// on and off would look alike. This one is green when on, dim when off.
struct GlassSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        Button {
            withAnimation(Motion.quick) { configuration.isOn.toggle() }
        } label: {
            Capsule()
                .fill(isOn ? Color.green.opacity(0.85) : Color.white.opacity(0.16))
                .frame(width: 32, height: 19)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                        .padding(2)
                }
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// A small segmented control in the notch's style: capsules, the chosen one lit.
struct SegmentedChoice<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(Motion.tab) { selection = option }
                } label: {
                    Text(title(option))
                        .font(Typo.captionStrong)
                        .padding(.horizontal, Space.s + 2)
                        .frame(height: 22)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(.white.opacity(0.18))
                                    .matchedGeometryEffect(id: "choice", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? .white : Palette.dim)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Palette.control, in: Capsule())
        .fixedSize()
    }
}

/// A row with a segmented choice.
struct ChoiceRow<Value: Hashable>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            // "Regular" alone doesn't say of what.
            SegmentedChoice(options: options, selection: $selection, title: label)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title)
        }
    }
}

/// A row with a slider and its value.
struct SliderRow: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    let format: (Double) -> String

    /// The slider isn't told about the steps: it would draw a mark for each, and macOS 14 and 15
    /// cover the track with them.
    private var stepped: Binding<Double> {
        Binding {
            value
        } set: { new in
            let new = Self.nearest(new, step: step, in: range)
            if new != value { value = new }
        }
    }

    nonisolated static func nearest(_ value: Double, step: Double?, in range: ClosedRange<Double>) -> Double {
        let whole = step.map { range.lowerBound + ((value - range.lowerBound) / $0).rounded() * $0 } ?? value
        return min(max(whole, range.lowerBound), range.upperBound)
    }

    var body: some View {
        SettingsRow(title: title) {
            HStack(spacing: Space.s) {
                Slider(value: stepped, in: range)
                    .controlSize(.small)
                    .frame(width: 160)
                    .accessibilityLabel(title)
                    .accessibilityValue(format(value))
                    .accessibilityAdjustableAction { direction in
                        // Of its own accord it moves by a tenth of the range, past most of the steps.
                        let by = step ?? (range.upperBound - range.lowerBound) / 10
                        stepped.wrappedValue = value + (direction == .increment ? by : -by)
                    }
                Text(format(value))
                    .font(Typo.number(11, weight: .medium))
                    .foregroundStyle(Palette.dim)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 50, alignment: .trailing)
            }
        }
    }
}

/// A pill that opens a menu of choices: "To  Türkçe ⌄". For long lists like languages.
struct PillMenu: View {
    var title: LocalizedStringKey?
    let value: String
    let options: [(id: String, name: String)]
    var extra: (id: String, name: String)?
    let choose: (String) -> Void

    var body: some View {
        Menu {
            if let extra {
                Button(extra.name) { choose(extra.id) }
                Divider()
            }
            ForEach(options, id: \.id) { option in
                Button(option.name) { choose(option.id) }
            }
        } label: {
            HStack(spacing: Space.xs) {
                if let title { Text(title).foregroundStyle(Palette.dim) }
                Text(value)
                Image(systemName: "chevron.down").font(Typo.text(8, weight: .bold)).foregroundStyle(Palette.dim)
            }
            .font(Typo.captionStrong)
            .padding(.horizontal, Space.s + 2)
            .frame(height: 26)
            .background(Palette.control, in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(title.map { Text($0) } ?? Text(verbatim: value))
        .accessibilityValue(value)
    }
}

/// "Granted ✓" in green.
struct GrantedBadge: View {
    var text: LocalizedStringKey = "Granted"

    var body: some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(Typo.captionStrong)
            .foregroundStyle(.green)
    }
}

/// A thin line between rows in a group.
struct RowDivider: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(height: 0.5)
    }
}

enum PrivacyPane {
    /// Opens Privacy & Security at `anchor` (Privacy_Automation, Privacy_Camera…) in System
    /// Settings, falling back to the older address.
    static func open(_ anchor: String) {
        let addresses = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)",
            "x-apple.systempreferences:com.apple.preference.security?\(anchor)",
        ]
        for address in addresses {
            if let url = URL(string: address), NSWorkspace.shared.open(url) { return }
        }
    }
}

extension LocalizedStringKey {
    /// Text that's already translated (a tab title) or a name: shown as it is.
    static func verbatim(_ text: String) -> LocalizedStringKey {
        "\(text)"
    }
}

/// The preset colours as dots; the chosen one has a ring.
struct ColourSwatches: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(NotchTint.presets, id: \.self) { hex in
                let isOn = hex.caseInsensitiveCompare(selection) == .orderedSame
                Button {
                    selection = hex
                } label: {
                    Circle()
                        .fill(NotchTint.parse(hex)?.color ?? .gray)
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .overlay(Circle().strokeBorder(.white.opacity(isOn ? 0.9 : 0), lineWidth: 2))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hex)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// Any colour: a hue slider over a rainbow, with the colour it makes beside it.
struct HueRow: View {
    @Binding var hex: String

    private var hue: Binding<Double> {
        Binding(
            get: { NotchTint.parse(hex).map(NotchTint.hue(of:)) ?? 0 },
            set: { hex = NotchTint.hex(NotchTint.colour(hue: $0)) }
        )
    }

    var body: some View {
        SettingsRow(title: "Custom") {
            HStack(spacing: Space.s) {
                HueSlider(hue: hue)
                Circle()
                    .fill(NotchTint.parse(hex)?.color ?? .gray)
                    .frame(width: 18, height: 18)
                    .frame(minWidth: 50, alignment: .trailing)
            }
        }
    }
}

/// A rainbow track with a knob. The system slider fills its left side with the accent
/// colour, which hid the rainbow.
private struct HueSlider: View {
    @Binding var hue: Double
    private let knob: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let travel = max(1, proxy.size.width - knob)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(
                        colors: stride(from: 0.0, through: 1.0, by: 1.0 / 12).map { NotchTint.colour(hue: $0).color },
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .frame(height: 6)
                Circle()
                    .fill(.white)
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                    .offset(x: hue * travel)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                hue = min(1, max(0, (drag.location.x - knob / 2) / travel))
            })
        }
        .frame(width: 160, height: 18)
        .accessibilityElement()
        .accessibilityLabel("Hue")
        .accessibilityValue("\(Int((hue * 360).rounded()))°")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1.0 / 36 : -1.0 / 36
            hue = min(1, max(0, hue + step))
        }
    }
}
