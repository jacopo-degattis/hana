import Foundation
import Testing
@testable import Hana

@Suite("Parser degli eventi SSE")
struct SSEParserTests {

    private func events(from chunks: [String]) -> [SSEParser.Event] {
        var parser = SSEParser()
        var result: [SSEParser.Event] = []
        for chunk in chunks {
            result += parser.feed(Data(chunk.utf8))
        }
        result += parser.finish()
        return result
    }

    @Test("Un evento completo produce un evento")
    func singleEvent() {
        let result = events(from: ["data: {\"a\":1}\n\n"])
        #expect(result.count == 1)
        #expect(result[0].data == "{\"a\":1}")
    }

    @Test("Piu' eventi in un solo pezzo")
    func multipleEventsInOneChunk() {
        let result = events(from: ["data: uno\n\ndata: due\n\ndata: tre\n\n"])
        #expect(result.map(\.data) == ["uno", "due", "tre"])
    }

    @Test("Un evento spezzato a meta' fra due pezzi")
    func splitAcrossChunks() {
        let result = events(from: ["data: mez", "zo\n\n"])
        #expect(result.map(\.data) == ["mezzo"])
    }

    @Test("Un evento spezzato esattamente sul separatore")
    func splitOnSeparator() {
        let result = events(from: ["data: uno\n", "\ndata: due\n\n"])
        #expect(result.map(\.data) == ["uno", "due"])
    }

    @Test("I fine riga in stile Windows funzionano")
    func carriageReturns() {
        let result = events(from: ["data: uno\r\n\r\ndata: due\r\n\r\n"])
        #expect(result.map(\.data) == ["uno", "due"])
    }

    @Test("Piu' righe data nello stesso evento si uniscono")
    func multipleDataLines() {
        let result = events(from: ["data: prima\ndata: seconda\n\n"])
        #expect(result.map(\.data) == ["prima\nseconda"])
    }

    @Test("I commenti del server vengono ignorati")
    func commentsAreIgnored() {
        let result = events(from: [": battito\n\ndata: vero\n\n"])
        #expect(result.map(\.data) == ["vero"])
    }

    @Test("Il marcatore di fine viene riconosciuto")
    func doneMarker() {
        let result = events(from: ["data: [DONE]\n\n"])
        #expect(result.count == 1)
        #expect(result[0].isDone)
    }

    @Test("Il nome dell'evento viene letto")
    func eventName() {
        let result = events(from: ["event: errore\ndata: guasto\n\n"])
        #expect(result[0].name == "errore")
        #expect(result[0].data == "guasto")
    }

    @Test("Uno spazio solo dopo i due punti viene tolto")
    func singleSpaceIsSyntax() {
        // Due spazi dopo i due punti: il primo fa parte della sintassi, il
        // secondo e' contenuto e resta.
        let result = events(from: ["data:  due spazi\n\n"])
        #expect(result[0].data == " due spazi")
    }

    @Test("Un carattere multibyte diviso fra due pezzi non si rompe")
    func multibyteSplit() {
        let text = "data: caffè\n\n"
        let bytes = Array(text.utf8)
        // Taglia in mezzo alla 'è', che in UTF-8 occupa due byte.
        let split = bytes.count - 3

        var parser = SSEParser()
        var result = parser.feed(Data(bytes[0..<split]))
        result += parser.feed(Data(bytes[split...]))
        result += parser.finish()

        #expect(result.map(\.data) == ["caffè"])
    }

    @Test("Un flusso senza riga vuota finale viene comunque chiuso")
    func missingTrailingBlankLine() {
        let result = events(from: ["data: ultimo"])
        #expect(result.map(\.data) == ["ultimo"])
    }

    @Test("Un flusso vuoto non produce nulla")
    func emptyStream() {
        #expect(events(from: []).isEmpty)
        #expect(events(from: ["\n\n"]).isEmpty)
    }
}
