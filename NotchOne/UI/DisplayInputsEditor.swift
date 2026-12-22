import SwiftUI

/// The Displays tab's own settings, kept small: name each input, mark the one this Mac is
/// on, hide the ones you don't use. Shortcuts and the rest stay in Settings → Displays.
struct DisplayInputsEditor: View {
    let model: NotchViewModel
    let controller: DisplayController

    var body: some View {
        let monitors = controller.displays.filter { $0.isConnected && $0.hasDDC }
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                Text("Inputs").font(Typo.text(13, weight: .semibold))
                Spacer()
                PillButton(title: "More settings…") { model.openSettings(.displays) }
                PillButton(title: "Done", symbol: "checkmark") {
                    withAnimation(Motion.quick) { model.isEditingDisplays = false }
                }
            }
            if monitors.isEmpty {
                Text("Inputs can be named on a monitor that answers DDC.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.dim)
            } else {
                HStack(alignment: .top, spacing: Space.l) {
                    ForEach(Array(monitors.enumerated()), id: \.element.id) { index, display in
                        if index > 0 {
                            Rectangle().fill(.white.opacity(0.12)).frame(width: 0.5)
                        }
                        InputsColumn(display: display, controller: controller)
                    }
                }
            }
            Spacer(minLength: 0)
            Label("Mark the input this Mac is on; the others get a button on the tab.", systemImage: "laptopcomputer")
                .font(Typo.micro)
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// One monitor: a row per input with its name, the Mac mark and the hide switch.
private struct InputsColumn: View {
    let display: ManagedDisplay
    let controller: DisplayController
    /// Names being typed, saved on Return or when the editor closes.
    @State private var drafts: [UInt8: String] = [:]

    var body: some View {
        let ports = controller.allInputPorts(of: display)
        VStack(alignment: .leading, spacing: Space.xs + 2) {
            Text(display.name)
                .font(Typo.captionStrong)
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: Space.xs + 2) {
                    ForEach(ports) { port in row(port) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onDisappear { ports.forEach(save) }
    }

    private func row(_ port: InputPort) -> some View {
        let hidden = controller.isHidden(port, of: display)
        let isMac = controller.macInput(of: display) == port.code
        return HStack(spacing: Space.s) {
            Text(InputPortLabel.code(port.code))
                .font(Typo.micro)
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
                .frame(width: 86, alignment: .leading)
            TextField(text: draft(for: port), prompt: Text("Name")) { Text("Name") }
                .textFieldStyle(.plain)
                .font(Typo.body)
                .padding(.horizontal, Space.s)
                .frame(height: 24)
                .background(Palette.control, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .frame(maxWidth: 240)
                .onSubmit { save(port) }
            Button {
                controller.setMacInput(port.code, of: display)
            } label: {
                Image(systemName: "laptopcomputer")
                    .font(Typo.text(11, weight: .semibold))
                    .foregroundStyle(isMac ? AnyShapeStyle(.blue) : AnyShapeStyle(Palette.faint))
                    .frame(width: 24, height: 24)
                    .background(isMac ? Color.blue.opacity(0.18) : .clear, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "This Mac is on this input"))
            .accessibilityLabel(Text("This Mac is on this input"))
            .accessibilityAddTraits(isMac ? .isSelected : [])
            Button {
                controller.setHidden(!hidden, port: port, of: display)
            } label: {
                Image(systemName: hidden ? "eye.slash" : "eye")
                    .font(Typo.text(11, weight: .semibold))
                    .foregroundStyle(hidden ? Palette.faint : Palette.dim)
                    .frame(width: 22, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(hidden ? String(localized: "Show this input") : String(localized: "Hide this input"))
        }
        .opacity(hidden ? 0.5 : 1)
    }

    /// Only the name you gave it; empty shows the input's own label instead.
    private func savedName(_ port: InputPort) -> String {
        controller.store.portNames(display.uuid)[String(port.code)] ?? ""
    }

    private func draft(for port: InputPort) -> Binding<String> {
        Binding(get: { drafts[port.code] ?? savedName(port) }, set: { drafts[port.code] = $0 })
    }

    private func save(_ port: InputPort) {
        guard let name = drafts[port.code] else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        drafts[port.code] = nil
        guard trimmed != savedName(port) else { return }
        controller.store.setPortName(trimmed, code: port.code, uuid: display.uuid)
        controller.portsChanged()
    }
}
