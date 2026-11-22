import AppKit
import SwiftUI

/// Un blocco di codice, con la lingua e il pulsante per copiarlo.
///
/// Il pulsante diventa una spunta per un attimo dopo la copia: e' il modo piu'
/// semplice per dire "fatto" senza spostare lo sguardo altrove.
struct CodeBlockView: View {

    let language: String?
    let code: String
    /// `true` mentre il blocco non e' ancora chiuso: la risposta sta arrivando.
    var isOpen: Bool = false
    var style: MarkdownStyle = .notch

    @State private var didCopy = false
    @State private var copyTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(style.secondaryColor.opacity(0.15))
            // Il codice va a capo invece di scorrere di lato: dentro una tendina
            // larga 520 punti, una riga che esce dallo schermo sarebbe codice
            // che non si vede, e non c'e' nulla che lo suggerisca.
            Text(code)
                .font(Theme.Font.code(11.5))
                .foregroundStyle(style.codeTextColor)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(style.codeBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(style.secondaryColor.opacity(0.18), lineWidth: 1)
        )
        .onDisappear {
            copyTask?.cancel()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(language?.capitalized ?? "Codice")
                .font(Theme.Font.overlayCaption(10.5))
                .foregroundStyle(style.secondaryColor)

            if isOpen {
                // Un puntino che pulsa: il codice sta ancora arrivando.
                Circle()
                    .fill(style.accentColor)
                    .frame(width: 5, height: 5)
                    .opacity(0.7)
            }

            Spacer(minLength: 8)

            Button {
                copy()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                    Text(didCopy ? "Copiato" : "Copia")
                }
                .font(Theme.Font.overlayCaption(10.5))
                .foregroundStyle(didCopy ? Theme.Status.success : style.secondaryColor)
            }
            .buttonStyle(.plain)
            .help("Copia il blocco di codice")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)

        didCopy = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            didCopy = false
        }
    }
}
