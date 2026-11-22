import AppKit
import AVFoundation
import Foundation

/// Una prova dell'ascolto dal microfono vero.
///
/// Si avvia con `Hana --probe-mic [secondi]`: registra per qualche secondo,
/// mostra i livelli e stampa la trascrizione.
///
/// Serve a una cosa precisa: il blocco che riceve l'audio dal microfono viene
/// chiamato dal thread realtime di CoreAudio. Se fosse isolato su `MainActor`,
/// l'app si chiuderebbe al primo campione — e questo non si puo' verificare con
/// un file audio, perche' li' il percorso e' diverso.
@MainActor
enum MicrophoneProbe {

    static var seconds: Double? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--probe-mic") else { return nil }
        guard index + 1 < arguments.count, let value = Double(arguments[index + 1]) else { return 4 }
        return value
    }

    static func run(environment: AppEnvironment, seconds: Double) async {
        print("── Sonda del microfono ─────────────────────────────────")
        print("durata: \(String(format: "%.1f", seconds))s")

        let permissions = environment.permissions
        permissions.refresh()
        print("permesso microfono: \(permissions.microphone.label)")
        print("permesso dettatura: \(permissions.speech.label)")

        // Se i permessi mancano — succede a ogni ricostruzione, perche' la firma
        // ad-hoc cambia — la sonda li chiede e aspetta. E' esattamente il
        // momento in cui l'app si chiudeva: il gestore del permesso di dettatura
        // veniva chiamato da TCC su una coda di sistema mentre era isolato su
        // MainActor.
        if !permissions.canListen {
            print("chiedo i permessi: rispondi ai prompt di macOS…")
            _ = await permissions.requestAll()

            var waited = 0.0
            while !permissions.canListen, waited < 60 {
                try? await Task.sleep(for: .milliseconds(500))
                waited += 0.5
                permissions.refresh()
            }

            print("permesso microfono: \(permissions.microphone.label)")
            print("permesso dettatura: \(permissions.speech.label)")
        }

        guard permissions.canListen else {
            print("mancano ancora i permessi: concedili in Impostazioni di Sistema e riprova")
            NSApp.terminate(nil)
            return
        }

        print("l'app non si e' chiusa concedendo i permessi: il difetto e' corretto")

        let locale = Locale(identifier: environment.settings.transcription.localeIdentifier ?? "it_IT")
        let transcriber = SpeechAnalyzerTranscriber()
        let capture = AudioCaptureService()

        do {
            guard let format = try await transcriber.prepare(locale: locale) else {
                print("nessun formato audio disponibile")
                NSApp.terminate(nil)
                return
            }
            print("formato: \(Int(format.sampleRate)) Hz, \(format.channelCount) canali")
            print("parla adesso…")

            let audio = try capture.start(targetFormat: format)

            var assembler = TranscriptAssembler()
            let reader = Task { @MainActor in
                do {
                    for try await event in transcriber.transcribe(audio) {
                        assembler.apply(event)
                    }
                } catch {
                    print("trascrizione interrotta: \(error.localizedDescription)")
                }
            }

            // Ogni mezzo secondo si stampa il livello: se le barre restano a
            // zero mentre si parla, il problema e' a monte della trascrizione.
            let steps = Int(seconds / 0.5)
            for step in 0..<steps {
                try? await Task.sleep(for: .milliseconds(500))
                let bars = capture.meter.levels.map { String(format: "%.2f", $0) }.joined(separator: " ")
                print("  [\(String(format: "%.1f", Double(step + 1) * 0.5))s] livello: \(bars)")
            }

            print("chiudo l'ascolto…")
            capture.stop()
            await transcriber.finish()

            // Un momento perche' arrivi l'ultimo pezzo di trascrizione.
            try? await Task.sleep(for: .seconds(1))
            reader.cancel()

            print("\ntrascrizione: \"\(assembler.text)\"")
            print("suono ricevuto: \(capture.didHearAnything ? "sì" : "no")")
        } catch {
            print("errore: \(error.localizedDescription)")
        }

        print("────────────────────────────────────────────────────────")
        NSApp.terminate(nil)
    }
}
