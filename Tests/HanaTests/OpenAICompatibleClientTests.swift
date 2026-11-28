import Foundation
import Testing
@testable import Hana

/// Un finto server HTTP, montato dentro `URLSession`.
///
/// Serve a provare il client senza rete e senza un provider vero: si decide in
/// anticipo cosa rispondere, e si verifica cosa Hana ne fa.
nonisolated final class StubURLProtocol: URLProtocol {

    struct Response {
        var status: Int = 200
        var headers: [String: String] = [:]
        /// I pezzi che il server manderebbe, uno dopo l'altro.
        var chunks: [Data] = []
        /// Errore di trasporto, per simulare un host irraggiungibile.
        var error: Error?
    }

    private static let lock = NSLock()
    /// Le risposte sono indicizzate per host: due suite che girano in parallelo
    /// (OpenAI e Brave) non si pestano i piedi.
    nonisolated(unsafe) private static var stubs: [String: Response] = [:]
    nonisolated(unsafe) private static var captured: [String: [Captured]] = [:]

    /// Una richiesta arrivata al finto server.
    ///
    /// Il corpo si legge qui e non dal `URLRequest` perche' `URLSession` lo
    /// trasforma in un flusso prima di consegnarlo: `httpBody` sarebbe `nil`.
    struct Captured {
        var request: URLRequest
        var body: Data?
    }

    static func set(host: String = defaultHost, _ response: Response) {
        lock.lock()
        stubs[host] = response
        captured[host] = []
        lock.unlock()
    }

    /// Le richieste arrivate all'host predefinito.
    static var requests: [Captured] { requests(for: defaultHost) }

    static func requests(for host: String = defaultHost) -> [Captured] {
        lock.lock()
        defer { lock.unlock() }
        return captured[host] ?? []
    }

    static let defaultHost = "example.com"

    private static func take(for host: String) -> Response? {
        lock.lock()
        defer { lock.unlock() }
        return stubs[host]
    }

    private static func record(_ request: URLRequest, body: Data?, host: String) {
        lock.lock()
        captured[host, default: []].append(Captured(request: request, body: body))
        lock.unlock()
    }

    private static func readBody(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }

        stream.open()
        defer { stream.close() }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }

    // MARK: - URLProtocol

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? Self.defaultHost
        Self.record(request, body: Self.readBody(of: request), host: host)

        guard let stub = Self.take(for: host) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }

        if let error = stub.error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }

        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: stub.status,
            httpVersion: "HTTP/1.1",
            headerFields: stub.headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)

        for chunk in stub.chunks {
            client?.urlProtocol(self, didLoad: chunk)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Un client puntato sul finto server.
@MainActor
private func makeClient(
    baseURL: String = "https://example.com/v1",
    model: String = "modello",
    requiresKey: Bool = false,
    key: String? = nil
) -> (OpenAICompatibleClient, ProviderConfig) {
    var provider = ProviderConfig(
        name: "Prova",
        presetID: "custom",
        baseURL: baseURL,
        model: model,
        requiresKey: requiresKey
    )
    provider.extraHeaders = [:]

    let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
    let keychain = InMemorySecretStore()
    if let key {
        try? keychain.setSecret(key, for: provider.keychainAccount)
    }
    _ = defaults

    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    let session = URLSession(configuration: configuration)

    return (OpenAICompatibleClient(provider: provider, keychain: keychain, session: session), provider)
}

private func sse(_ payloads: [String], terminator: String? = "[DONE]") -> [Data] {
    var chunks = payloads.map { Data("data: \($0)\n\n".utf8) }
    if let terminator {
        chunks.append(Data("data: \(terminator)\n\n".utf8))
    }
    return chunks
}

private func contentChunk(_ text: String) -> String {
    """
    {"id":"x","model":"modello","choices":[{"index":0,"delta":{"content":"\(text)"}}]}
    """
}

@Suite("Client compatibile OpenAI", .serialized)
@MainActor
struct OpenAICompatibleClientTests {

    @Test("Un flusso riuscito produce i pezzi nell'ordine giusto")
    func successfulStream() async throws {
        StubURLProtocol.set(.init(chunks: sse([
            contentChunk("Ciao"),
            contentChunk(" come"),
            contentChunk(" stai?"),
        ])))

        let (client, _) = makeClient()
        var answer = ""
        for try await delta in client.stream(.init(messages: [.user("ciao")], model: "modello")) {
            answer += delta.content
        }
        #expect(answer == "Ciao come stai?")
    }

    @Test("Il ragionamento viene letto da entrambi i nomi usati dai provider")
    func reasoningIsRead() async throws {
        StubURLProtocol.set(.init(chunks: sse([
            #"{"choices":[{"delta":{"reasoning":"penso"}}]}"#,
            #"{"choices":[{"delta":{"reasoning_content":" ancora"}}]}"#,
            contentChunk("Ecco."),
        ])))

        let (client, _) = makeClient()
        var reasoning = ""
        var answer = ""
        for try await delta in client.stream(.init(messages: [.user("ciao")], model: "modello")) {
            reasoning += delta.reasoning
            answer += delta.content
        }
        #expect(reasoning == "penso ancora")
        #expect(answer == "Ecco.")
    }

    @Test("Il conteggio dei token viene raccolto")
    func usageIsCollected() async throws {
        StubURLProtocol.set(.init(chunks: sse([
            contentChunk("Fatto."),
            #"{"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":2,"total_tokens":12}}"#,
        ])))

        let (client, _) = makeClient()
        var usage: TokenUsage?
        for try await delta in client.stream(.init(messages: [.user("ciao")], model: "modello")) {
            if let reported = delta.usage { usage = reported }
        }
        #expect(usage?.totalTokens == 12)
        #expect(usage?.asExchangeUsage.completionTokens == 2)
    }

    @Test("La richiesta e' una POST in streaming con il modello giusto")
    func requestShape() async throws {
        StubURLProtocol.set(.init(chunks: sse([contentChunk("ok")])))

        let (client, _) = makeClient(model: "il-mio-modello")
        for try await _ in client.stream(.init(messages: [.user("ciao")], model: "il-mio-modello")) {}

        let captured = try #require(StubURLProtocol.requests.first)
        #expect(captured.request.httpMethod == "POST")
        #expect(captured.request.url?.absoluteString == "https://example.com/v1/chat/completions")
        #expect(captured.request.value(forHTTPHeaderField: "Accept") == "text/event-stream")

        let body = try #require(captured.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == "il-mio-modello")
        #expect(json["stream"] as? Bool == true)
    }

    @Test("La chiave viene mandata come Bearer")
    func authorizationHeader() async throws {
        StubURLProtocol.set(.init(chunks: sse([contentChunk("ok")])))

        let (client, _) = makeClient(requiresKey: true, key: "segreto-123")
        for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}

        let captured = try #require(StubURLProtocol.requests.first)
        #expect(captured.request.value(forHTTPHeaderField: "Authorization") == "Bearer segreto-123")
    }

    @Test("Senza chiave, un provider che la richiede si ferma subito")
    func missingKeyFailsFast() async throws {
        StubURLProtocol.set(.init(chunks: []))

        let (client, _) = makeClient(requiresKey: true, key: nil)
        await #expect(throws: LLMError.missingAPIKey) {
            for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}
        }
        // Non deve nemmeno aver provato a contattare il server.
        #expect(StubURLProtocol.requests.isEmpty)
    }

    @Test("Un 401 diventa un errore con il messaggio del server")
    func unauthorizedIsMapped() async throws {
        StubURLProtocol.set(.init(
            status: 401,
            chunks: [Data(#"{"error":{"message":"Chiave scaduta."}}"#.utf8)]
        ))

        let (client, _) = makeClient()
        do {
            for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}
            Issue.record("doveva fallire")
        } catch let error as LLMError {
            #expect(error == .unauthorized("Chiave scaduta."))
            #expect(error.recoverySuggestion != nil)
        }
    }

    @Test("Un 429 porta con se' il tempo di attesa")
    func rateLimitKeepsRetryAfter() async throws {
        StubURLProtocol.set(.init(
            status: 429,
            headers: ["Retry-After": "12"],
            chunks: [Data(#"{"error":{"message":"Troppe richieste."}}"#.utf8)]
        ))

        let (client, _) = makeClient()
        do {
            for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}
            Issue.record("doveva fallire")
        } catch let error as LLMError {
            #expect(error == .rateLimited(retryAfter: 12))
            #expect(error.isRetryable)
        }
    }

    @Test("Un 500 e' considerato riprovabile")
    func serverErrorIsRetryable() async throws {
        StubURLProtocol.set(.init(status: 500, chunks: [Data(#"{"error":{"message":"guasto"}}"#.utf8)]))

        let (client, _) = makeClient()
        do {
            for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}
            Issue.record("doveva fallire")
        } catch let error as LLMError {
            #expect(error == .serverError(status: 500, message: "guasto"))
            #expect(error.isRetryable)
        }
    }

    @Test("Un host irraggiungibile diventa un errore di rete leggibile")
    func networkFailureIsMapped() async throws {
        StubURLProtocol.set(.init(error: URLError(.cannotConnectToHost)))

        let (client, _) = makeClient()
        do {
            for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}
            Issue.record("doveva fallire")
        } catch let error as LLMError {
            guard case .network(let underlying) = error else {
                Issue.record("atteso un errore di rete, arrivato \(error)")
                return
            }
            #expect(underlying.code == .cannotConnectToHost)
            #expect(error.recoverySuggestion?.contains("server locale") == true)
        }
    }

    @Test("Un flusso senza contenuto e' un errore, non una risposta vuota")
    func emptyStreamIsAnError() async throws {
        StubURLProtocol.set(.init(chunks: sse([], terminator: nil)))

        let (client, _) = makeClient()
        await #expect(throws: LLMError.emptyResponse) {
            for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}
        }
    }

    @Test("Un pezzo illeggibile viene saltato senza interrompere il flusso")
    func malformedChunkIsSkipped() async throws {
        StubURLProtocol.set(.init(chunks: sse([
            "questo non e' JSON",
            contentChunk("Va"),
            contentChunk(" bene."),
        ])))

        let (client, _) = makeClient()
        var answer = ""
        for try await delta in client.stream(.init(messages: [.user("ciao")], model: "modello")) {
            answer += delta.content
        }
        #expect(answer == "Va bene.")
    }

    @Test("L'elenco dei modelli viene letto e ordinato")
    func modelList() async throws {
        StubURLProtocol.set(.init(chunks: [Data(#"{"data":[{"id":"zeta"},{"id":"alfa"}]}"#.utf8)]))

        let (client, _) = makeClient()
        let models = try await client.listModels()
        #expect(models == ["alfa", "zeta"])
    }

    @Test("La verifica segnala quando il modello non compare nell'elenco")
    func probeWarnsAboutUnknownModel() async throws {
        StubURLProtocol.set(.init(chunks: [Data(#"{"data":[{"id":"altro"}]}"#.utf8)]))

        let (client, _) = makeClient(model: "il-mio-modello")
        let report = await client.probe()
        #expect(report.outcome == .warning)
        #expect(report.detail?.contains("non compare") == true)
    }

    @Test("La verifica riesce quando il modello c'e'")
    func probeSucceeds() async throws {
        StubURLProtocol.set(.init(chunks: [Data(#"{"data":[{"id":"il-mio-modello"}]}"#.utf8)]))

        let (client, _) = makeClient(model: "il-mio-modello")
        let report = await client.probe()
        #expect(report.outcome == .success)
        #expect(report.modelCount == 1)
        #expect(report.latency != nil)
    }

    @Test("La verifica fallisce con un guasto di rete")
    func probeFailsOnNetworkError() async throws {
        StubURLProtocol.set(.init(error: URLError(.notConnectedToInternet)))

        let (client, _) = makeClient()
        let report = await client.probe()
        #expect(report.outcome == .failure)
        #expect(report.suggestion?.contains("internet") == true)
    }

    @Test("Gli header extra del provider finiscono nella richiesta")
    func extraHeadersAreSent() async throws {
        StubURLProtocol.set(.init(chunks: sse([contentChunk("ok")])))

        var provider = ProviderConfig(
            name: "Prova",
            presetID: "custom",
            baseURL: "https://example.com/v1",
            model: "modello",
            requiresKey: false
        )
        provider.extraHeaders = ["X-Title": "Hana"]

        let keychain = InMemorySecretStore()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = OpenAICompatibleClient(
            provider: provider,
            keychain: keychain,
            session: URLSession(configuration: configuration)
        )

        for try await _ in client.stream(.init(messages: [.user("ciao")], model: "modello")) {}

        let captured = try #require(StubURLProtocol.requests.first)
        #expect(captured.request.value(forHTTPHeaderField: "X-Title") == "Hana")
    }

    @Test("OpenCode Go identifica Hana e conserva la sessione tra richieste")
    func openCodeSessionHeaders() async throws {
        StubURLProtocol.set(host: "opencode.ai", .init(chunks: sse([contentChunk("ok")])))
        var provider = ProviderConfig(preset: try #require(ProviderPreset.preset(id: "opencode")))
        // Anche un preset OpenAI con indirizzo Go deve inviare gli header.
        provider.presetID = "openai"
        let keychain = InMemorySecretStore()
        try keychain.setSecret("test-key", for: provider.keychainAccount)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = OpenAICompatibleClient(provider: provider, keychain: keychain, session: URLSession(configuration: configuration))
        let conversationID = UUID()
        let request = LLMRequest(messages: [.user("ciao")], model: provider.model, conversationID: conversationID)
        for _ in 0..<2 {
            for try await _ in client.stream(request) {}
        }
        let captured = StubURLProtocol.requests(for: "opencode.ai")
        #expect(captured.count == 2)
        for item in captured {
            #expect(item.request.value(forHTTPHeaderField: "x-opencode-session") == conversationID.uuidString)
            #expect(item.request.value(forHTTPHeaderField: "User-Agent") == "Hana/1.0")
            #expect(item.request.url?.path == "/inference/go/openai/v1/chat/completions")
        }
    }
}
