import AVFoundation
import Foundation
import Speech

/// Cosa Hana si aspetta da un motore di trascrizione.
///
/// Esiste come protocollo per una ragione pratica: permette di provare il
/// coordinatore di sessione con un motore finto, che restituisce testo scritto a
/// mano invece di aspettare che qualcuno parli al microfono.
@MainActor
protocol TranscriptionService: AnyObject {

    /// Prepara il motore per una lingua e dice in che formato vuole l'audio.
    ///
    /// Il formato serve *prima* di accendere il microfono: chiederlo dopo
    /// significherebbe registrare nel formato sbagliato e convertire a posteriori.
    func prepare(locale: Locale) async throws -> AVAudioFormat?

    /// Consuma l'audio e produce gli aggiornamenti di trascrizione.
    func transcribe(_ audio: AsyncStream<AnalyzerInput>) -> AsyncThrowingStream<TranscriptEvent, Error>

    /// Chiude l'analisi. Sicura da chiamare quando non c'e' nulla in corso.
    func finish() async

    func reset()
}

/// La trascrizione di macOS, che gira interamente sul Mac.
///
/// Usa `SpeechAnalyzer` e `SpeechTranscriber`: nessun dato esce dalla macchina,
/// e non c'e' nessun modello da addestrare o da distribuire con l'app.
@MainActor
final class SpeechAnalyzerTranscriber: TranscriptionService {

    enum TranscriptionError: LocalizedError {
        case notPrepared
        case unavailable
        case localeNotSupported(Locale)
        case noAudioFormat

        var errorDescription: String? {
            switch self {
            case .notPrepared:
                "Il motore di trascrizione non è pronto."
            case .unavailable:
                "La dettatura non è disponibile su questo Mac."
            case .localeNotSupported(let locale):
                "Non c'è un modello per \(locale.identifier)."
            case .noAudioFormat:
                "Non riesco a preparare l'audio per la trascrizione."
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .unavailable:
                "Serve macOS 26 o successivo."
            case .localeNotSupported:
                "Scegli un'altra lingua nella scheda Trascrizione delle impostazioni."
            case .notPrepared, .noAudioFormat:
                "Riprova: se continua, cambia lingua di trascrizione nelle impostazioni."
            }
        }
    }

    private var analyzer: SpeechAnalyzer?
    private var transcriber: SpeechTranscriber?
    private var analysisTask: Task<Void, Never>?

    /// La lingua con cui e' stato preparato il motore.
    private(set) var locale: Locale?

    // MARK: - Preparazione

    func prepare(locale requested: Locale) async throws -> AVAudioFormat? {
        guard SpeechTranscriber.isAvailable else { throw TranscriptionError.unavailable }

        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: requested) else {
            throw TranscriptionError.localeNotSupported(requested)
        }

        reset()

        let transcriber = SpeechTranscriber(locale: supported, preset: .progressiveTranscription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])

        let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        try await analyzer.prepareToAnalyze(in: format)

        self.transcriber = transcriber
        self.analyzer = analyzer
        self.locale = supported

        Log.speech.info("Motore di trascrizione pronto per \(supported.identifier, privacy: .public)")
        return format
    }

    // MARK: - Trascrizione

    func transcribe(_ audio: AsyncStream<AnalyzerInput>) -> AsyncThrowingStream<TranscriptEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor [weak self] in
                guard let self, let analyzer = self.analyzer, let transcriber = self.transcriber else {
                    continuation.finish(throwing: TranscriptionError.notPrepared)
                    return
                }

                // I risultati si leggono in parallelo all'analisi: sono due
                // sequenze indipendenti e aspettarne una prima dell'altra
                // significherebbe non ricevere mai nulla.
                let resultsTask = Task { @MainActor in
                    do {
                        for try await result in transcriber.results {
                            let isVolatile = await self.isVolatile(result, on: analyzer)
                            let text = String(result.text.characters)
                            guard !text.isEmpty else { continue }
                            continuation.yield(isVolatile ? .volatile(text) : .finalized(text))
                        }
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }

                // L'analisi dell'input: ritorna quando la sequenza audio finisce.
                do {
                    _ = try await analyzer.analyzeSequence(audio)

                    // L'input e' finito, ma l'ultima ipotesi e' ancora
                    // provvisoria: va promossa a definitiva, altrimenti il testo
                    // finale resta incompleto.
                    try? await analyzer.finalizeAndFinishThroughEndOfInput()

                    // La sequenza dei risultati puo' non chiudersi da sola: si
                    // aspetta la coda, ma non per sempre, altrimenti Hana
                    // resterebbe appesa invece di concludere.
                    let guardTask = Task {
                        try? await Task.sleep(for: .seconds(3))
                        resultsTask.cancel()
                    }
                    await resultsTask.value
                    guardTask.cancel()

                    continuation.yield(.finished)
                    continuation.finish()
                } catch {
                    resultsTask.cancel()
                    continuation.finish(throwing: error)
                }
            }
            analysisTask = task
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// `true` se il risultato e' ancora provvisorio.
    ///
    /// L'analizzatore espone l'intervallo di tempo che considera ancora in
    /// discussione: un risultato che ci cade dentro non e' definitivo. Se
    /// l'informazione non c'e', si preferisce considerarlo definitivo: meglio
    /// perdere un aggiornamento dal vivo che rischiare di scrivere due volte lo
    /// stesso testo.
    private func isVolatile(_ result: SpeechTranscriber.Result, on analyzer: SpeechAnalyzer) async -> Bool {
        guard let volatileRange = await analyzer.volatileRange else { return false }
        let overlap = volatileRange.intersection(result.range)
        return overlap.duration.seconds > 0
    }

    // MARK: - Chiusura

    func finish() async {
        // Non c'e' nulla da fare qui: l'analisi finisce quando finisce l'audio.
        //
        // `analyzeSequence` ritorna quando la sequenza in ingresso si chiude, e a
        // quel punto promuove da sola l'ultima ipotesi a testo definitivo. Chiamare
        // `finalizeAndFinishThroughEndOfInput` da qui sarebbe peggio che inutile:
        // se l'audio fosse ancora in corso resterebbe appesa per sempre, come
        // verificato provando l'API.
        Log.speech.debug("Trascrizione conclusa dall'ascoltatore")
    }

    func reset() {
        analysisTask?.cancel()
        analysisTask = nil
        analyzer = nil
        transcriber = nil
        locale = nil
    }
}
