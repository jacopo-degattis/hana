import Foundation
import Testing
@testable import Hana

/// Un modello che risponde a copione: prima chiede di cercare, poi risponde.
///
/// Serve a provare il ciclo completo senza rete e senza un modello vero.
@MainActor
final class ScriptedLLMClient: LLMClient {

    /// Cosa rispondere a ogni giro, in ordine.
    private var script: [Script]
    private(set) var requests: [LLMRequest] = []

    enum Script {
        /// Chiede di usare lo strumento, con la query indicata.
        case search(String, id: String)
        /// Risponde con del testo.
        case text(String)
        /// Non fa nulla di utile.
        case empty
    }

    init(_ script: [Script]) {
        self.script = script
    }

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<LLMDelta, Error> {
        requests.append(request)
        let step = script.isEmpty ? .empty : script.removeFirst()

        return AsyncThrowingStream { continuation in
            Task { @MainActor in
                switch step {
                case .search(let query, let id):
                    // Gli argomenti spezzati in due, come fa OpenAI.
                    let arguments = "{\"query\":\"\(query)\"}"
                    let cut = arguments.index(arguments.startIndex, offsetBy: arguments.count / 2)
                    continuation.yield(LLMDelta(toolCalls: [
                        ToolCallChunk(index: 0, id: id, name: "web_search", arguments: String(arguments[..<cut])),
                    ]))
                    continuation.yield(LLMDelta(toolCalls: [
                        ToolCallChunk(index: 0, id: nil, name: nil, arguments: String(arguments[cut...])),
                    ]))
                case .text(let answer):
                    continuation.yield(LLMDelta(content: answer))
                case .empty:
                    break
                }
                continuation.finish()
            }
        }
    }

    func listModels() async throws -> [String] { ["modello-di-prova"] }

    func probe() async -> ConnectionReport { .success("ok") }
}

/// Un motore di ricerca che restituisce risultati fissi.
@MainActor
final class FakeSearchEngine: SearchEngine {

    static let displayName = "Finta"

    private(set) var queries: [String] = []
    var results: [SearchResult] = [
        SearchResult(title: "Prima fonte", url: "https://example.com/uno", snippet: "Un estratto."),
        SearchResult(title: "Seconda fonte", url: "https://example.com/due", snippet: "Un altro estratto."),
    ]

    func search(_ query: String, limit: Int) async throws -> [SearchResult] {
        queries.append(query)
        return Array(results.prefix(limit))
    }

    func probe() async -> ConnectionReport { .success("ok") }
}

@Suite("Ricerca sul web", .serialized)
@MainActor
struct WebSearchTests {

    private func makeCoordinator(
        script: [ScriptedLLMClient.Script],
        searchEnabled: Bool = true
    ) -> (SessionCoordinator, ScriptedLLMClient, FakeSearchEngine) {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        settings.search.isEnabled = searchEnabled
        settings.search.engine = .searxng

        let coordinator = SessionCoordinator(
            settings: settings,
            permissions: PermissionsService(),
            keychain: InMemorySecretStore(),
            capture: PreviewAudioSource(),
            transcriber: PreviewTranscriber(text: "Quante stelle ha ollama su GitHub?")
        )
        coordinator.requiresSystemPermissions = false

        let client = ScriptedLLMClient(script)
        let engine = FakeSearchEngine()
        coordinator.clientFactory = { _ in client }
        coordinator.searchFactory = { _ in engine }

        return (coordinator, client, engine)
    }

    private func waitAnswered(_ coordinator: SessionCoordinator, timeout: TimeInterval = 6) async {
        var waited = 0.0
        while coordinator.phase != .answered, waited < timeout {
            if case .failed = coordinator.phase { return }
            try? await Task.sleep(for: .milliseconds(20))
            waited += 0.02
        }
    }

    private func runSession(_ coordinator: SessionCoordinator) async {
        coordinator.startListening()
        var waited = 0.0
        while !coordinator.phase.isCapturingAudio, waited < 4 {
            try? await Task.sleep(for: .milliseconds(20))
            waited += 0.02
        }
        coordinator.finishListening()
        await waitAnswered(coordinator)
    }

    /// Il ciclo completo: il modello chiede di cercare, Hana cerca, il modello
    /// risponde con i risultati sotto mano.
    @Test("Il modello chiede, Hana cerca, il modello risponde")
    func fullLoop() async {
        let (coordinator, client, engine) = makeCoordinator(script: [
            .search("ollama github stars", id: "call_1"),
            .text("Ollama ha circa 100.000 stelle su GitHub."),
        ])

        await runSession(coordinator)

        #expect(coordinator.phase == .answered)
        #expect(coordinator.answer == "Ollama ha circa 100.000 stelle su GitHub.")
        #expect(engine.queries == ["ollama github stars"])
        #expect(client.requests.count == 2)
    }

    @Test("Le fonti restano attaccate alla risposta")
    func sourcesAreKept() async {
        let (coordinator, _, _) = makeCoordinator(script: [
            .search("ollama", id: "call_1"),
            .text("Ecco la risposta."),
        ])

        await runSession(coordinator)

        #expect(coordinator.sources.count == 2)
        #expect(coordinator.sources.first?.title == "Prima fonte")
        #expect(coordinator.sources.first?.url == "https://example.com/uno")
    }

    @Test("Le fonti finiscono nello scambio, quindi nello storico")
    func sourcesReachTheExchange() async {
        let (coordinator, _, _) = makeCoordinator(script: [
            .search("ollama", id: "call_1"),
            .text("Risposta."),
        ])
        var received: Exchange?
        coordinator.onExchangeCompleted = { received = $0 }

        await runSession(coordinator)

        #expect(received?.sources.count == 2)
    }

    /// La parte che conta per la correttezza del dialogo: il risultato va
    /// rimandato indietro con lo stesso id della chiamata, altrimenti il modello
    /// non sa a quale domanda risponde.
    @Test("Il risultato della ricerca torna al modello con lo stesso id")
    func toolResultKeepsTheCallIdentifier() async {
        let (coordinator, client, _) = makeCoordinator(script: [
            .search("ollama", id: "call_abc"),
            .text("Risposta."),
        ])

        await runSession(coordinator)

        let second = client.requests.last
        let toolMessage = second?.messages.last { $0.role == .tool }
        #expect(toolMessage?.toolCallID == "call_abc")
        #expect(toolMessage?.content.contains("Prima fonte") == true)
        #expect(toolMessage?.content.contains("https://example.com/uno") == true)
    }

    @Test("La conversazione conserva la richiesta di ricerca del modello")
    func assistantToolCallIsEchoed() async {
        let (coordinator, client, _) = makeCoordinator(script: [
            .search("ollama", id: "call_1"),
            .text("Risposta."),
        ])

        await runSession(coordinator)

        let second = client.requests.last
        let assistant = second?.messages.last { $0.role == .assistant && $0.toolCalls?.isEmpty == false }
        #expect(assistant?.toolCalls?.first?.name == "web_search")
        #expect(assistant?.toolCalls?.first?.arguments.contains("ollama") == true)
    }

    @Test("Gli strumenti si dichiarano solo quando la ricerca e' attiva")
    func toolsOnlyWhenEnabled() async {
        let (enabled, enabledClient, _) = makeCoordinator(
            script: [.text("Risposta.")],
            searchEnabled: true
        )
        await runSession(enabled)
        #expect(enabledClient.requests.first?.tools.isEmpty == false)
        #expect(enabledClient.requests.first?.tools.first?.name == "web_search")

        let (disabled, disabledClient, _) = makeCoordinator(
            script: [.text("Risposta.")],
            searchEnabled: false
        )
        await runSession(disabled)
        #expect(disabledClient.requests.first?.tools.isEmpty == true)
    }

    @Test("Se il modello non cerca, si risponde lo stesso")
    func noSearchNeeded() async {
        let (coordinator, client, engine) = makeCoordinator(script: [
            .text("Risposta senza cercare."),
        ])

        await runSession(coordinator)

        #expect(coordinator.phase == .answered)
        #expect(engine.queries.isEmpty)
        #expect(client.requests.count == 1)
        #expect(coordinator.sources.isEmpty)
    }

    @Test("Un modello che cerca all'infinito viene fermato")
    func searchLoopIsCapped() async {
        // Sei richieste di ricerca di fila: il limite e' tre giri.
        let scripts: [ScriptedLLMClient.Script] = (0..<6).map { .search("query \($0)", id: "call_\($0)") }
        let (coordinator, client, engine) = makeCoordinator(script: scripts)

        await runSession(coordinator)

        #expect(engine.queries.count == 3)
        // Tre giri di ricerca piu' il tentativo che ha superato il limite.
        #expect(client.requests.count == 4)
        // Senza risposta testuale non c'e' niente da mostrare: deve dirlo.
        if case .failed = coordinator.phase {} else {
            Issue.record("atteso un guasto, trovato \(coordinator.phase)")
        }
    }

    @Test("Una ricerca fallita non fa fallire la risposta")
    func failedSearchStillAnswers() async {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        settings.search.isEnabled = true

        let coordinator = SessionCoordinator(
            settings: settings,
            permissions: PermissionsService(),
            keychain: InMemorySecretStore(),
            capture: PreviewAudioSource(),
            transcriber: PreviewTranscriber(text: "Domanda")
        )
        coordinator.requiresSystemPermissions = false
        coordinator.clientFactory = { _ in
            ScriptedLLMClient([
                .search("qualcosa", id: "call_1"),
                .text("Non sono riuscito a verificare, ma ecco quello che so."),
            ])
        }
        coordinator.searchFactory = { _ in FailingSearchEngine() }

        await runSession(coordinator)

        #expect(coordinator.phase == .answered)
        #expect(coordinator.sources.isEmpty)
        #expect(coordinator.answer.contains("Non sono riuscito"))
    }

    @Test("La fase di ricerca mostra la domanda cercata")
    func searchingPhaseCarriesTheQuery() async {
        let (coordinator, _, _) = makeCoordinator(script: [
            .search("meteo Milano", id: "call_1"),
            .text("Risposta."),
        ])

        var seen: [String] = []
        coordinator.onPhaseChange = { phase in
            if let query = phase.searchQuery { seen.append(query) }
        }

        await runSession(coordinator)

        #expect(seen.contains("meteo Milano"))
    }

    @Test("Una nuova richiesta azzera le fonti precedenti")
    func newSessionClearsSources() async {
        let (coordinator, _, _) = makeCoordinator(script: [
            .search("prima", id: "call_1"),
            .text("Prima risposta."),
            .text("Seconda risposta."),
        ])

        await runSession(coordinator)
        #expect(coordinator.sources.count == 2)

        coordinator.dismiss()
        await runSession(coordinator)
        #expect(coordinator.sources.isEmpty)
    }
}

/// Un motore di ricerca che fallisce sempre.
@MainActor
final class FailingSearchEngine: SearchEngine {
    static let displayName = "Rotta"
    func search(_ query: String, limit: Int) async throws -> [SearchResult] {
        throw SearchError.serverError(503)
    }
    func probe() async -> ConnectionReport { .failure(SearchError.serverError(503)) }
}
