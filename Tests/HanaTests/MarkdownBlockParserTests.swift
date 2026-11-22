import Foundation
import Testing
@testable import Hana

@Suite("Parser dei blocchi Markdown")
struct MarkdownBlockParserTests {

    @Test("Un paragrafo semplice")
    func paragraph() {
        let result = MarkdownBlockParser.parse("Ciao, come stai?")
        #expect(result.blocks == [.paragraph("Ciao, come stai?")])
        #expect(result.isComplete)
    }

    @Test("Righe consecutive formano un solo paragrafo")
    func multiLineParagraph() {
        let result = MarkdownBlockParser.parse("Prima riga\nseconda riga")
        #expect(result.blocks == [.paragraph("Prima riga\nseconda riga")])
    }

    @Test("I titoli di ogni livello")
    func headings() {
        let result = MarkdownBlockParser.parse("# Uno\n\n### Tre\n\n###### Sei")
        #expect(result.blocks == [
            .heading(level: 1, text: "Uno"),
            .heading(level: 3, text: "Tre"),
            .heading(level: 6, text: "Sei"),
        ])
    }

    @Test("Un cancelletto senza spazio non e' un titolo")
    func hashWithoutSpaceIsNotAHeading() {
        let result = MarkdownBlockParser.parse("#ciao")
        #expect(result.blocks == [.paragraph("#ciao")])
    }

    @Test("Sette cancelletti non sono un titolo")
    func sevenHashesIsNotAHeading() {
        let result = MarkdownBlockParser.parse("####### ciao")
        #expect(result.blocks == [.paragraph("####### ciao")])
    }

    @Test("Un blocco di codice chiuso")
    func closedCodeBlock() {
        let result = MarkdownBlockParser.parse("```swift\nlet x = 1\n```")
        #expect(result.blocks == [.codeBlock(language: "swift", code: "let x = 1", isOpen: false)])
        #expect(result.isComplete)
    }

    @Test("Un blocco di codice ancora aperto, come durante lo streaming")
    func openCodeBlock() {
        let result = MarkdownBlockParser.parse("```swift\nlet x = 1")
        #expect(result.blocks == [.codeBlock(language: "swift", code: "let x = 1", isOpen: true)])
        #expect(!result.isComplete)
    }

    @Test("Un blocco di codice senza lingua")
    func codeBlockWithoutLanguage() {
        let result = MarkdownBlockParser.parse("```\ntesto\n```")
        #expect(result.blocks == [.codeBlock(language: nil, code: "testo", isOpen: false)])
    }

    @Test("Le righe vuote dentro il codice si conservano")
    func blankLinesInsideCode() {
        let result = MarkdownBlockParser.parse("```\nprima\n\nseconda\n```")
        #expect(result.blocks == [.codeBlock(language: nil, code: "prima\n\nseconda", isOpen: false)])
    }

    @Test("Un elenco puntato")
    func bulletList() {
        let result = MarkdownBlockParser.parse("- uno\n- due\n* tre")
        #expect(result.blocks == [.bulletList(["uno", "due", "tre"])])
    }

    @Test("Un elenco numerato conserva i numeri scritti")
    func orderedList() {
        let result = MarkdownBlockParser.parse("1. uno\n2. due\n5. cinque")
        #expect(result.blocks == [.orderedList([
            .init(number: 1, text: "uno"),
            .init(number: 2, text: "due"),
            .init(number: 5, text: "cinque"),
        ])])
    }

    @Test("Una riga rientrata appartiene all'elemento precedente")
    func indentedContinuation() {
        let result = MarkdownBlockParser.parse("- primo\n  continuazione\n- secondo")
        #expect(result.blocks == [.bulletList(["primo\ncontinuazione", "secondo"])])
    }

    @Test("Una citazione")
    func quote() {
        let result = MarkdownBlockParser.parse("> prima\n> seconda")
        #expect(result.blocks == [.quote("prima\nseconda")])
    }

    @Test("Le righe orizzontali")
    func rules() {
        #expect(MarkdownBlockParser.parse("---").blocks == [.rule])
        #expect(MarkdownBlockParser.parse("***").blocks == [.rule])
        #expect(MarkdownBlockParser.parse("___").blocks == [.rule])
        // Due soli trattini non bastano.
        #expect(MarkdownBlockParser.parse("--").blocks == [.paragraph("--")])
    }

    @Test("Una tabella con intestazione e righe")
    func table() {
        let result = MarkdownBlockParser.parse("""
        | Nome | Età |
        | --- | --- |
        | Ada | 36 |
        | Alan | 41 |
        """)
        #expect(result.blocks == [.table(
            headers: ["Nome", "Età"],
            rows: [["Ada", "36"], ["Alan", "41"]]
        )])
    }

    @Test("Una riga con pipe senza separatore non e' una tabella")
    func pipesWithoutSeparatorAreParagraph() {
        let result = MarkdownBlockParser.parse("a | b")
        #expect(result.blocks == [.paragraph("a | b")])
    }

    @Test("Un titolo interrompe il paragrafo precedente")
    func headingBreaksParagraph() {
        let result = MarkdownBlockParser.parse("testo\n# Titolo")
        #expect(result.blocks == [.paragraph("testo"), .heading(level: 1, text: "Titolo")])
    }

    @Test("Una risposta mista viene divisa nei blocchi giusti")
    func mixedDocument() {
        let result = MarkdownBlockParser.parse("""
        Ecco tre punti:

        1. Primo
        2. Secondo

        ```swift
        let x = 1
        ```

        Fine.
        """)

        #expect(result.blocks.count == 4)
        #expect(result.blocks[0] == .paragraph("Ecco tre punti:"))
        #expect(result.blocks[1] == .orderedList([
            .init(number: 1, text: "Primo"),
            .init(number: 2, text: "Secondo"),
        ]))
        #expect(result.blocks[2] == .codeBlock(language: "swift", code: "let x = 1", isOpen: false))
        #expect(result.blocks[3] == .paragraph("Fine."))
    }

    @Test("Il testo che arriva un carattere alla volta non fa mai fallire il parser")
    func incrementalParsingNeverFails() {
        let full = """
        # Titolo

        Un paragrafo con **grassetto** e `codice`.

        - uno
        - due

        ```swift
        let x = 1
        ```

        | a | b |
        | --- | --- |
        | 1 | 2 |
        """

        var partial = ""
        for character in full {
            partial.append(character)
            // Non deve mai lanciare ne' andare in ciclo: il risultato parziale
            // e' accettabile, l'errore no.
            let result = MarkdownBlockParser.parse(partial)
            #expect(!result.blocks.isEmpty || partial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        let final = MarkdownBlockParser.parse(full)
        #expect(final.isComplete)
        #expect(final.blocks.first == .heading(level: 1, text: "Titolo"))
    }
}

@Suite("Markdown ridotto a testo semplice")
struct MarkdownPlainTextTests {

    @Test("I marcatori spariscono")
    func stripsMarkers() {
        let source = "# Titolo\n\nTesto con **grassetto** e `codice`.\n\n- uno\n- due"
        let flat = MarkdownPlainText.flatten(source)
        #expect(!flat.contains("#"))
        #expect(!flat.contains("**"))
        #expect(!flat.contains("`"))
        #expect(flat.contains("grassetto"))
        #expect(flat.contains("• uno"))
    }

    @Test("I link diventano il loro testo")
    func linksBecomeText() {
        let flat = MarkdownPlainText.flatten("Vedi [la documentazione](https://example.com).")
        #expect(flat == "Vedi la documentazione.")
    }

    @Test("I recinti di codice spariscono ma il codice resta")
    func codeFencesRemoved() {
        let flat = MarkdownPlainText.flatten("```swift\nlet x = 1\n```")
        #expect(!flat.contains("```"))
        #expect(flat.contains("let x = 1"))
    }

    @Test("Un testo senza Markdown resta com'e'")
    func plainTextUnchanged() {
        #expect(MarkdownPlainText.flatten("Una frase normale.") == "Una frase normale.")
    }
}
