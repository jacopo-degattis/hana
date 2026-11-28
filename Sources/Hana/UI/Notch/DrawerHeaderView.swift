import SwiftUI

/// La riga in cima alla tendina: cosa sta succedendo, con chi, e i comandi.
struct DrawerHeaderView: View {

    let session: SessionCoordinator
    let ui: NotchUIState
    let settings: AppSettings
    let actions: DrawerActions

    @State private var didCopy = false
    @State private var copyTask: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 8) {
            glyph
                .frame(width: 14, height: 14)

            Text(statusText)
                .font(Theme.Font.overlayTitle())
                .foregroundStyle(Theme.Notch.textPrimary)
                .lineLimit(1)

            if ui.isExpanded, !session.providerName.isEmpty, showsProviderBadge {
                Text("\(session.providerName) · \(session.modelName)")
                    .font(Theme.Font.overlayCaption(10))
                    .foregroundStyle(Theme.Notch.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(Theme.Notch.surface.opacity(0.8))
                    )
            }

            Spacer(minLength: 4)

            controls
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(height: 40)
    }

    // MARK: - Simbolo di stato

    @ViewBuilder
    private var glyph: some View {
        switch session.phase {
        case .idle:
            Image(systemName: "waveform")
                .foregroundStyle(Theme.Notch.textTertiary)
        case .preparing:
            Image(systemName: "hourglass")
                .foregroundStyle(Theme.Notch.textSecondary)
        case .listening:
            Image(systemName: "mic.fill")
                .foregroundStyle(Theme.Status.recording)
        case .finalizing:
            Image(systemName: "waveform")
                .foregroundStyle(Theme.Status.processing)
        case .thinking, .streaming:
            Image(systemName: "ellipsis")
                .foregroundStyle(Theme.Status.processing)
        case .searching:
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Status.processing)
        case .answered:
            Image(systemName: "checkmark")
                .foregroundStyle(Theme.Status.success)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.Status.warning)
        }
    }

    // MARK: - Testo di stato

    private var statusText: String {
        switch session.phase {
        case .idle:
            "Pronta"
        case .preparing(let reason):
            reason.message
        case .listening:
            "Ti ascolto"
        case .finalizing:
            "Un attimo…"
        case .thinking:
            "Sto pensando…"
        case .searching(_, let query):
            "Cerco «\(query)»"
        case .streaming:
            "Sto scrivendo…"
        case .answered:
            ui.isExpanded ? "Risposta" : "Risposta pronta"
        case .failed(let failure):
            failure.title
        }
    }

    private var showsProviderBadge: Bool {
        switch session.phase {
        case .thinking, .streaming, .answered, .failed: true
        default: false
        }
    }

    // MARK: - Comandi

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 2) {
            if session.hasAnswer {
                HeaderButton(
                    symbolName: didCopy ? "checkmark" : "doc.on.doc",
                    tint: didCopy ? Theme.Status.success : nil,
                    help: "Copia la risposta"
                ) {
                    copyAnswer()
                }
            }

            if ui.isExpanded, !session.activeTranscript.isEmpty {
                HeaderButton(symbolName: "arrow.clockwise", help: "Rigenera la risposta") {
                    actions.regenerate()
                }
            }

            HeaderButton(
                symbolName: ui.isExpanded ? "chevron.up" : "chevron.down",
                help: ui.isExpanded ? "Riduci" : "Apri per leggere tutto"
            ) {
                ui.isExpanded ? actions.collapse() : actions.expand()
            }

            HeaderButton(
                symbolName: session.phase.isBusy ? "stop.fill" : "xmark",
                help: session.phase.isBusy ? "Interrompi la richiesta" : "Scarta"
            ) {
                actions.dismiss()
            }
        }
    }

    private func copyAnswer() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(session.answer, forType: .string)
        actions.copyAnswer()

        didCopy = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            didCopy = false
        }
    }
}

/// Un pulsante tondo e discreto, delle dimensioni giuste per la tendina.
struct HeaderButton: View {

    let symbolName: String
    var tint: Color?
    var help: String?
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tint ?? (isHovering ? Theme.Notch.textPrimary : Theme.Notch.textSecondary))
                .frame(width: 26, height: 26)
                .background(
                    Circle().fill(isHovering ? Theme.Notch.surfaceElevated : .clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help ?? "")
        .onHover { hovering in
            withAnimation(Motion.hover) { isHovering = hovering }
        }
    }
}
