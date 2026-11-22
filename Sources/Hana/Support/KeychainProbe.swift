import AppKit
import Foundation

/// Verifica che il Portachiavi funzioni davvero da dentro l'app.
///
/// Si avvia con `Hana --probe-keychain`. Conta perche' un'app firmata ad-hoc non
/// puo' usare il portachiavi "data protection", e senza il ripiego sulla versione
/// classica la chiave API non si salverebbe: meglio saperlo qui che scoprirlo
/// quando l'utente incolla la chiave e non succede nulla.
@MainActor
enum KeychainProbe {

    static var isRequested: Bool {
        CommandLine.arguments.contains("--probe-keychain")
    }

    static func run() async {
        print("── Sonda del Portachiavi ───────────────────────────────")
        print("bundle: \(Bundle.main.bundleIdentifier ?? "nessuno (binario non impacchettato)")")

        let keychain = KeychainStore(service: "com.hana.Hana.probe")
        let account = "prova-\(UUID().uuidString)"

        let secret = "chiave-di-prova-12345"

        do {
            try keychain.setSecret(secret, for: account)
            print("scrittura: riuscita")
        } catch {
            print("scrittura: FALLITA — \(error.localizedDescription)")
            if let suggestion = (error as? LocalizedError)?.recoverySuggestion {
                print("  \(suggestion)")
            }
            NSApp.terminate(nil)
            return
        }

        let read = keychain.secret(for: account)
        print("lettura:   \(read == secret ? "riuscita" : "FALLITA (letto: \(read ?? "niente"))")")

        do {
            try keychain.deleteSecret(for: account)
            print("cancellazione: riuscita")
        } catch {
            print("cancellazione: FALLITA — \(error.localizedDescription)")
        }

        let afterDelete = keychain.secret(for: account)
        print("dopo la cancellazione: \(afterDelete == nil ? "vuoto, corretto" : "ANCORA PRESENTE")")

        print("────────────────────────────────────────────────────────")
        NSApp.terminate(nil)
    }
}
