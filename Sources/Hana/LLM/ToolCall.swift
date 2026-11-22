import Foundation

/// Una richiesta di eseguire uno strumento, fatta dal modello.
///
/// Gli argomenti sono una stringa JSON, non un dizionario: e' cosi' che il
/// modello li produce, e cosi' che vanno rimandati indietro. Interpretarli e
/// ricostruirli in un tipo nostro aggiungerebbe solo un modo di sbagliare.
///
/// La codifica segue il dialetto di OpenAI — `{id, type: "function", function:
/// {name, arguments}}` — perche' e' esattamente la forma in cui va rimesso nella
/// conversazione.
nonisolated struct ToolCall: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var arguments: String

    init(id: String, name: String, arguments: String) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case type
        case function
    }

    private enum FunctionKeys: String, CodingKey {
        case name
        case arguments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? "call"
        let function = try container.nestedContainer(keyedBy: FunctionKeys.self, forKey: .function)
        name = try function.decodeIfPresent(String.self, forKey: .name) ?? ""
        arguments = try function.decodeIfPresent(String.self, forKey: .arguments) ?? "{}"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode("function", forKey: .type)
        var function = container.nestedContainer(keyedBy: FunctionKeys.self, forKey: .function)
        try function.encode(name, forKey: .name)
        try function.encode(arguments, forKey: .arguments)
    }

    /// Gli argomenti interpretati, per chi deve leggerli davvero.
    func decodedArguments() -> [String: String] {
        guard let data = arguments.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return object.compactMapValues { $0 as? String }
    }
}

/// Un pezzo di tool call in arrivo nello streaming.
///
/// I provider non sono d'accordo su come spezzettarli: OpenAI manda il nome in
/// un pezzo e gli argomenti a pezzi successivi, Ollama manda tutto intero in una
/// volta. L'accumulatore tratta i due casi allo stesso modo.
nonisolated struct ToolCallChunk: Equatable, Sendable {
    var index: Int
    var id: String?
    var name: String?
    /// Frammento di argomenti: va accodato, mai sostituito.
    var arguments: String
}

/// Ricompone i pezzi di un tool call.
///
/// L'indice e' quello che tiene insieme il tutto: i pezzi arrivano intercalati e
/// solo l'indice dice a quale chiamata appartengono. Senza, gli argomenti di due
/// chiamate diverse finirebbero mescolati.
nonisolated struct ToolCallAccumulator {

    private var partials: [Int: Partial] = [:]
    private var order: [Int] = []

    private struct Partial {
        var id: String?
        var name: String?
        var arguments: String = ""
    }

    mutating func append(_ chunk: ToolCallChunk) {
        var partial = partials[chunk.index] ?? Partial()
        if let id = chunk.id, !id.isEmpty { partial.id = id }
        if let name = chunk.name, !name.isEmpty { partial.name = name }
        partial.arguments += chunk.arguments

        if partials[chunk.index] == nil { order.append(chunk.index) }
        partials[chunk.index] = partial
    }

    /// Le chiamate complete, nell'ordine in cui il modello le ha emesse.
    ///
    /// Una chiamata senza nome viene scartata: non si saprebbe cosa eseguire, e
    /// rimandarla indietro al modello sarebbe solo confusione.
    func calls() -> [ToolCall] {
        order.compactMap { index in
            guard let partial = partials[index],
                  let name = partial.name,
                  !name.isEmpty else { return nil }

            return ToolCall(
                id: partial.id ?? "call_\(index)",
                name: name,
                arguments: partial.arguments.isEmpty ? "{}" : partial.arguments
            )
        }
    }

    var isEmpty: Bool { partials.isEmpty }

    mutating func reset() {
        partials.removeAll()
        order.removeAll()
    }
}

/// La descrizione di uno strumento, nella forma che si manda al modello.
nonisolated struct ToolDefinition: Sendable {
    var name: String
    var description: String
    /// Un solo parametro di testo, che e' quanto serve a una ricerca.
    var parameterName: String
    var parameterDescription: String
}
