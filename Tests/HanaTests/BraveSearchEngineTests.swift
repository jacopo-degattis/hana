import Foundation
import Testing
@testable import Hana

@Suite("Motore Brave", .serialized)
@MainActor
struct BraveSearchEngineTests {

    private let braveHost = "api.search.brave.com"

    private func makeEngine(key: String? = "BSA-chiave-di-prova") -> BraveSearchEngine {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return BraveSearchEngine(key: key, session: URLSession(configuration: configuration))
    }

    private func braveReply(_ items: [(String, String, String)]) -> Data {
        let results = items.map { title, url, description in
            """
            {"title":"\(title)","url":"\(url)","description":"\(description)"}
            """
        }
        return Data("""
        {"type":"search","web":{"type":"search","results":[\(results.joined(separator: ","))]}}
        """.utf8)
    }

    @Test("I risultati si leggono")
    func parsesResults() async throws {
        StubURLProtocol.set(host: braveHost, .init(chunks: [braveReply([
            ("Ollama — GitHub", "https://github.com/ollama/ollama", "Il repository principale."),
            ("Ollama — sito", "https://ollama.com", "Scarica Ollama."),
        ])]))

        let results = try await makeEngine().search("ollama", limit: 5)

        #expect(results.count == 2)
        #expect(results[0].title == "Ollama — GitHub")
        #expect(results[0].url == "https://github.com/ollama/ollama")
        #expect(results[0].snippet == "Il repository principale.")
    }

    /// Brave evidenzia le parole cercate con dei tag e usa entità HTML: se
    /// finissero nel prompt, il modello leggerebbe `<strong>` e `&amp;`.
    @Test("I tag e le entità HTML vengono ripuliti")
    func cleansHTML() async throws {
        StubURLProtocol.set(host: braveHost, .init(chunks: [braveReply([
            ("Titolo", "https://example.com", "<strong>Ollama</strong> &amp; &quot;Gemma&quot; &#39;ok&#39;"),
        ])]))

        let results = try await makeEngine().search("ollama", limit: 5)

        #expect(results[0].snippet == "Ollama & \"Gemma\" 'ok'")
    }

    @Test("La chiave va nell'header che vuole Brave")
    func authorizationHeader() async throws {
        StubURLProtocol.set(host: braveHost, .init(chunks: [braveReply([("A", "https://a.example", "x")])]))

        _ = try await makeEngine(key: "BSA-segreta").search("prova", limit: 3)

        let captured = try #require(StubURLProtocol.requests(for: braveHost).first)
        #expect(captured.request.value(forHTTPHeaderField: "X-Subscription-Token") == "BSA-segreta")
        #expect(captured.request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test("La richiesta porta la domanda e il numero di risultati")
    func requestParameters() async throws {
        StubURLProtocol.set(host: braveHost, .init(chunks: [braveReply([("A", "https://a.example", "x")])]))

        _ = try await makeEngine().search("prezzo dell'oro", limit: 7)

        let url = try #require(StubURLProtocol.requests(for: braveHost).first?.request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = components.queryItems ?? []

        #expect(components.host == "api.search.brave.com")
        #expect(components.path == "/res/v1/web/search")
        #expect(items.first { $0.name == "q" }?.value == "prezzo dell'oro")
        #expect(items.first { $0.name == "count" }?.value == "7")
    }

    @Test("Il numero di risultati resta nei limiti di Brave")
    func resultCountIsClamped() async throws {
        StubURLProtocol.set(host: braveHost, .init(chunks: [braveReply([("A", "https://a.example", "x")])]))

        _ = try await makeEngine().search("prova", limit: 50)

        let url = try #require(StubURLProtocol.requests(for: braveHost).first?.request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        // Brave accetta al massimo 20 per richiesta.
        #expect(components.queryItems?.first { $0.name == "count" }?.value == "20")
    }

    @Test("Senza chiave si ferma prima di chiamare")
    func missingKeyFailsFast() async {
        StubURLProtocol.set(host: braveHost, .init(chunks: []))

        await #expect(throws: SearchError.missingKey) {
            _ = try await makeEngine(key: nil).search("prova", limit: 3)
        }
        #expect(StubURLProtocol.requests(for: braveHost).isEmpty)
    }

    @Test("Una chiave non valida diventa un errore leggibile")
    func unauthorized() async {
        StubURLProtocol.set(host: braveHost, .init(status: 401, chunks: [Data(#"{"error":{"detail":"invalid key"}}"#.utf8)]))

        do {
            _ = try await makeEngine().search("prova", limit: 3)
            Issue.record("doveva fallire")
        } catch let error as SearchError {
            #expect(error == .unauthorized)
            #expect(error.recoverySuggestion?.contains("scaduta") == true)
        } catch {
            Issue.record("errore inatteso: \(error)")
        }
    }

    @Test("Il limite mensile esaurito e' un 429, non un guasto")
    func quotaExceeded() async {
        StubURLProtocol.set(host: braveHost, .init(status: 429, chunks: [Data(#"{"error":{"detail":"quota"}}"#.utf8)]))

        let report = await makeEngine().probe()
        #expect(report.outcome == .warning)
        #expect(report.headline.contains("esaurito"))
    }

    @Test("Un guasto di rete viene riportato")
    func networkFailure() async {
        StubURLProtocol.set(host: braveHost, .init(error: URLError(.notConnectedToInternet)))

        do {
            _ = try await makeEngine().search("prova", limit: 3)
            Issue.record("doveva fallire")
        } catch let error as SearchError {
            guard case .network = error else {
                Issue.record("atteso un errore di rete, arrivato \(error)")
                return
            }
        } catch {
            Issue.record("errore inatteso: \(error)")
        }
    }

    @Test("Una verifica riuscita riporta latenza e numero di risultati")
    func probeSucceeds() async {
        StubURLProtocol.set(host: braveHost, .init(chunks: [braveReply([("A", "https://a.example", "x")])]))

        let report = await makeEngine().probe()
        #expect(report.outcome == .success)
        #expect(report.modelCount == 1)
    }

    @Test("Ogni motore ha il suo posto nel Portachiavi")
    func keychainAccountsAreDistinct() {
        #expect(SearchEngineKind.brave.keychainAccount == BraveSearchEngine.keychainAccount)
        #expect(SearchEngineKind.tavily.keychainAccount == TavilySearchEngine.keychainAccount)
        #expect(SearchEngineKind.brave.keychainAccount != SearchEngineKind.tavily.keychainAccount)
        #expect(SearchEngineKind.searxng.keychainAccount == nil)
    }
}

@Suite("Il modello sa di poter cercare", .serialized)
@MainActor
struct SearchAwarenessTests {

    private func makeCoordinator(searchEnabled: Bool, withKey: Bool) -> (SessionCoordinator, ScriptedLLMClient) {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        settings.search.isEnabled = searchEnabled
        settings.search.engine = .brave

        let keychain = InMemorySecretStore()
        if withKey {
            try? keychain.setSecret("BSA-prova", for: BraveSearchEngine.keychainAccount)
        }

        let coordinator = SessionCoordinator(
            settings: settings,
            permissions: PermissionsService(),
            keychain: keychain,
            capture: PreviewAudioSource(),
            transcriber: PreviewTranscriber(text: "Che tempo fa?")
        )
        coordinator.requiresSystemPermissions = false

        let client = ScriptedLLMClient([.text("Risposta.")])
        coordinator.clientFactory = { _ in client }
        coordinator.searchFactory = { _ in FakeSearchEngine() }

        return (coordinator, client)
    }

    private func runSession(_ coordinator: SessionCoordinator) async {
        coordinator.startListening()
        var waited = 0.0
        while !coordinator.phase.isCapturingAudio, waited < 4 {
            try? await Task.sleep(for: .milliseconds(20))
            waited += 0.02
        }
        coordinator.finishListening()

        waited = 0
        while coordinator.phase != .answered, waited < 6 {
            if case .failed = coordinator.phase { return }
            try? await Task.sleep(for: .milliseconds(20))
            waited += 0.02
        }
    }

    /// Dichiarare lo strumento fra i `tools` non basta: un modello locale lo
    /// ignora se il prompt non gliene parla.
    @Test("Con la ricerca attiva il prompt di sistema nomina lo strumento")
    func promptMentionsTheTool() async {
        let (coordinator, client) = makeCoordinator(searchEnabled: true, withKey: true)
        await runSession(coordinator)

        let system = client.requests.first?.messages.first { $0.role == .system }
        #expect(system?.content.contains("web_search") == true)
        #expect(system?.content.contains("Ricerca sul web") == true)
        // Le istruzioni su cosa fare se la ricerca non basta.
        #expect(system?.content.contains("non hai potuto verificare") == true)
    }

    @Test("Senza ricerca il prompt resta pulito")
    func promptHasNoGuidanceWhenDisabled() async {
        let (coordinator, client) = makeCoordinator(searchEnabled: false, withKey: true)
        await runSession(coordinator)

        let system = client.requests.first?.messages.first { $0.role == .system }
        #expect(system?.content.contains("web_search") == false)
    }

    @Test("Senza chiave non si dichiara ne' si annuncia lo strumento")
    func noKeyMeansNoTool() async {
        let (coordinator, client) = makeCoordinator(searchEnabled: true, withKey: false)
        await runSession(coordinator)

        #expect(client.requests.first?.tools.isEmpty == true)
        let system = client.requests.first?.messages.first { $0.role == .system }
        #expect(system?.content.contains("web_search") == false)
    }

    @Test("Il prompt dell'utente viene conservato accanto alle istruzioni")
    func userPromptIsPreserved() async {
        let (coordinator, client) = makeCoordinator(searchEnabled: true, withKey: true)
        await runSession(coordinator)

        let system = client.requests.first?.messages.first { $0.role == .system }
        // Il prompt predefinito di Hana deve esserci ancora.
        #expect(system?.content.contains("Sei Hana") == true)
    }
}
