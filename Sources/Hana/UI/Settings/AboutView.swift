import AppKit
import SwiftUI

/// Chi e' Hana, che versione e' e dove stanno i suoi dati.
struct AboutView: View {

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        SettingsPane(
            title: "Informazioni",
            subtitle: "Hana ascolta, trascrive sul Mac e chiede la risposta al modello che scegli tu."
        ) {
            SettingsCard {
                HStack(spacing: 14) {
                    Image(nsImage: HanaMark.coloredImage(size: 48, color: .controlAccentColor))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hana")
                            .font(Theme.Font.settingsTitle(18))
                        Text("Versione \(version)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SettingsCard(title: "Dove stanno i tuoi dati") {
                PathRow(
                    title: "Impostazioni e storico",
                    path: AppPaths.supportDirectory.path,
                    revealPath: AppPaths.supportDirectory
                )
                SettingsRow(
                    title: "Chiavi API",
                    subtitle: "Nel Portachiavi di macOS, mai su disco in chiaro.",
                    symbolName: "key"
                ) {
                    EmptyView()
                }
            }

            SettingsCard(
                title: "Come funziona",
                footnote: "L'unica cosa che esce dal Mac è la richiesta che invii al provider che hai scelto."
            ) {
                Text("""
                La voce viene trascritta con il modello di dettatura di Apple, in locale. \
                Il testo che ne risulta viene inviato all'endpoint compatibile OpenAI che \
                hai configurato, e la risposta arriva in streaming nella tendina del notch.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            SettingsCard(title: "Diagnostica") {
                SettingsRow(
                    title: "Log",
                    subtitle: "Per seguirli dal Terminale.",
                    symbolName: "doc.text.magnifyingglass"
                ) {
                    Button("Copia comando") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(AppPaths.logHint, forType: .string)
                    }
                    .controlSize(.small)
                }
                Text(AppPaths.logHint)
                    .font(Theme.Font.code(11))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }
}

/// Una riga che mostra un percorso e lo apre nel Finder.
struct PathRow: View {

    let title: String
    let path: String
    let revealPath: URL

    var body: some View {
        SettingsRow(title: title, subtitle: path, symbolName: "folder") {
            Button("Mostra nel Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([revealPath])
            }
            .controlSize(.small)
        }
    }
}
