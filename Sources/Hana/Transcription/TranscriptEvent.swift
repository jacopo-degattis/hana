import Foundation

/// Un pezzo di trascrizione in arrivo dal modello di dettatura.
///
/// La distinzione fra i due casi non e' un dettaglio tecnico: il modello produce
/// prima un'ipotesi provvisoria e poi la conferma. Il testo provvisorio va
/// *sostituito* ogni volta, quello definitivo va *accodato*. Confonderli
/// produrrebbe una trascrizione che si ripete.
nonisolated enum TranscriptEvent: Equatable, Sendable {
    /// Testo confermato: si aggiunge in coda.
    case finalized(String)
    /// Ipotesi ancora in discussione: sostituisce la precedente.
    case volatile(String)
    /// L'analisi e' finita: quello che c'e' e' tutto.
    case finished
}

/// Tiene insieme i pezzi della trascrizione.
///
/// E' una struct con metodi puri: si puo' provare con una sequenza di eventi
/// inventati, senza microfono e senza modello.
struct TranscriptAssembler: Equatable, Sendable {

    private(set) var finalized = ""
    private(set) var volatile = ""
    /// `true` dopo l'evento di chiusura.
    private(set) var isFinished = false

    /// Il testo completo: quello confermato piu' l'ipotesi in corso.
    var text: String {
        normalized(finalized + volatile)
    }

    /// Solo il testo che non cambiera' piu'.
    var confirmedText: String {
        normalized(finalized)
    }

    mutating func apply(_ event: TranscriptEvent) {
        switch event {
        case .finalized(let chunk):
            finalized += chunk
            // Un pezzo definitivo chiude l'ipotesi che lo precedeva.
            volatile = ""
        case .volatile(let chunk):
            volatile = chunk
        case .finished:
            finalized += volatile
            volatile = ""
            isFinished = true
        }
    }

    mutating func reset() {
        finalized = ""
        volatile = ""
        isFinished = false
    }

    /// Unisce gli spazi in eccesso lasciati dall'accodamento dei pezzi.
    private func normalized(_ source: String) -> String {
        source
            .replacingOccurrences(of: "[ \t]{2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
