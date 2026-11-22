import Foundation

/// Percorsi su disco usati da Hana.
///
/// Tutto vive in `~/Library/Application Support/Hana/`: le preferenze stanno in
/// `UserDefaults`, la chiave API nel Keychain, e qui restano solo i dati che
/// l'utente puo' ispezionare e cancellare a mano.
enum AppPaths {
    nonisolated static let bundleIdentifier = "com.hana.Hana"

    /// `~/Library/Application Support/Hana`, creata al primo accesso.
    nonisolated static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let directory = base.appendingPathComponent("Hana", isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }

    nonisolated static var historyFile: URL {
        supportDirectory.appendingPathComponent("history.json")
    }

    nonisolated static var exportDirectory: URL {
        supportDirectory.appendingPathComponent("Export", isDirectory: true)
    }

    /// Percorso del file di log, utile per il pulsante "Mostra log" nelle impostazioni.
    nonisolated static var logHint: String {
        "log stream --style compact --predicate 'subsystem BEGINSWITH \"com.hana.Hana\"'"
    }
}
