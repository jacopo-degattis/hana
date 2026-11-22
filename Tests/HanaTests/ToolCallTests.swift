import Foundation
import Testing
@testable import Hana

@Suite("Composizione dei tool call")
struct ToolCallTests {

    @Test("Gli argomenti spezzati in piu' pezzi si ricompongono")
    func fragmentsAreJoined() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(index: 0, id: "call_1", name: "web_search", arguments: ""))
        accumulator.append(.init(index: 0, id: nil, name: nil, arguments: "{\"query\":"))
        accumulator.append(.init(index: 0, id: nil, name: nil, arguments: "\"meteo"))
        accumulator.append(.init(index: 0, id: nil, name: nil, arguments: " Milano\"}"))

        let calls = accumulator.calls()
        #expect(calls.count == 1)
        #expect(calls[0].id == "call_1")
        #expect(calls[0].name == "web_search")
        #expect(calls[0].arguments == "{\"query\":\"meteo Milano\"}")
    }

    @Test("Ollama manda tutto in un pezzo solo: funziona uguale")
    func singleChunk() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(
            index: 0,
            id: "call_htpuzizm",
            name: "web_search",
            arguments: "{\"query\":\"ollama/ollama github stars\"}"
        ))

        let calls = accumulator.calls()
        #expect(calls.count == 1)
        #expect(calls[0].arguments == "{\"query\":\"ollama/ollama github stars\"}")
    }

    @Test("Due chiamate intercalate non si mescolano")
    func interleavedCalls() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(index: 0, id: "a", name: "web_search", arguments: "{\"query\":\"uno\"}"))
        accumulator.append(.init(index: 1, id: "b", name: "web_search", arguments: "{\"query\":\"due\"}"))

        let calls = accumulator.calls()
        #expect(calls.count == 2)
        #expect(calls[0].id == "a")
        #expect(calls[0].arguments == "{\"query\":\"uno\"}")
        #expect(calls[1].id == "b")
        #expect(calls[1].arguments == "{\"query\":\"due\"}")
    }

    @Test("L'ordine e' quello in cui il modello le ha emesse")
    func preservesOrder() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(index: 2, id: "c", name: "secondo", arguments: "{}"))
        accumulator.append(.init(index: 0, id: "a", name: "primo", arguments: "{}"))

        #expect(accumulator.calls().map(\.name) == ["secondo", "primo"])
    }

    @Test("Una chiamata senza nome viene scartata")
    func namelessCallIsDropped() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(index: 0, id: "x", name: nil, arguments: "{\"query\":\"ciao\"}"))

        #expect(accumulator.calls().isEmpty)
    }

    @Test("Una chiamata senza argomenti riceve un oggetto vuoto")
    func missingArgumentsBecomeEmptyObject() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(index: 0, id: "x", name: "web_search", arguments: ""))

        #expect(accumulator.calls().first?.arguments == "{}")
    }

    @Test("Gli argomenti si leggono come dizionario")
    func argumentsDecode() {
        let call = ToolCall(id: "x", name: "web_search", arguments: "{\"query\":\"meteo Milano\"}")
        #expect(call.decodedArguments()["query"] == "meteo Milano")
    }

    @Test("Argomenti illeggibili non fanno esplodere nulla")
    func malformedArgumentsAreSafe() {
        let call = ToolCall(id: "x", name: "web_search", arguments: "non è JSON")
        #expect(call.decodedArguments().isEmpty)
    }

    @Test("Il ripristino svuota tutto")
    func reset() {
        var accumulator = ToolCallAccumulator()
        accumulator.append(.init(index: 0, id: "x", name: "web_search", arguments: "{}"))
        accumulator.reset()

        #expect(accumulator.isEmpty)
        #expect(accumulator.calls().isEmpty)
    }
}
