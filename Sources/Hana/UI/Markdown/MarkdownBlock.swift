import Foundation

/// Un pezzo di Markdown gia' riconosciuto.
///
/// Il testo resta grezzo dentro i blocchi: la conversione in testo formattato
/// avviene solo al momento di disegnarlo, cosi' il parser resta una funzione
/// pura facile da provare.
nonisolated enum MarkdownBlock: Equatable, Sendable {

    struct OrderedItem: Equatable, Sendable {
        var number: Int
        var text: String
    }

    case paragraph(String)
    case heading(level: Int, text: String)
    /// `isOpen` e' `true` quando il blocco non e' ancora chiuso: succede mentre
    /// la risposta sta arrivando e i ``` finali non sono ancora arrivati.
    case codeBlock(language: String?, code: String, isOpen: Bool)
    case bulletList([String])
    case orderedList([OrderedItem])
    case quote(String)
    case rule
    case table(headers: [String], rows: [[String]])
}

/// Il risultato di una passata di parsing.
nonisolated struct MarkdownParseResult: Equatable, Sendable {
    var blocks: [MarkdownBlock]
    /// `false` se il testo si interrompe a meta' di una struttura (un blocco di
    /// codice aperto): chi disegna lo usa per sapere che arrivera' dell'altro.
    var isComplete: Bool
}
