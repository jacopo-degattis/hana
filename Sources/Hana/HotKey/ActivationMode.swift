import Foundation

/// Come una sessione di ascolto inizia e finisce.
enum ActivationMode: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Premi per iniziare, ripremi per fermare e inviare.
    case toggle
    /// Tieni premuto mentre parli, rilascia per inviare.
    case pushToTalk
    /// Premi per iniziare; Hana si ferma da sola quando smetti di parlare.
    case voiceActivity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toggle: "Ripremi per inviare"
        case .pushToTalk: "Tieni premuto"
        case .voiceActivity: "Parla e basta"
        }
    }

    var explanation: String {
        switch self {
        case .toggle:
            "Premi la scorciatoia per iniziare a parlare, ripremila per fermarti e inviare la richiesta."
        case .pushToTalk:
            "Tieni premuta la scorciatoia mentre parli. Al rilascio la richiesta parte da sola."
        case .voiceActivity:
            "Premi la scorciatoia e parla: quando taci per un momento, Hana invia la richiesta da sola."
        }
    }

    var symbolName: String {
        switch self {
        case .toggle: "hand.tap"
        case .pushToTalk: "hand.point.up.left"
        case .voiceActivity: "waveform.badge.mic"
        }
    }
}

/// Cosa chiede la scorciatoia alla sessione.
enum HotKeyTrigger: Sendable, Equatable {
    case start
    case stop
    /// La sessione in corso va annullata senza inviare nulla.
    case cancel
}
