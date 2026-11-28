import SwiftUI

/// Il piede della tendina aperta: il seguito della conversazione e i comandi.
///
/// Compare solo quando la tendina e' aperta: in peek sarebbe troppo, e il campo
/// di testo rubarebbe il fuoco a chi sta scrivendo altrove.
struct DrawerFooterView: View {

    let session: SessionCoordinator
    let ui: NotchUIState
    let actions: DrawerActions

    @State private var draft = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(spacing: 8) {
            followUpField
            commandRow
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Campo di follow-up

    private var followUpField: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.bubble")
                .font(.system(size: 11))
                .foregroundStyle(Theme.Notch.textTertiary)

            TextField("Chiedi un seguito…", text: $draft)
                .textFieldStyle(.plain)
                .font(Theme.Font.overlayBody())
                .foregroundStyle(Theme.Notch.textPrimary)
                .focused($isFieldFocused)
                .disabled(session.phase.isBusy)
                .onSubmit(send)

            if !draft.isEmpty {
                HeaderButton(symbolName: "arrow.up", help: "Invia il seguito") {
                    send()
                }
                .disabled(session.phase.isBusy)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: Theme.Metrics.controlCornerRadius, style: .continuous)
                .fill(Theme.Notch.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Metrics.controlCornerRadius, style: .continuous)
                .strokeBorder(
                    isFieldFocused ? Theme.Status.processing.opacity(0.6) : Theme.Notch.separator,
                    lineWidth: 1
                )
        )
        .onChange(of: isFieldFocused) { _, focused in
            ui.isComposing = focused
        }
    }

    // MARK: - Comandi

    private var commandRow: some View {
        HStack(spacing: 6) {
            FooterButton(symbolName: "mic", title: "Nuova", help: "Avvia una nuova richiesta a voce") {
                actions.newRequest()
            }
            .disabled(session.phase.isBusy)
            FooterButton(symbolName: "doc.on.doc", title: "Copia", help: "Copia la risposta") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(session.answer, forType: .string)
                actions.copyAnswer()
            }
            .disabled(session.answer.isEmpty)

            FooterButton(symbolName: "arrow.clockwise", title: "Rigenera", help: "Chiedi di nuovo la stessa cosa") {
                actions.regenerate()
            }
            .disabled(session.phase.isBusy || session.activeTranscript.isEmpty)

            Spacer(minLength: 0)

            FooterButton(symbolName: "clock.arrow.circlepath", title: "Storico", help: "Apri lo storico") {
                actions.openHistory()
            }
        }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !session.phase.isBusy else { return }
        draft = ""
        actions.submitFollowUp(text)
    }
}

/// Un comando compatto con etichetta, per la riga in fondo.
struct FooterButton: View {

    let symbolName: String
    let title: String
    var help: String?
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbolName)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(Theme.Font.overlayCaption(11))
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering && isEnabled ? Theme.Notch.surfaceElevated : Theme.Notch.surface.opacity(0.6))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help ?? "")
        .onHover { hovering in
            withAnimation(Motion.hover) { isHovering = hovering }
        }
    }

    private var foreground: Color {
        guard isEnabled else { return Theme.Notch.textTertiary.opacity(0.5) }
        return isHovering ? Theme.Notch.textPrimary : Theme.Notch.textSecondary
    }
}
