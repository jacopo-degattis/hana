import AppKit
import AVFoundation
import Foundation

/// Una verifica dell'overlay da riga di comando.
///
/// Si avvia con `Hana --probe-overlay [file-audio]` e percorre tutte le fasi,
/// stampando a ogni passo dove sono finite le due finestre e se ricevono i click.
/// Serve a controllare la geometria del notch — che dipende dallo schermo e non
/// si puo' provare con un test normale — senza dover guardare lo schermo.
///
/// Con un file audio percorre anche ascolto, trascrizione e risposta; senza,
/// mostra comunque lo stato in cui Hana si trova quando mancano i permessi.
///
/// Non fa parte dell'esperienza d'uso: e' uno strumento di sviluppo.
@MainActor
enum OverlayProbe {

    static var isRequested: Bool {
        CommandLine.arguments.contains("--probe-overlay")
    }

    /// Il file audio facoltativo che segue il flag, e un indirizzo di provider.
    static var arguments: (file: String?, baseURL: String?, model: String?)? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--probe-overlay") else { return nil }

        let file = index + 1 < arguments.count && !arguments[index + 1].hasPrefix("--")
            ? arguments[index + 1]
            : nil
        let baseURL = index + 2 < arguments.count && !arguments[index + 2].hasPrefix("--")
            ? arguments[index + 2]
            : nil
        let model = index + 3 < arguments.count ? arguments[index + 3] : nil

        return (file, baseURL, model)
    }

    static func run(environment: AppEnvironment) async {
        let overlay = environment.overlay
        let (file, baseURL, model) = arguments ?? (nil, nil, nil)

        print("── Sonda dell'overlay ──────────────────────────────────")
        print("schermo: \(overlay.diagnosticDescription)")

        // Con un file audio si usa un coordinatore che non ha bisogno del
        // microfono; senza, si percorre comunque il caso reale: i permessi
        // mancano e la tendina deve saperlo dire.
        let session: SessionCoordinator
        if let file {
            var provider = environment.settings.activeProvider
            if let baseURL {
                provider.baseURL = baseURL
                provider.model = model ?? provider.model
                provider.requiresKey = false
                provider.extraHeaders = [:]
                environment.settings.upsert(provider)
                environment.settings.activeProviderID = provider.id
            }

            let fileSource = FileAudioSource(path: file)
            session = SessionCoordinator(
                settings: environment.settings,
                permissions: environment.permissions,
                keychain: environment.keychain,
                capture: fileSource
            )
            session.requiresSystemPermissions = false
            overlay.attach(session: session)
            // L'audio di prova e' in italiano: la lingua si dichiara, invece di
            // lasciare che Hana indovini da un sistema configurato in inglese.
            environment.settings.transcription.localeIdentifier = "it_IT"
            print("audio: \(file)")
            if let baseURL { print("provider: \(baseURL)") }
        } else {
            session = environment.session
        }

        session.startListening()

        // 1. Preparazione e ascolto.
        try? await Task.sleep(for: .seconds(1.2))
        print("\n[ascolto] \(describe(session.phase))")
        print("  \(overlay.diagnosticDescription)")
        if !session.audioLevels.isEmpty {
            print("  barre: \(session.audioLevels.map { String(format: "%.2f", $0) }.joined(separator: " "))")
        }
        print("  trascrizione: \"\(session.liveTranscript)\"")

        // 2. Aperta.
        overlay.expand()
        try? await Task.sleep(for: .milliseconds(600))
        print("\n[aperta] \(describe(session.phase))")
        print("  \(overlay.diagnosticDescription)")

        // 3. Chiusura dell'ascolto.
        overlay.collapse()
        if session.phase.isCapturingAudio { session.finishListening() }

        try? await Task.sleep(for: .milliseconds(800))
        print("\n[elaborazione] \(describe(session.phase))")
        print("  \(overlay.diagnosticDescription)")

        // 4. Risposta in arrivo.
        try? await Task.sleep(for: .seconds(3))
        print("\n[risposta] \(describe(session.phase))")
        print("  richiesta: \"\(session.submittedTranscript)\"")
        print("  risposta: \(session.answer.count) caratteri")
        print("  \(overlay.diagnosticDescription)")

        // 5. Fine.
        var waited = 0.0
        while session.phase.isBusy, waited < 40 {
            try? await Task.sleep(for: .milliseconds(250))
            waited += 0.25
        }
        print("\n[conclusa] \(describe(session.phase))")
        if case .failed(let failure) = session.phase {
            print("  guasto: \(failure.title) — \(failure.message)")
        }
        print("  \(overlay.diagnosticDescription)")

        // 6. Scarto.
        overlay.dismiss()
        try? await Task.sleep(for: .milliseconds(500))
        print("\n[scartata] \(describe(session.phase))")
        print("  \(overlay.diagnosticDescription)")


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
