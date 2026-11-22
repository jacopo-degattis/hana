import AppKit
import SwiftUI

/// Il campo con cui si registra una scorciatoia.
///
/// Non si scrive la combinazione: si preme. Il campo cattura il prossimo tasto
/// con i suoi modificatori e lo mostra con i simboli di macOS, cosi' si vede
/// subito cosa si e' scelto.
struct KeyComboRecorderView: View {

    @Binding var combo: KeyCombo
    var onChange: (KeyCombo) -> Void = { _ in }

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var warning: String?
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 8) {
                if let warning {
                    Text(warning)
                        .font(.caption)
                        .foregroundStyle(Theme.Status.warning)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                }

                Button(action: toggleRecording) {
                    Text(label)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(minWidth: 92)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isRecording ? Color.accentColor.opacity(0.18) : Color.primary.opacity(isHovering ? 0.10 : 0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(isRecording ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(Motion.hover) { isHovering = hovering }
                }
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private var label: String {
        if isRecording { return "Premi i tasti…" }
        return combo.displayString
    }

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        guard monitor == nil else { return }
        warning = nil
        isRecording = true

        // Un monitor locale basta: la finestra delle impostazioni ha il fuoco
        // mentre si registra, e un monitor globale richiederebbe permessi.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            let keyCode = event.keyCode
            let modifiers = event.modifierFlags
            let consumed = MainActor.assumeIsolated { () -> Bool in
                handle(keyCode: keyCode, modifiers: modifiers)
            }
            return consumed ? nil : event
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
    }

    private func handle(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        // Esc annulla: e' il modo naturale di dire "lasciamo perdere".
        if keyCode == 53 {
            stopRecording()
            return true
        }

        let combo = KeyCombo(
            keyCode: UInt32(keyCode),
            modifiers: HotKeyModifiers(eventFlags: modifiers)
        )

        guard combo.isValid else {
            warning = "Serve almeno un modificatore (⌃ ⌥ ⇧ ⌘), oppure un tasto funzione."
            return true
        }

        if combo.isReservedBySystem {
            warning = "Questa combinazione è già usata da macOS. Scegline un'altra."
            return true
        }

        warning = nil
        self.combo = combo
        onChange(combo)
        stopRecording()
        return true
    }
}

extension HotKeyModifiers {

    /// Converte i modificatori di AppKit in quelli che vuole Carbon.
    init(eventFlags: NSEvent.ModifierFlags) {
        var result: HotKeyModifiers = []
        if eventFlags.contains(.control) { result.insert(.control) }
        if eventFlags.contains(.option) { result.insert(.option) }
        if eventFlags.contains(.shift) { result.insert(.shift) }
        if eventFlags.contains(.command) { result.insert(.command) }
        self = result
    }
}
