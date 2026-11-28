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
            title: "Transcription",
            subtitle: "Speech is transcribed on your Mac; audio stays on your device."
        ) {
            SettingsCard(
                title: "Language",
                footnote: "Each dictation language needs a one-time model download. Automatic mode uses the first supported system language."
            ) {
                SettingsRow(title: "Transcription language", symbolName: "globe") {
                    Picker("", selection: languageBinding) {
                        Text("Automatic").tag(String?.none)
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
                title: "While listening",
                footnote: "Partial transcription appears in gray and may change until finalized."
            ) {
                Toggle("Show transcription while speaking", isOn: $settings.transcription.showPartialTranscript)
                Toggle("Release model memory while Hana is idle", isOn: $settings.transcription.releaseModelWhenIdle)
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
            title: "Local model",
            subtitle: statusDescription,
            symbolName: "internaldrive"
        ) {
            if isDownloading {
                ProgressView(value: downloadProgress)
                    .progressViewStyle(.linear)
                    .frame(width: 140)
            } else if status == .installed {
                Label("Ready", systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(Theme.Status.success)
            } else {
                Button("Download") {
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
        case .installed: return "Already downloaded on this Mac."
        case .supported: return "Available, but not downloaded yet."
        case .downloading: return "Download already in progress."
        case .unsupported: return "This language is not supported."
        case .unknown, nil: return "Unknown status."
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
            message = "Model for \(displayName(for: locale)) is ready."
        } catch {
            errorMessage = error.localizedDescription
        }

        isDownloading = false
        await refreshStatus()
    }
}
