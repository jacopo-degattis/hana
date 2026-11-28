import AVFoundation
import Foundation
import Speech

/// Un microfono finto che non produce audio: serve a tenere una sessione ferma
/// nella fase di ascolto mentre si disegna l'interfaccia.
@MainActor
final class PreviewAudioSource: AudioCapturing {

    let meter = AudioLevelMeter()
    private(set) var didHearAnything = true
    private(set) var isRunning = false

    private var continuation: AsyncStream<AnalyzerInput>.Continuation?

    init(levels: [Float] = [0.30, 0.62, 0.88, 0.55, 0.34]) {
        // Si alimenta il misuratore con ampiezze che producono le barre volute:
        // cosi' la waveform disegnata e' quella vera, non una finta.
        for level in levels {
            let decibels = Double(level) * 47 - 64
            meter.ingest(rms: Float(pow(10, decibels / 20)))
        }
    }

    func start(targetFormat: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        isRunning = true
        return AsyncStream { [weak self] continuation in
            self?.continuation = continuation
        }
    }

    func stop() {
        isRunning = false
        continuation?.finish()
        continuation = nil
    }
}

/// Un trascrittore finto che restituisce subito un testo scritto a mano.
@MainActor
final class PreviewTranscriber: TranscriptionService {

    private var events: [TranscriptEvent] = []

    init(text: String = "Riassumi in tre punti cosa devo ricordarmi domani mattina") {
        events = [.volatile(text), .finalized(text), .finished]
    }

    func prepare(locale: Locale) async throws -> AVAudioFormat? {
        AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)
    }

    func transcribe(_ audio: AsyncStream<AnalyzerInput>) -> AsyncThrowingStream<TranscriptEvent, Error> {
        let queued = events
        return AsyncThrowingStream { continuation in
            Task { @MainActor in
                for event in queued {
                    continuation.yield(event)
                    try? await Task.sleep(for: .milliseconds(30))
                }
                continuation.finish()
            }
        }
    }

    func finish() async {}
    func reset() {}
}

/// Un modello finto che risponde con un testo scritto a mano, un pezzo alla volta.
@MainActor
final class PreviewLLMClient: LLMClient {

    private let answer: String

    /// L'ultima richiesta ricevuta, per poterla ispezionare nei test.
    private(set) var lastRequest: LLMRequest?

    init(answer: String = """
    Ecco tre punti da tenere a mente per domani:

    1. **La riunione delle 9:30** è stata spostata in sala grande.
    2. Serve la risposta di Marco sul preventivo prima di mezzogiorno.
    3. Il rilascio slitta a venerdì: il codice va congelato giovedì sera.

    ```swift
    let promemoria = ["riunione", "preventivo", "rilascio"]
    ```
    """) {
        self.answer = answer
    }

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<LLMDelta, Error> {
        lastRequest = request

        let pieces = stride(from: 0, to: answer.count, by: 24).map { offset -> String in
            let start = answer.index(answer.startIndex, offsetBy: offset)
            let end = answer.index(start, offsetBy: min(24, answer.count - offset))
            return String(answer[start..<end])
        }

        return AsyncThrowingStream { continuation in
            Task { @MainActor in
                for piece in pieces {
                    continuation.yield(LLMDelta(content: piece))
                    try? await Task.sleep(for: .milliseconds(15))
                }
                continuation.yield(LLMDelta(reasoning: "Ho elencato i punti in ordine di urgenza."))
                continuation.finish()
            }
        }
    }

    func listModels() async throws -> [String] { ["modello-di-prova"] }

    func probe() async -> ConnectionReport {
        .success("Connection successful", detail: "Provider di prova, senza rete.")
    }
}
