import Foundation

/// Parla con qualunque endpoint che usi il dialetto di OpenAI.
///
/// Non c'e' codice specifico per OpenRouter, Groq o Ollama: cambiano l'indirizzo,
/// il modello e a volte un paio di header, ma la conversazione e' sempre la
/// stessa. E' il motivo per cui Hana puo' funzionare con tutti senza conoscerli.
@MainActor
final class OpenAICompatibleClient: LLMClient {

    /// Oltre questo tempo senza il primo byte, si considera un guasto.
    private static let requestTimeout: TimeInterval = 120
    private static let probeTimeout: TimeInterval = 12

    private let provider: ProviderConfig
    private let keychain: any SecretStoring
    private let session: URLSession

    init(provider: ProviderConfig, keychain: any SecretStoring, session: URLSession? = nil) {
        self.provider = provider
        self.keychain = keychain
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = Self.requestTimeout
            configuration.timeoutIntervalForResource = 600
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: - Conversazione

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<LLMDelta, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor [weak self] in
                guard let self else {
                    continuation.finish()
                    return
                }
                do {
                    try await self.runStream(request, into: continuation)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: LLMError.network(URLError(.cancelled)))
                } catch let error as LLMError {
                    continuation.finish(throwing: error)
                } catch let error as URLError {
                    continuation.finish(throwing: LLMError.network(error))
                } catch {
                    continuation.finish(throwing: LLMError.decoding(error.localizedDescription))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func runStream(
        _ request: LLMRequest,
        into continuation: AsyncThrowingStream<LLMDelta, Error>.Continuation
    ) async throws {
        let urlRequest = try makeChatRequest(request)

        let (bytes, response) = try await session.bytes(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.network(URLError(.badServerResponse))
        }

        guard (200..<300).contains(http.statusCode) else {
            // Il corpo di un errore e' piccolo: si legge tutto per poter dire
            // qualcosa di preciso invece del solo codice.
            var body = Data()
            for try await byte in bytes {
                body.append(byte)
                if body.count > 64_000 { break }
            }
            throw LLMError.fromStatus(
                http.statusCode,
                message: OpenAIPayload.errorMessage(from: body),
                retryAfter: Self.retryAfter(from: http)
            )
        }

        var parser = SSEParser()
        var line = Data()
        var producedAnything = false

        for try await byte in bytes {
            try Task.checkCancellation()

            line.append(byte)
            // Il parser lavora su eventi completi: gli si passa una riga per
            // volta, cosi' non si accumula l'intera risposta in memoria.
            guard byte == 0x0A else { continue }

            for event in parser.feed(line) {
                if event.isDone {
                    return
                }
                if let delta = Self.decode(event) {
                    producedAnything = producedAnything || !delta.content.isEmpty || !delta.toolCalls.isEmpty
                    continuation.yield(delta)
                }
            }
            line.removeAll(keepingCapacity: true)
        }

        // Coda finale: alcuni server chiudono senza riga vuota.
        for event in parser.finish() where !event.isDone {
            if let delta = Self.decode(event) {
                producedAnything = producedAnything || !delta.content.isEmpty || !delta.toolCalls.isEmpty
                continuation.yield(delta)
            }
        }

        if !producedAnything {
            throw LLMError.emptyResponse
        }
    }

    private func makeChatRequest(_ request: LLMRequest) throws -> URLRequest {
        guard let url = provider.chatCompletionsURL else {
            throw LLMError.invalidURL(provider.baseURL)
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        urlRequest.timeoutInterval = Self.requestTimeout

        try authorize(&urlRequest)
        // Prima gli header del provider, poi quelli della richiesta: cosi' una
        // richiesta puo' sempre correggere la configurazione.
        for (name, value) in provider.extraHeaders {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        for (name, value) in request.extraHeaders {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        if provider.isOpenCodeGo {
            urlRequest.setValue("Hana/1.0", forHTTPHeaderField: "User-Agent")
            urlRequest.setValue(request.conversationID.uuidString, forHTTPHeaderField: "x-opencode-session")
        }

        urlRequest.httpBody = try JSONEncoder().encode(OpenAIPayload.ChatRequest(request: request))
        return urlRequest
    }

    // MARK: - Elenco dei modelli

    func listModels() async throws -> [String] {
        guard let url = provider.modelsURL else {
            throw LLMError.invalidURL(provider.baseURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = Self.probeTimeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        try authorize(&request)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw LLMError.network(URLError(.badServerResponse))
            }
            guard (200..<300).contains(http.statusCode) else {
                throw LLMError.fromStatus(http.statusCode, message: OpenAIPayload.errorMessage(from: data))
            }
            let list = try JSONDecoder().decode(OpenAIPayload.ModelList.self, from: data)
            return (list.data ?? []).map(\.id).sorted()
        } catch let error as LLMError {
            throw error
        } catch let error as URLError {
            throw LLMError.network(error)
        } catch {
            throw LLMError.decoding(error.localizedDescription)
        }
    }

    // MARK: - Verifica

    func probe() async -> ConnectionReport {
        guard provider.isConfigured else {
            return .failure(LLMError.notConfigured)
        }
        if provider.requiresKey, keychain.secret(for: provider.keychainAccount)?.isEmpty != false {
            return .failure(LLMError.missingAPIKey)
        }

        let started = Date()
        do {
            if provider.isOpenCodeGo {
                let request = LLMRequest(messages: [.user("Rispondi con OK.")], model: provider.model, maxTokens: 32)
                for try await _ in stream(request) {}
                let latency = Date().timeIntervalSince(started)
                return .success("Connessione riuscita", detail: String(format: "Il modello ha risposto in %.0f ms", latency * 1000), latency: latency, modelCount: nil)
            }
            let models = try await listModels()
            let latency = Date().timeIntervalSince(started)
            let detail = String(format: "Risposta in %.0f ms · %d modelli disponibili", latency * 1000, models.count)

            if !provider.model.isEmpty, !models.isEmpty, !models.contains(provider.model) {
                // Non e' un guasto: molti provider elencano solo una parte dei
                // modelli, o accettano nomi che non compaiono nell'elenco.
                return ConnectionReport(
                    outcome: .warning,
                    headline: "Connessione riuscita",
                    detail: detail + " · «\(provider.model)» non compare nell'elenco",
                    suggestion: "Se il modello non risponde, scegline un altro dall'elenco.",
                    latency: latency,
                    modelCount: models.count
                )
            }

            return .success("Connessione riuscita", detail: detail, latency: latency, modelCount: models.count)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Utilità

    private func authorize(_ request: inout URLRequest) throws {
        let key = keychain.secret(for: provider.keychainAccount)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let key, !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            return
        }

        // I server locali (Ollama, LM Studio) non vogliono chiavi.
        if provider.requiresKey {
            throw LLMError.missingAPIKey
        }
    }

    private static func decode(_ event: SSEParser.Event) -> LLMDelta? {
        guard !event.data.isEmpty, let data = event.data.data(using: .utf8) else { return nil }
        guard let chunk = try? JSONDecoder().decode(OpenAIPayload.ChatChunk.self, from: data) else {
            return nil
        }

        var delta = LLMDelta()
        for choice in chunk.choices ?? [] {
            delta.content += choice.delta?.content ?? ""
            delta.reasoning += choice.delta?.reasoning ?? choice.delta?.reasoningContent ?? ""
            for piece in choice.delta?.toolCalls ?? [] {
                delta.toolCalls.append(piece.chunk)
            }
        }
        delta.usage = chunk.usage

        return delta.isEmpty ? nil : delta
    }

    private static func retryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let value = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
        if let seconds = TimeInterval(value) { return seconds }
        return nil
    }
}
