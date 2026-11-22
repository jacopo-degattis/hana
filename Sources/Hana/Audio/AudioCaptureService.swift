import AVFoundation
import Foundation
import Speech

/// Il lavoro che gira sul thread dell'audio.
///
/// `AVAudioEngine` chiama il blocco del tap da un thread realtime: li' dentro non
/// si puo' toccare nulla di isolato su `MainActor`, ne' allocare. Percio' la
/// conversione e il calcolo del livello vivono in questo oggetto separato, che
/// non ha stato condiviso con il resto dell'app e comunica solo attraverso flussi.
///
/// `@unchecked Sendable` e' giustificato dal fatto che l'oggetto viene toccato
/// da un solo thread per volta: quello dell'audio.
nonisolated final class AudioTapProcessor: @unchecked Sendable {

    private let inputFormat: AVAudioFormat
    private let targetFormat: AVAudioFormat
    private let converter: AVAudioConverter?
    private let buffers: AsyncStream<AnalyzerInput>.Continuation
    private let levels: AsyncStream<Float>.Continuation

    init(
        inputFormat: AVAudioFormat,
        targetFormat: AVAudioFormat,
        buffers: AsyncStream<AnalyzerInput>.Continuation,
        levels: AsyncStream<Float>.Continuation
    ) {
        self.inputFormat = inputFormat
        self.targetFormat = targetFormat
        self.buffers = buffers
        self.levels = levels
        self.converter = inputFormat == targetFormat
            ? nil
            : AVAudioConverter(from: inputFormat, to: targetFormat)
    }

    func process(_ buffer: AVAudioPCMBuffer) {
        levels.yield(AudioLevelMeter.rms(of: buffer))

        if converter == nil {
            buffers.yield(AnalyzerInput(buffer: buffer))
            return
        }

        guard let converted = convert(buffer) else { return }
        buffers.yield(AnalyzerInput(buffer: converted))
    }

    // MARK: - Conversione

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let converter else { return buffer }

        let ratio = targetFormat.sampleRate / inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return nil
        }

        var consumed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            // Il convertitore puo' chiedere dati piu' volte: si consegna il
            // buffer una volta sola e poi si dichiara che per ora non c'e' altro.
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }

        guard status != .error, output.frameLength > 0 else { return nil }
        return output
    }
}

/// Cosa Hana si aspetta da una sorgente audio.
///
/// Esiste come protocollo per una ragione pratica: permette di far girare una
/// sessione completa su un file audio invece che sul microfono, e quindi di
/// provare tutta la catena senza chiedere il permesso di registrare.
@MainActor
protocol AudioCapturing: AnyObject {
    var meter: AudioLevelMeter { get }
    /// `true` se dall'ultimo avvio e' arrivato almeno un suono.
    var didHearAnything: Bool { get }
    var isRunning: Bool { get }

    func start(targetFormat: AVAudioFormat) throws -> AsyncStream<AnalyzerInput>
    func stop()
}

/// Cattura l'audio dal microfono e lo consegna al trascrittore.
@MainActor
final class AudioCaptureService: AudioCapturing {

    enum CaptureError: LocalizedError {
        case noInputDevice
        case unsupportedFormat
        case converterUnavailable

        var errorDescription: String? {
            switch self {
            case .noInputDevice:
                "Non trovo un microfono."
            case .unsupportedFormat:
                "Il microfono restituisce un formato audio che non so leggere."
            case .converterUnavailable:
                "Non riesco a convertire l'audio del microfono nel formato richiesto."
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .noInputDevice:
                "Collega un microfono o controlla la selezione in Impostazioni di Sistema > Audio."
            case .unsupportedFormat, .converterUnavailable:
                "Prova a scegliere un altro dispositivo di ingresso in Impostazioni di Sistema > Audio."
            }
        }
    }

    /// Il livello, aggiornato mentre si ascolta.
    let meter = AudioLevelMeter()

    private let engine = AVAudioEngine()
    private var processor: AudioTapProcessor?
    private var bufferContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var levelContinuation: AsyncStream<Float>.Continuation?
    private var levelTask: Task<Void, Never>?
    private var configurationObserver: NSObjectProtocol?

    private(set) var isRunning = false
    private(set) var targetFormat: AVAudioFormat?

    /// `true` quando l'ultimo avvio non ha prodotto alcun suono: serve a dire
    /// "il microfono non sente niente" invece di lasciare l'utente nel dubbio.
    private(set) var didHearAnything = false

    // MARK: - Avvio e arresto

    /// Avvia la cattura nel formato richiesto e restituisce il flusso da dare al
    /// trascrittore.
    func start(targetFormat: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        stop()

        self.targetFormat = targetFormat
        didHearAnything = false
        meter.reset()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)

        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw CaptureError.noInputDevice
        }

        var bufferContinuation: AsyncStream<AnalyzerInput>.Continuation!
        let bufferStream = AsyncStream<AnalyzerInput>(bufferingPolicy: .bufferingNewest(64)) {
            bufferContinuation = $0
        }
        self.bufferContinuation = bufferContinuation

        var levelContinuation: AsyncStream<Float>.Continuation!
        let levelStream = AsyncStream<Float>(bufferingPolicy: .bufferingNewest(1)) {
            levelContinuation = $0
        }
        self.levelContinuation = levelContinuation

        let processor = AudioTapProcessor(
            inputFormat: inputFormat,
            targetFormat: targetFormat,
            buffers: bufferContinuation,
            levels: levelContinuation
        )
        self.processor = processor

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat, block: Self.tapHandler(for: processor))

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            self.processor = nil
            throw error
        }

        isRunning = true
        consumeLevels(from: levelStream)
        observeConfigurationChanges()

        Log.audio.info("Cattura avviata: ingresso \(inputFormat.sampleRate, format: .fixed(precision: 0)) Hz → \(targetFormat.sampleRate, format: .fixed(precision: 0)) Hz")
        return bufferStream
    }

    /// Ferma la cattura. Sicura da chiamare piu' volte.
    func stop() {
        guard isRunning || processor != nil else { return }

        if engine.isRunning {
            engine.stop()
        }
        engine.inputNode.removeTap(onBus: 0)

        bufferContinuation?.finish()
        bufferContinuation = nil
        levelContinuation?.finish()
        levelContinuation = nil
        levelTask?.cancel()
        levelTask = nil
        processor = nil
        targetFormat = nil
        isRunning = false

        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }

        Log.audio.debug("Cattura fermata")
    }

    // MARK: - Livelli

    /// Il blocco che riceve l'audio dal microfono.
    ///
    /// `AVAudioNodeTapBlock` non e' `Sendable`, quindi una closure scritta al
    /// volo erediterebbe l'isolamento su `MainActor` — e verrebbe chiamata dal
    /// thread realtime dell'audio, facendo chiudere l'app al primo campione.
    /// Dichiararla `@Sendable` la rende non isolata, che e' l'unica cosa
    /// corretta per del codice che gira su un altro thread.
    private nonisolated static func tapHandler(
        for processor: AudioTapProcessor
    ) -> @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void {
        { buffer, _ in
            processor.process(buffer)
        }
    }

    private func consumeLevels(from stream: AsyncStream<Float>) {
        levelTask?.cancel()
        levelTask = Task { [weak self] in
            for await rms in stream {
                guard let self else { return }
                self.meter.ingest(rms: rms)
                // Si guarda il livello normalizzato, non l'ampiezza grezza: un
                // microfono lontano o un volume basso danno valori grezzi
                // piccolissimi ma perfettamente udibili.
                if self.meter.current > 0.06 { self.didHearAnything = true }
            }
        }
    }

    // MARK: - Cambio di dispositivo

    /// Se il microfono cambia a meta' sessione — si collega una cuffia, si
    /// seleziona un altro ingresso — la catena si ricostruisce da sola: perdere
    /// l'inizio della frase e' meglio che restare muti senza dirlo.
    private func observeConfigurationChanges() {
        guard configurationObserver == nil else { return }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleConfigurationChange()
            }
        }
    }

    private func handleConfigurationChange() {
        guard isRunning, let targetFormat,
              let bufferContinuation, let levelContinuation else { return }
        Log.audio.notice("Configurazione audio cambiata: riavvio la cattura")

        // Il tap va rimosso prima di riavviare, altrimenti il nuovo si somma al
        // vecchio e ogni campione arriverebbe due volte.
        engine.inputNode.removeTap(onBus: 0)
        if engine.isRunning { engine.stop() }

        let inputFormat = engine.inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            Log.audio.error("Nessun ingresso audio valido dopo il cambio di configurazione")
            return
        }

        // Il formato di ingresso puo' essere cambiato davvero (cuffie diverse,
        // altra frequenza): serve un convertitore nuovo.
        let processor = AudioTapProcessor(
            inputFormat: inputFormat,
            targetFormat: targetFormat,
            buffers: bufferContinuation,
            levels: levelContinuation
        )
        self.processor = processor

        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat, block: Self.tapHandler(for: processor))
        do {
            try engine.start()
        } catch {
            Log.audio.error("Riavvio della cattura fallito: \(error.localizedDescription, privacy: .public)")
        }
    }
}
