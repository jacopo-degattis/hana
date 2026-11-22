import AppKit
import AVFoundation
import Foundation
import Speech

/// Una sorgente audio che legge da un file invece che dal microfono.
///
/// Serve alle sonde: permette di far girare una sessione completa — ascolto,
/// trascrizione, tendina — senza chiedere il permesso di registrare e senza
/// dipendere da cosa succede nella stanza.
@MainActor
final class FileAudioSource: AudioCapturing {

    let meter = AudioLevelMeter()
    private(set) var didHearAnything = false
    private(set) var isRunning = false

    private let path: String
    private var producer: Task<Void, Never>?

    init(path: String) {
        self.path = path
    }

    func start(targetFormat: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
        let sourceFormat = file.processingFormat
        guard let converter = AVAudioConverter(from: sourceFormat, to: targetFormat) else {
            throw AudioCaptureService.CaptureError.converterUnavailable
        }

        didHearAnything = false
        isRunning = true

        return AsyncStream { [weak self] continuation in
            let task = Task { @MainActor in
                let chunk = AVAudioFrameCount(sourceFormat.sampleRate / 2)

                while !Task.isCancelled {
                    guard let input = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: chunk) else { break }
                    do {
                        try file.read(into: input, frameCount: chunk)
                    } catch {
                        break
                    }
                    if input.frameLength == 0 { break }

                    let capacity = AVAudioFrameCount(
                        Double(input.frameLength) * targetFormat.sampleRate / sourceFormat.sampleRate
                    ) + 64
                    guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { break }

                    var consumed = false
                    var error: NSError?
                    let status = converter.convert(to: output, error: &error) { _, outStatus in
                        if consumed {
                            outStatus.pointee = .noDataNow
                            return nil
                        }
                        consumed = true
                        outStatus.pointee = .haveData
                        return input
                    }
                    guard status != .error, output.frameLength > 0 else { continue }

                    self?.ingest(output)
                    continuation.yield(AnalyzerInput(buffer: output))
                    try? await Task.sleep(for: .milliseconds(100))
                }

                self?.isRunning = false
                continuation.finish()
            }
            self?.producer = task
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func stop() {
        producer?.cancel()
        producer = nil
        isRunning = false
    }

    /// Aggiorna il misuratore di livello, cosi' la waveform si muove anche qui.
    private func ingest(_ buffer: AVAudioPCMBuffer) {
        meter.ingest(rms: AudioLevelMeter.rms(of: buffer))
        if meter.current > 0.06 { didHearAnything = true }
    }
}

/// Una sessione completa fatta girare su un file audio.
///
/// Si avvia con `Hana --probe-session <file.wav>`: costruisce un coordinatore
/// con la sorgente da file, percorre tutta la catena e stampa cosa succede a
/// ogni fase. E' il modo per verificare insieme trascrizione, tendina e
/// macchina a stati senza dover parlare al microfono.
@MainActor
enum SessionProbe {

    static var arguments: (file: String, baseURL: String?, searchURL: String?, model: String?)? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--probe-session"), index + 1 < arguments.count else {
            return nil
        }
        let baseURL = index + 2 < arguments.count && !arguments[index + 2].hasPrefix("--")
            ? arguments[index + 2]
            : nil
        let searchURL = index + 3 < arguments.count && !arguments[index + 3].hasPrefix("--")
            ? arguments[index + 3]
            : nil
        let model = index + 4 < arguments.count ? arguments[index + 4] : nil
        return (arguments[index + 1], baseURL, searchURL, model)
    }

    static func run(
        environment: AppEnvironment,
        file: String,
        baseURL: String?,
        searchURL: String?,
        model: String? = nil
    ) async {
        print("── Sonda della sessione ────────────────────────────────")
        print("file: \(file)")
        print("lingua di sistema: \(Locale.current.identifier)")

        // La lingua di trascrizione e' quella scelta nelle impostazioni, e in
        // mancanza quella di sistema: qui si forza l'italiano, che e' la lingua
        // dell'audio di prova.
        environment.settings.transcription.localeIdentifier = "it_IT"

        // Con un indirizzo si configura anche il provider: cosi' la sonda
        // percorre tutta la catena, fino alla risposta nella tendina.
        if let baseURL {
            var provider = environment.settings.activeProvider
            provider.baseURL = baseURL
            provider.model = model ?? "modello-di-prova"
            provider.requiresKey = false
            provider.extraHeaders = [:]
            environment.settings.upsert(provider)
            environment.settings.activeProviderID = provider.id
            print("provider: \(baseURL) · modello \(provider.model)")
        }

        // Con un indirizzo di ricerca si attiva anche quella: cosi' la sonda
        // percorre il ciclo completo, modello → ricerca → risposta.
        if let searchURL {
            environment.settings.search.isEnabled = true
            environment.settings.search.engine = .searxng
            environment.settings.search.searxngURL = searchURL
            print("ricerca: \(searchURL)")
        }

        let source = FileAudioSource(path: file)
        let session = SessionCoordinator(
            settings: environment.settings,
            permissions: environment.permissions,
            capture: source
        )
        // Il microfono non c'entra: si lavora su un file.
        session.requiresSystemPermissions = false

        var lastPhase = SessionPhase.idle
        session.onPhaseChange = { phase in
            if phase != lastPhase {
                print("fase → \(describe(phase))")
                lastPhase = phase
            }
        }

        session.startListening()

        // Si aspetta che l'ascolto parta davvero, poi che il file finisca: il
        // microfono non finisce da solo, un file si'.
        var waited = 0.0
        while !session.phase.isCapturingAudio, waited < 25 {
            try? await Task.sleep(for: .milliseconds(200))
            waited += 0.2
        }

        waited = 0
        while session.phase.isCapturingAudio, source.isRunning, waited < 30 {
            try? await Task.sleep(for: .milliseconds(200))
            waited += 0.2
        }
        // Un momento perche' arrivino gli ultimi risultati provvisori.
        try? await Task.sleep(for: .milliseconds(800))

        print("trascrizione: \"\(session.liveTranscript)\"")
        session.finishListening()

        // Un modello locale con la ricerca fa due ragionamenti: ci vuole piu'
        // tempo di una risposta normale.
        waited = 0
        while session.phase.isBusy, waited < 240 {
            try? await Task.sleep(for: .milliseconds(200))
            waited += 0.2
        }

        print("\nfase finale: \(describe(session.phase))")
        print("richiesta inviata: \"\(session.submittedTranscript)\"")
        print("risposta: \(session.answer.count) caratteri")
        if !session.sources.isEmpty {
            print("fonti consultate: \(session.sources.count)")
            for source in session.sources {
                print("  · \(source.title) — \(source.url)")
            }
        }
        if case .failed(let failure) = session.phase {
            print("guasto: \(failure.title) — \(failure.message)")
        }
        print("────────────────────────────────────────────────────────")
        NSApp.terminate(nil)
    }

    private static func describe(_ phase: SessionPhase) -> String {
        switch phase {
        case .idle: "inattiva"
        case .preparing(let reason): "preparazione (\(reason.message))"
        case .listening: "ascolto"
        case .finalizing: "trascrizione"
        case .thinking: "sto pensando"
        case .searching(_, let query): "cerco «\(query)»"
        case .streaming: "sto scrivendo"
        case .answered: "risposta pronta"
        case .failed(let failure): "guasto (\(failure.title))"
        }
    }
}
