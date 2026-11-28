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
        case .toggle: "Press again to send"
        case .pushToTalk: "Push to talk"
        case .voiceActivity: "Voice activity"
        }
    }

    var explanation: String {
        switch self {
        case .toggle:
            "Press the shortcut to start speaking, then press it again to send."
        case .pushToTalk:
            "Hold the shortcut while speaking; release it to send."
        case .voiceActivity:
            "Press the shortcut and speak; Hana sends after a pause."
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
