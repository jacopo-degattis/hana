import Foundation

/// Riconosce le modalita' di diagnostica da riga di comando.
///
/// Serve a una cosa precisa: quando si avvia una sonda, le impostazioni non
/// devono essere quelle vere. Altrimenti provare la conversazione contro un
/// server finto lascerebbe nell'app un provider che punta a `localhost`, e la
/// prima richiesta vera fallirebbe.
nonisolated enum Probes {

    static let flags = [
        "--probe-overlay",
        "--probe-transcription",
        "--probe-session",
        "--probe-llm",
        "--probe-keychain",
        "--make-icon",
    ]

    /// `true` se questa esecuzione e' una sonda.
    nonisolated static var isActive: Bool {
        CommandLine.arguments.contains { argument in
            flags.contains(argument)
        }
    }

    /// Un archivio di preferenze separato, per non toccare quelle dell'utente.
    nonisolated static var preferencesStore: PreferencesStore {
        guard isActive,
              let defaults = UserDefaults(suiteName: "com.hana.Hana.probe") else {
            return PreferencesStore()
        }
        return PreferencesStore(defaults: defaults)
    }
}
