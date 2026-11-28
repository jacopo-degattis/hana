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
            title: "History",
            subtitle: "Conversations stay in a local file you can open or delete."
        ) {
            SettingsCard(
                title: "Retention",
                footnote: "API keys are never saved in history."
            ) {
                Toggle("Keep conversation history", isOn: $settings.history.keepHistory)

                SettingsRow(
                    title: "Number of conversations to keep",
                    subtitle: "Older conversations are removed beyond this limit.",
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
                title: "Storage",
                footnote: environment.history.lastError
            ) {
                PathRow(
                    title: "History file",
                    path: AppPaths.historyFile.path,
                    revealPath: AppPaths.historyFile
                )

                SettingsRow(title: "Saved entries", symbolName: "tray.full") {
                    Text("\(environment.history.entries.count)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            SettingsCard(title: "Export your data") {
                HStack(spacing: 10) {
                    Button("Export…") { exportHistory() }
                    Button("Import…") { importHistory() }
                    Spacer()
                    Button("Delete all", role: .destructive) { confirmClear() }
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
        panel.title = "Export Hana history"
        panel.nameFieldStringValue = "hana-storico.json"
        panel.allowedContentTypes = [.json]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try environment.history.export(to: url)
            message = "History exported."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importHistory() {
        let panel = NSOpenPanel()
        panel.title = "Import Hana history"
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try environment.history.importHistory(from: url)
            message = "History imported; existing entries were preserved."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = "Delete all history?"
        alert.informativeText = "Saved conversations will be deleted from disk. This cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        environment.history.deleteAll()
        message = "History deleted."
    }
}
