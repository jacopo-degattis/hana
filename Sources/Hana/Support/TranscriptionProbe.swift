import AppKit
import AVFoundation
import Foundation
import Speech

/// Una verifica della trascrizione da riga di comando, su un file audio.
///
/// Si avvia con `Hana --probe-transcription <file.wav>` e stampa ogni evento
/// prodotto dal modello, dicendo per ciascuno se e' definitivo o provvisorio.
/// Serve a controllare che la classificazione dei risultati sia giusta senza
/// dover parlare al microfono — e quindi senza chiedere il permesso.
///
/// Per preparare un file di prova:
///
///     say -o /tmp/prova.aiff "Riassumi in tre punti cosa devo fare domani"
///
/// Non fa parte dell'esperienza d'uso: e' uno strumento di sviluppo.
@MainActor
enum TranscriptionProbe {

    static var requestedFile: String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--probe-transcription"),
              index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    static func run(environment: AppEnvironment, file: String) async {
        print("── Sonda della trascrizione ────────────────────────────")
        print("file: \(file)")

        let transcriber = SpeechAnalyzerTranscriber()
        let locale = Locale(identifier: "it_IT")

        do {
            guard let format = try await transcriber.prepare(locale: locale) else {
                print("nessun formato audio disponibile")
                NSApp.terminate(nil)
                return
            }
            print("formato richiesto: \(Int(format.sampleRate)) Hz, \(format.channelCount) canali")

            let audio = try makeStream(from: file, targetFormat: format)
            var assembler = TranscriptAssembler()
            var index = 0

            for try await event in transcriber.transcribe(audio) {
                assembler.apply(event)
                index += 1
                switch event {
                case .finalized(let text):
                    print("[\(index)] definitivo  + \"\(text)\"")
                case .volatile(let text):
                    print("[\(index)] provvisorio  \"\(text)\"")
                case .finished:
                    print("[\(index)] chiusura")
                }
                print("      totale: \"\(assembler.text)\"")
            }

            print("\ntrascrizione finale: \"\(assembler.text)\"")
            print("eventi: \(index), definitivi: \(assembler.confirmedText.count) caratteri")
        } catch {
            print("errore: \(error.localizedDescription)")
        }

        print("────────────────────────────────────────────────────────")
        NSApp.terminate(nil)
    }

    /// Legge un file audio e lo consegna nel formato che il modello si aspetta,
    /// a pezzetti, come farebbe il microfono.
    private static func makeStream(
        from path: String,
        targetFormat: AVAudioFormat
    ) throws -> AsyncStream<AnalyzerInput> {
        let url = URL(fileURLWithPath: path)
        let file = try AVAudioFile(forReading: url)
        let sourceFormat = file.processingFormat

        guard let converter = AVAudioConverter(from: sourceFormat, to: targetFormat) else {
            throw AudioCaptureService.CaptureError.converterUnavailable
        }

        print("formato sorgente: \(sourceFormat.sampleRate) Hz, \(sourceFormat.channelCount) canali, \(sourceFormat.commonFormat == .pcmFormatFloat32 ? "Float32" : "altro")")
        print("durata: \(String(format: "%.1f", Double(file.length) / sourceFormat.sampleRate))s")

        return AsyncStream { continuation in
            let producer = Task {
                // Circa mezzo secondo per volta: abbastanza da lasciare che il
                // modello finalizzi strada facendo.
                let sourceChunk = AVAudioFrameCount(sourceFormat.sampleRate / 2)

                while true {
                    guard let input = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: sourceChunk) else { break }
                    // `read` lancia quando non ci sono abbastanza fotogrammi:
                    // a fine file e' la fine normale, non un errore.
                    do {
                        try file.read(into: input, frameCount: sourceChunk)
                    } catch {
                        break
                    }
                    if input.frameLength == 0 { break }

                    let ratio = targetFormat.sampleRate / sourceFormat.sampleRate
                    let capacity = AVAudioFrameCount(Double(input.frameLength) * ratio) + 64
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

                    continuation.yield(AnalyzerInput(buffer: output))
                    try? await Task.sleep(for: .milliseconds(120))
                }

                continuation.finish()
            }
            continuation.onTermination = { _ in producer.cancel() }
        }
    }
}
