import Foundation
import Speech

/// Si occupa dei modelli di dettatura locali: quali lingue ci sono, quali sono
/// gia' scaricate, e come scaricarle.
///
/// I modelli non sono dentro macOS: il sistema li scarica su richiesta. Per
/// questo Hana deve saper dire "manca il modello italiano" invece di limitarsi a
/// non trascrivere.
actor SpeechModelManager {

    enum ModelError: LocalizedError {
        case unavailable
        case localeNotSupported(Locale)
        case downloadFailed(String)

        var errorDescription: String? {
            switch self {
            case .unavailable:
                "Il modello di dettatura non è disponibile su questo Mac."
            case .localeNotSupported(let locale):
                "Non c'è un modello per \(locale.identifier)."
            case .downloadFailed(let reason):
                "Il download del modello è fallito: \(reason)"
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .unavailable:
                "Serve macOS 26 o successivo con la dettatura attiva."
            case .localeNotSupported:
                "Scegli un'altra lingua nella scheda Trascrizione."
            case .downloadFailed:
                "Controlla la connessione e riprova: il modello si scarica una volta sola."
            }
        }
    }

    /// `true` se il framework puo' trascrivere su questa macchina.
    nonisolated var isAvailable: Bool {
        SpeechTranscriber.isAvailable
    }

    /// Le lingue che il modello sa trascrivere.
    func supportedLocales() async -> [Locale] {
        await SpeechTranscriber.supportedLocales
    }

    /// Le lingue il cui modello e' gia' sul disco.
    func installedLocales() async -> [Locale] {
        await SpeechTranscriber.installedLocales
    }

    /// La lingua supportata piu' vicina a quella chiesta.
    func supportedLocale(equivalentTo locale: Locale) async -> Locale? {
        await SpeechTranscriber.supportedLocale(equivalentTo: locale)
    }

    /// La prima lingua di questa lista che il modello sa trascrivere.
    ///
    /// Serve a scegliere un valore di partenza sensato: si guardano le lingue
    /// preferite dal sistema nell'ordine in cui l'utente le ha messe.
    func bestSupportedLocale(for preferred: [String]) async -> Locale? {
        let supported = await SpeechTranscriber.supportedLocales
        let identifiers = Set(supported.map(\.identifier))

        for candidate in preferred {
            let locale = Locale(identifier: candidate)
            if identifiers.contains(locale.identifier) { return locale }
            // La corrispondenza esatta puo' fallire per una variante regionale:
            // si riprova con la sola lingua.
            if let language = locale.language.languageCode?.identifier {
                if let match = supported.first(where: { $0.language.languageCode?.identifier == language }) {
                    return match
                }
            }
        }
        return nil
    }

    /// Tutte le lingue supportate, ordinate per nome, con l'italiano in testa se c'e'.
    func localesSortedForDisplay() async -> [Locale] {
        await SpeechTranscriber.supportedLocales.sorted {
            ($0.localizedString(forIdentifier: $0.identifier) ?? $0.identifier)
                < ($1.localizedString(forIdentifier: $1.identifier) ?? $1.identifier)
        }
    }

    /// Lo stato di un modello locale, in una forma che si puo' passare fra attori.
    ///
    /// `AssetInventory.Status` non e' `Sendable`: tradurlo qui evita di doverlo
    /// leggere per forza dentro l'attore.
    enum ModelStatus: Sendable, Equatable {
        case unsupported
        case downloading
        case supported
        case installed
        case unknown

        var isInstalled: Bool { self == .installed }

        init(_ status: AssetInventory.Status) {
            switch status {
            case .installed: self = .installed
            case .supported: self = .supported
            case .downloading: self = .downloading
            case .unsupported: self = .unsupported
            @unknown default: self = .unknown
            }
        }
    }

    /// Lo stato del modello per una lingua.
    func status(for locale: Locale) async -> ModelStatus {
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        return ModelStatus(await AssetInventory.status(forModules: [transcriber]))
    }

    /// Tiene riservata una lingua.
    ///
    /// macOS riserva un numero limitato di modelli per volta: riservare quello
    /// che si usa evita che venga sfrattato quando un'altra app ne chiede un altro.
    func reserve(locale: Locale) {
        Task {
            do {
                _ = try await AssetInventory.reserve(locale: locale)
            } catch {
                Log.speech.debug("Riserva della lingua non riuscita: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func release(locale: Locale) async {
        _ = await AssetInventory.release(reservedLocale: locale)
    }

    /// Scarica il modello se non c'e' gia'.
    ///
    /// `onProgress` viene chiamata con un valore da 0 a 1 mentre il download
    /// procede: e' l'unico modo per non lasciare l'utente davanti a un'attesa muta.
    func ensureInstalled(
        locale: Locale,
        onProgress: @MainActor @escaping (Double) -> Void
    ) async throws {
        guard SpeechTranscriber.isAvailable else { throw ModelError.unavailable }

        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        let status = await AssetInventory.status(forModules: [transcriber])

        switch status {
        case .installed:
            await onProgress(1)
            return
        case .unsupported:
            throw ModelError.localeNotSupported(locale)
        case .downloading:
            Log.speech.info("Il modello per \(locale.identifier, privacy: .public) è già in download")
        case .supported:
            break
        @unknown default:
            break
        }

        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
            // Nessuna richiesta significa che non c'e' niente da scaricare.
            await onProgress(1)
            return
        }

        // `Progress` non e' `Sendable`: si tiene qui e si legge da un task
        // separato, pubblicando solo il numero.
        let progress = request.progress
        let watcher = Task { @MainActor in
            while !Task.isCancelled {
                onProgress(progress.fractionCompleted)
                try? await Task.sleep(for: .milliseconds(200))
            }
        }

        do {
            try await request.downloadAndInstall()
        } catch {
            watcher.cancel()
            throw ModelError.downloadFailed(error.localizedDescription)
        }

        watcher.cancel()
        await onProgress(1)
        Log.speech.info("Modello per \(locale.identifier, privacy: .public) installato")
    }

    /// Libera la memoria tenuta dai modelli.
    ///
    /// Si chiama quando Hana resta inattiva a lungo: il modello occupa centinaia
    /// di megabyte, e tenerli fermi per giorni non ha senso.
    func releaseRetention() async {
        await SpeechModels.endRetention()
        Log.speech.debug("Memoria dei modelli rilasciata")
    }
}
