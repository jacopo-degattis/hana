import Foundation

/// Le forme che usa il dialetto di OpenAI, quelle che servono davvero.
///
/// Non c'e' una risposta completa perche' Hana non la usa mai: chiede sempre lo
/// streaming, e legge solo i pezzi.
nonisolated enum OpenAIPayload {

    // MARK: - Richiesta

    struct ChatRequest: Encodable {
        var model: String
        var messages: [ChatMessage]
        var stream: Bool
        var temperature: Double?
        var maxTokens: Int?
        var streamOptions: StreamOptions?
        var tools: [Tool]?
        var toolChoice: String?

        enum CodingKeys: String, CodingKey {
            case model
            case messages
            case stream
            case temperature
            case maxTokens = "max_tokens"
            case streamOptions = "stream_options"
            case tools
            case toolChoice = "tool_choice"
        }

        struct StreamOptions: Encodable {
            /// Chiede al provider di mandare anche il conteggio dei token
            /// nell'ultimo pezzo: cosi' si sa quanto e' costata la risposta.
            var includeUsage = true

            enum CodingKeys: String, CodingKey {
                case includeUsage = "include_usage"
            }
        }

        init(request: LLMRequest) {
            self.model = request.model
            self.messages = request.messages
            self.stream = true
            self.temperature = request.temperature
            self.maxTokens = request.maxTokens
            self.streamOptions = StreamOptions()

            if request.tools.isEmpty {
                self.tools = nil
                self.toolChoice = nil
            } else {
                self.tools = request.tools.map(Tool.init)
                // "auto": il modello decide se gli serve. Imporlo lo farebbe
                // cercare anche quando sa gia' rispondere.
                self.toolChoice = "auto"
            }
        }
    }

    /// La descrizione di uno strumento nella forma che il modello si aspetta.
    struct Tool: Encodable {
        var type = "function"
        var function: Function

        struct Function: Encodable {
            var name: String
            var description: String
            var parameters: Parameters
        }

        /// Uno schema JSON minimo: un oggetto con un parametro di testo
        /// obbligatorio. E' tutto quello che serve a una ricerca.
        struct Parameters: Encodable {
            var type = "object"
            var properties: [String: Property]
            var required: [String]

            struct Property: Encodable {
                var type: String
                var description: String
            }
        }

        init(_ definition: ToolDefinition) {
            self.function = Function(
                name: definition.name,
                description: definition.description,
                parameters: Parameters(
                    properties: [
                        definition.parameterName: Parameters.Property(
                            type: "string",
                            description: definition.parameterDescription
                        )
                    ],
                    required: [definition.parameterName]
                )
            )
        }
    }

    // MARK: - Streaming

    struct ChatChunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable {
                var role: String?
                var content: String?
                /// OpenRouter e DeepSeek espongono il ragionamento con nomi diversi.
                var reasoning: String?
                var reasoningContent: String?
                var toolCalls: [ToolCallPiece]?

                enum CodingKeys: String, CodingKey {
                    case role
                    case content
                    case reasoning
                    case reasoningContent = "reasoning_content"
                    case toolCalls = "tool_calls"
                }
            }

            var delta: Delta?
            var finishReason: String?

            enum CodingKeys: String, CodingKey {
                case delta
                case finishReason = "finish_reason"
            }
        }

        var id: String?
        var model: String?
        var choices: [Choice]?
        var usage: TokenUsage?
    }

    /// Un pezzo di tool call come arriva sul filo: nome e argomenti possono
    /// essere entrambi assenti, e gli argomenti arrivano spezzati.
    struct ToolCallPiece: Decodable {
        var index: Int?
        var id: String?
        var function: Function?

        struct Function: Decodable {
            var name: String?
            var arguments: String?
        }

        var chunk: ToolCallChunk {
            ToolCallChunk(
                index: index ?? 0,
                id: id,
                name: function?.name,
                arguments: function?.arguments ?? ""
            )
        }
    }

    // MARK: - Elenco dei modelli

    struct ModelList: Decodable {
        struct Model: Decodable {
            var id: String
        }
        var data: [Model]?
    }

    // MARK: - Errore

    /// Gli errori hanno una forma abbastanza stabile fra i provider, ma non
    /// sempre: si prova prima quella strutturata, poi si ripiega sul testo.
    struct ErrorEnvelope: Decodable {
        struct Details: Decodable {
            var message: String?
            var type: String?
            var code: String?
        }
        var error: Details?
        var message: String?
    }

    /// Estrae il messaggio piu' utile da un corpo di errore, qualunque forma abbia.
    static func errorMessage(from data: Data) -> String? {
        if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data) {
            if let message = envelope.error?.message, !message.isEmpty { return message }
            if let message = envelope.message, !message.isEmpty { return message }
        }
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let text, !text.isEmpty else { return nil }
        // Un corpo HTML significherebbe che l'indirizzo non punta a un'API:
        // incollarlo nella tendina sarebbe solo rumore.
        return text.count > 400 ? String(text.prefix(400)) + "…" : text
    }
}
