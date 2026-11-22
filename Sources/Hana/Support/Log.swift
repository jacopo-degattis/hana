import Foundation
import os

/// Log centralizzati, uno per area dell'app.
///
/// Regola ferrea: nei log non finiscono mai la chiave API, il testo delle
/// risposte del modello o la trascrizione. Si loggano eventi e dimensioni, non
/// contenuti. Per seguire i log dal terminale:
///
///     log stream --style compact --predicate 'subsystem BEGINSWITH "com.hana.Hana"'
enum Log {
    nonisolated private static let subsystem = "com.hana.Hana"

    nonisolated static let hotkey = Logger(subsystem: subsystem, category: "hotkey")
    nonisolated static let audio = Logger(subsystem: subsystem, category: "audio")
    nonisolated static let speech = Logger(subsystem: subsystem, category: "speech")
    nonisolated static let llm = Logger(subsystem: subsystem, category: "llm")
    nonisolated static let ui = Logger(subsystem: subsystem, category: "ui")
    nonisolated static let store = Logger(subsystem: subsystem, category: "store")
    nonisolated static let app = Logger(subsystem: subsystem, category: "app")
}
