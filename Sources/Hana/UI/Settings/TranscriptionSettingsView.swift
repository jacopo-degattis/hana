import SwiftUI

/// La lingua della trascrizione e il modello locale che la serve.
struct TranscriptionSettingsView: View {

    private let environment = AppEnvironment.shared

    @State private var locales: [Locale] = []
    @State private var status: SpeechModelManager.ModelStatus?
    @State private var isDownloading = false
    @State private var downloadProgress: Double = 0
    @State private var message: String?
    @State private var errorMessage: String?

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Trascrizione",
            subtitle: "La voce diventa testo sul tuo Mac. L'audio non esce da qui."
        ) {
            SettingsCard(
                title: "Lingua",
                footnote: "Il modello di dettatura è diviso per lingua e va scaricato una volta sola. In modalità automatica Hana usa la prima lingua di sistema che il modello conosce."
            ) {
                SettingsRow(title: "Lingua di trascrizione", symbolName: "globe") {
                    Picker("", selection: languageBinding) {
                        Text("Automatica").tag(String?.none)
                        Divider()
                        ForEach(locales, id: \.identifier) { locale in
                            Text(displayName(for: locale)).tag(String?.some(locale.identifier))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }

                modelStatusRow
            }

            SettingsCard(
                title: "Durante l'ascolto",
                footnote: "La trascrizione provvisoria è quella che il modello sta ancora valutando: si vede in grigio e può cambiare fino all'ultimo momento."
            ) {
                Toggle("Mostra la trascrizione mentre parlo", isOn: $settings.transcription.showPartialTranscript)
                Toggle("Libera la memoria del modello quando Hana resta inattiva", isOn: $settings.transcription.releaseModelWhenIdle)
            }

            if let message {
                InlineNotice(symbolName: "checkmark.circle", tint: Theme.Status.success, message: message)
            }
            if let errorMessage {
                InlineNotice(symbolName: "xmark.octagon", tint: Theme.Status.danger, message: errorMessage)
            }
        }
        .task {
            await loadLocales()
            await refreshStatus()
        }
    }

    // MARK: - Riga dello stato del modello

    @ViewBuilder
    private var modelStatusRow: some View {
        SettingsRow(
            title: "Modello locale",
            subtitle: statusDescription,
            symbolName: "internaldrive"
        ) {
            if isDownloading {
                ProgressView(value: downloadProgress)
                    .progressViewStyle(.linear)
                    .frame(width: 140)
            } else if status == .installed {
                Label("Pronto", systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(Theme.Status.success)
            } else {
                Button("Scarica") {
                    Task { await download() }
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var statusDescription: String {
        if isDownloading {
            return String(format: "Download in corso: %.0f%%", downloadProgress * 100)
        }
        switch status {
        case .installed: return "Già scaricato su questo Mac."
        case .supported: return "Disponibile, ma non ancora scaricato."
        case .downloading: return "Download già in corso."
        case .unsupported: return "Questa lingua non è supportata."
        case .unknown, nil: return "Stato sconosciuto."
        }
    }

    // MARK: - Legami

    private var languageBinding: Binding<String?> {
        Binding(
            get: { environment.settings.transcription.localeIdentifier },
            set: { newValue in
                environment.settings.transcription.localeIdentifier = newValue
                Task { await refreshStatus() }
            }
        )
    }

    /// La lingua di cui si sta parlando: quella scelta, o quella che Hana
    /// sceglierebbe da sola.
    private var effectiveLocale: Locale {
        if let identifier = environment.settings.transcription.localeIdentifier {
            return Locale(identifier: identifier)
        }
        return Locale.current
    }

    private func displayName(for locale: Locale) -> String {
        let name = locale.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    // MARK: - Azioni

    private func loadLocales() async {
        let manager = SpeechModelManager()
        let supported = await manager.localesSortedForDisplay()
        locales = supported

        // Alla prima apertura si sceglie una lingua invece di lasciare
        // "Automatica": con l'automatico un Mac in inglese usato da chi parla
        // italiano trascriverebbe in inglese, e sembrerebbe un guasto.
        if environment.settings.transcription.localeIdentifier == nil,
           let best = await manager.bestSupportedLocale(for: Locale.preferredLanguages) {
            environment.settings.transcription.localeIdentifier = best.identifier
        }
    }

    private func refreshStatus() async {
        let manager = SpeechModelManager()
        status = await manager.status(for: effectiveLocale)
    }

    private func download() async {
        message = nil
        errorMessage = nil
        isDownloading = true
        downloadProgress = 0

        let locale = effectiveLocale
        do {
            try await SpeechModelManager().ensureInstalled(locale: locale) { progress in
                downloadProgress = progress
            }
            message = "Modello per \(displayName(for: locale)) pronto."
        } catch {
            errorMessage = error.localizedDescription
        }

        isDownloading = false
        await refreshStatus()
    }
}
