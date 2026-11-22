import Foundation

/// Riduce una risposta Markdown a testo semplice.
///
/// Serve alla tendina in stato "peek", dove il testo e' limitato a poche righe:
/// mostrare i simboli del Markdown (`**`, `#`, i recinti di codice) in cosi'
/// poco spazio sarebbe rumore. Non e' un parser: e' una pulizia, e come tale va
/// letta.
nonisolated enum MarkdownPlainText {

    static func flatten(_ source: String) -> String {
        var text = source

        // Recinti di codice: si tolgono i marcatori e si tengono i backtick
        // interni, che a questo punto sono solo caratteri.
        text = text.replacingOccurrences(of: "(?m)^\\s*(```|~~~).*$", with: "", options: .regularExpression)
        // Titoli
        text = text.replacingOccurrences(of: "(?m)^\\s{0,3}#{1,6}\\s*", with: "", options: .regularExpression)
        // Citazioni
        text = text.replacingOccurrences(of: "(?m)^\\s*>\\s?", with: "", options: .regularExpression)
        // Elenchi
        text = text.replacingOccurrences(of: "(?m)^\\s*[-*+]\\s+", with: "• ", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?m)^\\s*(\\d+)[.)]\\s+", with: "$1. ", options: .regularExpression)
        // Righe orizzontali
        text = text.replacingOccurrences(of: "(?m)^\\s*([-*_])\\s*(\\1\\s*){2,}$", with: "", options: .regularExpression)
        // Immagini, poi link
        text = text.replacingOccurrences(of: "!\\[([^\\]]*)\\]\\([^\\)]*\\)", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^\\)]*\\)", with: "$1", options: .regularExpression)
        // Enfasi e codice in linea
        text = text.replacingOccurrences(of: "\\*\\*\\*([^*]+)\\*\\*\\*", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\*\\*([^*]+)\\*\\*", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "__([^_]+)__", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?<![\\w*])\\*([^*\\n]+)\\*(?![\\w*])", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?<![\\w_])_([^_\\n]+)_(?![\\w_])", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "`([^`]+)`", with: "$1", options: .regularExpression)
        // Tabelle: le pipe diventano separatori leggibili
        text = text.replacingOccurrences(of: "(?m)^\\s*\\|?\\s*:?-{3,}:?\\s*(\\|\\s*:?-{3,}:?\\s*)*\\|?\\s*$", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\s*\\|\\s*", with: " · ", options: .regularExpression)

        // Righe vuote consecutive diventano una sola, e si toglie il grassetto
        // residuo che le regex non hanno preso.
        text = text.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
