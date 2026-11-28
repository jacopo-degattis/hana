import Foundation

/// Un messaggio della conversazione, nel formato che parlano tutti gli endpoint
/// compatibili con OpenAI.
nonisolated struct ChatMessage: Codable, Hashable, Sendable {

    enum Role: String, Codable, Sendable {
        case system
        case user
        case assistant
        /// Il risultato di uno strumento, rimandato al modello.
        case tool
    }

    var role: Role
    var content: String
    /// Presente nei messaggi dell'assistente che chiedono uno strumento.
    var toolCalls: [ToolCall]?
    /// Presente nei messaggi che riportano il risultato di uno strumento.
    var toolCallID: String?

    enum CodingKeys: String, CodingKey {
        case role
        case content
        case toolCalls = "tool_calls"
        case toolCallID = "tool_call_id"
    }

    init(role: Role, content: String, toolCalls: [ToolCall]? = nil, toolCallID: String? = nil) {
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
    }

    static func system(_ content: String) -> ChatMessage { .init(role: .system, content: content) }
    static func user(_ content: String) -> ChatMessage { .init(role: .user, content: content) }
    static func assistant(_ content: String) -> ChatMessage { .init(role: .assistant, content: content) }

    /// Il messaggio con cui il modello chiede di usare uno o piu' strumenti.
    static func assistant(toolCalls: [ToolCall]) -> ChatMessage {
        .init(role: .assistant, content: "", toolCalls: toolCalls)
    }

    /// Il risultato di uno strumento, da rimettere nella conversazione.
    static func toolResult(_ content: String, for callID: String) -> ChatMessage {
        .init(role: .tool, content: content, toolCallID: callID)
    }
}

/// Tutto quello che serve per chiedere una risposta.
nonisolated struct LLMRequest: Sendable {
    var messages: [ChatMessage]
    var model: String
    var temperature: Double
    var maxTokens: Int?
    /// Header aggiuntivi per provider che ne vogliono di propri.
    var extraHeaders: [String: String]
    /// Identificativo stabile per i turni della stessa conversazione.
    var conversationID: UUID
    /// Strumenti che il modello puo' chiedere di usare. Vuoto: nessuno.
    var tools: [ToolDefinition]

    init(
        messages: [ChatMessage],
        model: String,
        temperature: Double = 0.7,
        maxTokens: Int? = nil,
        extraHeaders: [String: String] = [:],
        conversationID: UUID = UUID(),
        tools: [ToolDefinition] = []
    ) {
        self.messages = messages
        self.model = model
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.extraHeaders = extraHeaders
        self.conversationID = conversationID
        self.tools = tools
    }
}

/// Un pezzo di risposta in arrivo.
nonisolated struct LLMDelta: Sendable, Equatable {
    /// Testo da aggiungere alla risposta.
    var content: String = ""
    /// Testo da aggiungere al ragionamento, se il provider lo espone.
    var reasoning: String = ""
    /// Pezzi di una richiesta di strumento, da ricomporre.
    var toolCalls: [ToolCallChunk] = []
    /// Consumo di token, di solito solo nell'ultimo pezzo.
    var usage: TokenUsage?

    var isEmpty: Bool {
        content.isEmpty && reasoning.isEmpty && toolCalls.isEmpty && usage == nil
    }
}

nonisolated struct TokenUsage: Codable, Hashable, Sendable {
    var promptTokens: Int?
    var completionTokens: Int?
    var totalTokens: Int?

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }

    var asExchangeUsage: Exchange.Usage {
        Exchange.Usage(
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            totalTokens: totalTokens
        )
    }
}

/// Cosa Hana si aspetta da un modello.
///
/// Esiste come protocollo per due ragioni: il modello di Apple che gira sul Mac
/// non parla HTTP, e i test possono sostituirlo con qualcosa che risponde a
/// comando.
@MainActor
protocol LLMClient: AnyObject {

    /// Manda la richiesta e restituisce i pezzi di risposta man mano che arrivano.
    func stream(_ request: LLMRequest) -> AsyncThrowingStream<LLMDelta, Error>

    /// L'elenco dei modelli disponibili, se il provider lo espone.
    func listModels() async throws -> [String]

    /// Prova la connessione e racconta com'e' andata.
    func probe() async -> ConnectionReport
}

/// L'esito di una verifica di connessione, in una forma che si possa mostrare.
nonisolated struct ConnectionReport: Sendable, Equatable {

    enum Outcome: Sendable, Equatable {
        case success
        case failure
        case warning
    }

    var outcome: Outcome
    var headline: String
    var detail: String?
    var suggestion: String?
    /// Quanto ci ha messo a rispondere.
    var latency: TimeInterval?
    /// Quanti modelli ha elencato, se la verifica li ha chiesti.
    var modelCount: Int?
    /// Il codice HTTP, quando c'e' stato.
    var status: Int?

    static func success(
        _ headline: String,
        detail: String? = nil,
        latency: TimeInterval? = nil,
        modelCount: Int? = nil
    ) -> ConnectionReport {
        ConnectionReport(
            outcome: .success,
            headline: headline,
            detail: detail,
            latency: latency,
            modelCount: modelCount
        )
    }

    static func failure(_ error: Error) -> ConnectionReport {
        let localized = error as? LocalizedError
        return ConnectionReport(
            outcome: .failure,
            headline: localized?.errorDescription ?? error.localizedDescription,
            suggestion: localized?.recoverySuggestion
        )
    }

    static func warning(_ headline: String, suggestion: String?) -> ConnectionReport {
        ConnectionReport(outcome: .warning, headline: headline, suggestion: suggestion)
    }
}
