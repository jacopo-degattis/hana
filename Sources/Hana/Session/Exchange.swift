import Foundation

/// Un turno di conversazione: quello che l'utente ha detto e quello che Hana ha risposto.
///
/// E' anche l'unita' dello storico, quindi e' `Codable` e autosufficiente:
/// contiene il nome del provider e del modello usati, cosi' rileggendo una
/// conversazione vecchia si sa con chi e' stata fatta anche se nel frattempo la
/// configurazione e' cambiata.
struct Exchange: Identifiable, Codable, Hashable, Sendable {

    struct Usage: Codable, Hashable, Sendable {
        var promptTokens: Int?
        var completionTokens: Int?
        var totalTokens: Int?

        var isEmpty: Bool { promptTokens == nil && completionTokens == nil && totalTokens == nil }
    }

    struct FailureSnapshot: Codable, Hashable, Sendable {
        var title: String
        var message: String
    }

    var id: UUID
    var createdAt: Date
    /// I turni della stessa conversazione condividono il thread.
    var threadID: UUID
    var transcript: String
    var answer: String
    /// Il ragionamento del modello, quando il provider lo espone.
    var reasoning: String?
    var providerID: UUID
    var providerName: String
    var model: String
    var duration: TimeInterval
    var usage: Usage?
    var failure: FailureSnapshot?
    /// Le fonti consultate, se il modello ha cercato sul web.
    var sources: [SearchResult]

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        threadID: UUID = UUID(),
        transcript: String,
        answer: String = "",
        reasoning: String? = nil,
        providerID: UUID,
        providerName: String,
        model: String,
        duration: TimeInterval = 0,
        usage: Usage? = nil,
        failure: FailureSnapshot? = nil,
        sources: [SearchResult] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.threadID = threadID
        self.transcript = transcript
        self.answer = answer
        self.reasoning = reasoning
        self.providerID = providerID
        self.providerName = providerName
        self.model = model
        self.duration = duration
        self.usage = usage
        self.failure = failure
        self.sources = sources
    }

    var isComplete: Bool { !answer.isEmpty }

    /// Un estratto per l'elenco dello storico.
    var preview: String {
        let source = answer.isEmpty ? transcript : answer
        let flattened = source
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flattened.count <= 140 ? flattened : String(flattened.prefix(140)) + "…"
    }
}
