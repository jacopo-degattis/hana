import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Cosa finisce nello storico e per quanto tempo.
struct HistorySettingsView: View {

    private let environment = AppEnvironment.shared

    @State private var message: String?
    @State private var errorMessage: String?

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Storico",
            subtitle: "Le conversazioni restano sul tuo Mac, in un file che puoi aprire e cancellare quando vuoi."
        ) {
            SettingsCard(
                title: "Conservazione",
                footnote: "Nello storico non finiscono mai le chiavi API."
            ) {
                Toggle("Tieni traccia delle conversazioni", isOn: $settings.history.keepHistory)

                SettingsRow(
                    title: "Quante conservarne",
                    subtitle: "Oltre questo numero, le più vecchie vengono tolte.",
                    symbolName: "number"
                ) {
                    Stepper(value: $settings.history.limit, in: 10...5000, step: 10) {
                        Text("\(settings.history.limit)")
                            .monospacedDigit()
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                    .frame(width: 130)
                    .disabled(!settings.history.keepHistory)
                }
                .onChange(of: settings.history.limit) { _, _ in
                    environment.history.applyLimit()
                }
            }

            SettingsCard(
                title: "Dove sta",
                footnote: environment.history.lastError
            ) {
                PathRow(
                    title: "File dello storico",
                    path: AppPaths.historyFile.path,
                    revealPath: AppPaths.historyFile
                )

                SettingsRow(title: "Voci conservate", symbolName: "tray.full") {
                    Text("\(environment.history.entries.count)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            SettingsCard(title: "Porta via i tuoi dati") {
                HStack(spacing: 10) {
                    Button("Esporta…") { exportHistory() }
                    Button("Importa…") { importHistory() }
                    Spacer()
                    Button("Cancella tutto", role: .destructive) { confirmClear() }
                        .disabled(environment.history.entries.isEmpty)
                }
            }

            if let message {
                InlineNotice(symbolName: "checkmark.circle", tint: Theme.Status.success, message: message)
            }
            if let errorMessage {
                InlineNotice(symbolName: "xmark.octagon", tint: Theme.Status.danger, message: errorMessage)
            }
        }
    }

    // MARK: - Azioni

    private func exportHistory() {
        let panel = NSSavePanel()
        panel.title = "Esporta lo storico di Hana"
        panel.nameFieldStringValue = "hana-storico.json"
        panel.allowedContentTypes = [.json]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try environment.history.export(to: url)
            message = "Storico esportato."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importHistory() {
        let panel = NSOpenPanel()
        panel.title = "Importa nello storico di Hana"
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try environment.history.importHistory(from: url)
            message = "Storico importato: le voci già presenti sono state mantenute."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = "Cancellare tutto lo storico?"
        alert.informativeText = "Le conversazioni salvate verranno eliminate dal disco. Non si può annullare."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Cancella")
        alert.addButton(withTitle: "Annulla")

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        environment.history.deleteAll()
        message = "Storico cancellato."
    }
}
