import ApplicationServices
import SwiftUI

/// Displays tab: brightness and volume of each external monitor (DDC/CI, or
/// dimming the picture when the connection has no DDC), and their settings in place.
struct DisplaysPanel: View {
    let model: NotchViewModel
    private let controller = DisplayController.shared
    @State private var trusted = DisplayControl.keysAllowed
    @AppStorage(DisplayControl.enabledKey) private var enabled = false

    var body: some View {
        Group {
            if !enabled {
                off
            } else if model.isEditingDisplays {
                DisplayInputsEditor(model: model, controller: controller)
            } else {
                monitors
            }
        }
        .onAppear {
            if enabled { controller.start() }
            trusted = DisplayControl.keysAllowed
        }
    }

    /// Shown while a monitor is plugged in but control is off: it starts only on a press.
    private var off: some View {
        CardMessage(
            symbol: "display.2",
            tint: .mint,
            title: "Control your monitors from the notch",
            detail: "Brightness, volume and inputs over the monitor's own cable (DDC/CI). Off until you turn it on."
        ) {
            PillButton(title: "Turn on", symbol: "power", tint: .mint) {
                withAnimation(Motion.quick) { DisplayControl.setEnabled(true) }
            }
        }
    }

    private var monitors: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if controller.displays.isEmpty {
                CardMessage(symbol: "display.trianglebadge.exclamationmark", tint: .mint, title: "No external displays")
            } else {
                // One column per monitor, a hairline between them, no boxes (Ada).
                HStack(alignment: .top, spacing: Space.l) {
                    ForEach(Array(controller.displays.enumerated()), id: \.element.id) { index, display in
                        if index > 0 {
                            Rectangle().fill(.white.opacity(0.12)).frame(width: 0.5)
                        }
                        DisplayColumn(display: display, controller: controller)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            HStack(spacing: Space.s) {
                if let notice = controller.notice {
                    Label(notice, systemImage: "exclamationmark.triangle")
                        .font(Typo.micro)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                } else if !trusted {
                    KeysHint()
                }
                Spacer(minLength: 0)
                IconButton(symbol: "slider.horizontal.3", size: 12, frame: 24, label: "Edit inputs") {
                    withAnimation(Motion.quick) { model.isEditingDisplays = true }
                }
                .foregroundStyle(Palette.dim)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct DisplayColumn: View {
    let display: ManagedDisplay
    let controller: DisplayController
    @AppStorage(DisplayControl.disconnectConfirmedKey) private var disconnectConfirmed = false
    /// The first Disconnect only explains itself; a second press within a few seconds does it.
    @State private var confirmingDisconnect = false

    var body: some View {
        Group {
            if display.isConnected { connected } else { disconnected }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var connected: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.xs + 2) {
                Text(display.name)
                    .font(Typo.text(13, weight: .semibold))
                    .lineLimit(1)
                if display.probing {
                    ProgressView().controlSize(.mini)
                } else if !display.hasDDC || display.brightnessLocked {
                    Chip(text: String(localized: "Software"), isQuiet: true).help(softwareHelp)
                }
                Spacer(minLength: Space.xs)
                if display.hasDDC { inputMenu }
            }
            slider(.brightness, symbol: LevelSymbols.brightness(level: display.levels[.brightness] ?? 1))
            slider(.volume, symbol: LevelSymbols.volume(level: display.levels[.volume] ?? 0, muted: display.isMuted))
            if !display.hasDDC {
                Text("Sound and inputs need DDC, which this connection doesn't pass.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: Space.m) {
                if display.hasDDC {
                    // One button per machine on the other inputs (a PC, a console…).
                    ForEach(controller.otherInputs(of: display)) { port in
                        RoundAction(symbol: InputPortLabel.symbol(for: port.name), title: port.name, tint: .blue, isOn: true) {
                            Task { await controller.switchAway(to: port.code, on: display.id) }
                        }
                    }
                }
                if display.levels[.volume] != nil {
                    RoundAction(
                        symbol: display.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        title: display.isMuted ? String(localized: "Unmute") : String(localized: "Mute"),
                        tint: .orange, isOn: display.isMuted
                    ) { _ = controller.toggleMute(on: display.id) }
                }
                if SystemFeatures.shared.has(.displayConnection) {
                    RoundAction(
                        symbol: confirmingDisconnect ? "checkmark" : "eject.fill",
                        title: confirmingDisconnect ? String(localized: "Confirm") : String(localized: "Disconnect"),
                        tint: .orange, isOn: confirmingDisconnect
                    ) { disconnect() }
                }
            }
        }
    }

    private func disconnect() {
        guard disconnectConfirmed || confirmingDisconnect else {
            withAnimation(Motion.quick) { confirmingDisconnect = true }
            controller.tell(String(localized: "Its windows move to your other displays; NotchOne brings it back when you quit. Press again to disconnect."))
            Task {
                try? await Task.sleep(for: .seconds(5))
                withAnimation(Motion.quick) { confirmingDisconnect = false }
            }
            return
        }
        confirmingDisconnect = false
        disconnectConfirmed = true
        controller.disconnect(display.id)
    }

    /// Out of the layout: greyed, with the way back.
    private var disconnected: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(display.name)
                .font(Typo.text(13, weight: .semibold))
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
            Text(display.isOnConsole ? "On another input, let go by this Mac" : "Disconnected")
                .font(Typo.caption)
                .foregroundStyle(Palette.dim)
            Spacer(minLength: 0)
            if display.isOnConsole {
                let mac = controller.inputPorts(of: display).first { $0.code == controller.macInput(of: display) }?.name ?? "Mac"
                RoundAction(symbol: "laptopcomputer", title: String(localized: "Back to \(mac)"), tint: .blue, isOn: true) {
                    Task { await controller.returnToMac(display.uuid) }
                }
            } else {
                RoundAction(symbol: "display", title: String(localized: "Connect"), tint: .mint, isOn: true) {
                    controller.reconnect(display.uuid)
                }
            }
        }
    }

    private var softwareHelp: String {
        display.brightnessLocked
            ? String(localized: "Brightness is locked on the monitor (HDR or a picture mode), so it dims the picture instead.")
            : String(localized: "No DDC on this connection: brightness dims the picture instead.")
    }

    private var inputMenu: some View {
        let ports = controller.inputPorts(of: display)
        let current = ports.first { $0.code == display.input }
        return Menu {
            ForEach(ports) { port in
                Button {
                    Task { await controller.switchInput(port.code, on: display.id) }
                } label: {
                    if port.code == display.input {
                        Label(port.name, systemImage: "checkmark")
                    } else {
                        Text(port.name)
                    }
                }
            }
        } label: {
            Chip(text: current?.name ?? String(localized: "Input"), symbol: "rectangle.on.rectangle")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(String(localized: "Input"))
    }

    @ViewBuilder
    private func slider(_ feature: DisplayFeature, symbol: String) -> some View {
        if let level = display.levels[feature] {
            FatSlider(level: level, symbol: symbol, label: label(feature)) {
                controller.set(feature, to: $0, on: display.id)
            }
        }
    }

    private func label(_ feature: DisplayFeature) -> LocalizedStringKey {
        switch feature {
        case .brightness: "Brightness"
        case .volume: "Volume"
        }
    }
}

/// Small capsule label: the current input, or "Software".
private struct Chip: View {
    let text: String
    var symbol: String?
    var isQuiet = false

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(Typo.text(9, weight: .semibold)) }
            Text(text).lineLimit(1)
        }
        .font(Typo.text(11, weight: .medium))
        .foregroundStyle(isQuiet ? Palette.dim : .white)
        .padding(.horizontal, Space.s)
        .frame(height: 20)
        .background(.white.opacity(0.13), in: Capsule())
    }
}

/// Control Center style round button with its name under it.
private struct RoundAction: View {
    let symbol: String
    let title: String
    var tint: Color = .white
    var isOn = false
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(Typo.text(13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(
                        isOn ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.white.opacity(isHovering ? 0.22 : 0.14)),
                        in: Circle()
                    )
                    .scaleEffect(isHovering ? 1.06 : 1)
                Text(title)
                    .font(Typo.text(10, weight: .medium))
                    .foregroundStyle(Palette.dim)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(Motion.hover) { isHovering = hovering } }
        .accessibilityLabel(title)
    }
}

/// A thick Control Center style slider: the fill is the level, the symbol sits inside.
struct FatSlider: View {
    let level: Float
    let symbol: String
    let label: LocalizedStringKey
    var height: CGFloat = 26
    let onChange: (Float) -> Void

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let fill = width * CGFloat(min(1, max(0, level)))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14))
                Capsule()
                    .fill(.white)
                    .frame(width: max(height, fill))
                    .animation(.easeOut(duration: 0.08), value: level)
                Image(systemName: symbol)
                    .font(Typo.text(12, weight: .semibold))
                    // Dark on the white fill, light on the empty track.
                    .foregroundStyle(fill > 30 ? Color.black.opacity(0.75) : .white)
                    .contentTransition(.symbolEffect(.replace))
                    .padding(.leading, 8)
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    onChange(Float(min(1, max(0, value.location.x / width))))
                }
            )
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text("\(Int((level * 100).rounded()))%"))
        .accessibilityAdjustableAction { direction in
            onChange(LevelMath.step(level, up: direction == .increment, fine: false))
        }
    }
}

private struct KeysHint: View {
    private var text: Text {
        if let steps = AccessibilityAccess.steps(for: .current) {
            return Text("Brightness and volume keys") + Text(verbatim: ": ") + Text(steps)
        }
        return Text("Allow NotchOne in Privacy & Security → Accessibility for the brightness and volume keys")
    }

    var body: some View {
        Button {
            AccessibilityAccess.openList()
        } label: {
            Label { text } icon: { Image(systemName: "lock.shield") }
                .font(Typo.micro)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.orange)
    }
}
