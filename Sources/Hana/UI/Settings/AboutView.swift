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
            title: "About",
            subtitle: "Hana listens, transcribes on your Mac, and sends your request to the model you choose."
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

            SettingsCard(title: "Where your data is stored") {
                PathRow(
                    title: "Settings and history",
                    path: AppPaths.supportDirectory.path,
                    revealPath: AppPaths.supportDirectory
                )
                SettingsRow(
                    title: "API keys",
                    subtitle: "In the macOS Keychain, never in plain text on disk.",
                    symbolName: "key"
                ) {
                    EmptyView()
                }
            }

            SettingsCard(
                title: "How it works",
                footnote: "Only your request is sent to your chosen provider."
            ) {
                Text("""
                Speech is transcribed locally using Apple's dictation model. \
                The resulting text is sent to your configured OpenAI-compatible endpoint, \
                and the response streams into the panel below the notch.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            SettingsCard(title: "Diagnostics") {
                SettingsRow(
                    title: "Log",
                    subtitle: "View logs in Terminal.",
                    symbolName: "doc.text.magnifyingglass"
                ) {
                    Button("Copy command") {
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
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([revealPath])
            }
            .controlSize(.small)
        }
    }
}
