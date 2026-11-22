import SwiftUI

/// Converte il Markdown *in linea* dentro un blocco: grassetto, corsivo, codice,
/// link, barrato.
///
/// Si appoggia al parser di `AttributedString`, che conosce bene la sintassi in
/// linea; al parser dei blocchi resta il compito piu' semplice di riconoscere la
/// struttura. Nessuno dei due fa il lavoro dell'altro.
nonisolated enum InlineMarkdown {

    static func attributed(
        _ source: String,
        font: SwiftUI.Font,
        color: Color,
        codeBackground: Color
    ) -> AttributedString {
        var text = parse(source)

        text.font = font
        text.foregroundColor = color

        // Le modifiche vanno raccolte prima di applicarle: mutare mentre si
        // scorrono le `runs` invaliderebbe gli indici.
        var bold: [Range<AttributedString.Index>] = []
        var italic: [Range<AttributedString.Index>] = []
        var code: [Range<AttributedString.Index>] = []
        var strikethrough: [Range<AttributedString.Index>] = []

        for run in text.runs {
            guard let intent = run.inlinePresentationIntent else { continue }
            if intent.contains(.stronglyEmphasized) { bold.append(run.range) }
            if intent.contains(.emphasized) { italic.append(run.range) }
            if intent.contains(.code) { code.append(run.range) }
            if intent.contains(.strikethrough) { strikethrough.append(run.range) }
        }

        for range in bold { text[range].font = font.bold() }
        for range in italic { text[range].font = font.italic() }
        for range in strikethrough { text[range].strikethroughStyle = .single }
        for range in code {
            text[range].font = Theme.Font.code(12)
            text[range].backgroundColor = codeBackground
        }

        return text
    }

    /// Prova a interpretare il Markdown; se non ci riesce, restituisce il testo
    /// cosi' com'e'. Una risposta va mostrata comunque, anche se e' scritta male.
    private static func parse(_ source: String) -> AttributedString {
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        options.failurePolicy = .returnPartiallyParsedIfPossible
        options.allowsExtendedAttributes = true

        do {
            return try AttributedString(markdown: source, options: options)
        } catch {
            return AttributedString(source)
        }
    }
}
