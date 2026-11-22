import Foundation

/// Un risultato di ricerca, nella forma minima che serve al modello.
nonisolated struct SearchResult: Codable, Hashable, Sendable {
    var title: String
    var url: String
    var snippet: String
}

/// Un motore di ricerca collegabile.
///
/// Dietro c'e' un servizio esterno, non un algoritmo: Hana non cerca, chiede a
/// chi sa cercare. Per questo l'interfaccia e' cosi' stretta — una domanda,
/// qualche risultato — e per questo aggiungerne un altro costa poco.
@MainActor
protocol SearchEngine: AnyObject {
    /// Il nome da mostrare nelle impostazioni.
    static var displayName: String { get }

    /// Cerca e restituisce i risultati migliori.
    func search(_ query: String, limit: Int) async throws -> [SearchResult]

    /// Prova il collegamento, per il pulsante «Verifica» delle impostazioni.
    func probe() async -> ConnectionReport
}

/// Quale motore si sta usando.
enum SearchEngineKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case brave
    case tavily
    case searxng

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brave: "Brave"
        case .tavily: "Tavily"
        case .searxng: "SearXNG"
        }
    }

    var explanation: String {
        switch self {
        case .brave:
            "Non c'è niente da installare: serve solo una chiave gratuita, e il piano copre circa 2.000 ricerche al mese."
        case .tavily:
            "Pensato per i modelli: restituisce già il testo delle pagine, non solo i link. Serve una chiave."
        case .searxng:
            "Gira su un server tuo: nessuna chiave, nessun account, nessun costo. Restituisce titoli e frammenti."
        }
    }

    var requiresKey: Bool { keychainAccount != nil }

    /// Dove si salva la chiave, se questo motore ne vuole una.
    var keychainAccount: String? {
        switch self {
        case .brave: BraveSearchEngine.keychainAccount
        case .tavily: TavilySearchEngine.keychainAccount
        case .searxng: nil
        }
    }

    /// Il segnaposto del campo della chiave, per far capire che forma ha.
    var keyPlaceholder: String {
        switch self {
        case .brave: "BSA…"
        case .tavily: "tvly-…"
        case .searxng: ""
        }
    }

    /// Dove si prende la chiave.
    var keySource: (label: String, url: String)? {
        switch self {
        case .brave: ("brave.com/search/api", "https://brave.com/search/api/")
        case .tavily: ("tavily.com", "https://www.tavily.com")
        case .searxng: nil
        }
    }
}

/// I guasti possibili di un motore di ricerca.
enum SearchError: LocalizedError, Equatable {
    case notConfigured
    case missingKey
    case unauthorized
    case rateLimited
    case serverError(Int)
    case network(URLError)
    case noResults(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Nessun motore di ricerca configurato."
        case .missingKey: "Manca la chiave del motore di ricerca."
        case .unauthorized: "La chiave del motore di ricerca non è stata accettata."
        case .rateLimited: "Il motore di ricerca sta ricevendo troppe richieste."
        case .serverError(let status): "Il motore di ricerca ha risposto con un errore (\(status))."
        case .network(let error): "Non riesco a raggiungere il motore di ricerca: \(error.localizedDescription)"
        case .noResults(let query): "Nessun risultato per «\(query)»."
        case .decoding(let detail): "La risposta del motore di ricerca non ha il formato atteso: \(detail)"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notConfigured:
            "Scegli un motore nella scheda Ricerca delle impostazioni."
        case .missingKey:
            "Incolla la chiave nella scheda Ricerca."
        case .unauthorized:
            "Controlla la chiave: potrebbe essere scaduta o revocata."
        case .rateLimited:
            "Aspetta qualche secondo e riprova, o passa a SearXNG."
        case .serverError:
            "Di solito è temporaneo."
        case .network(let error):
            switch error.code {
            case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                "Se è un SearXNG locale, controlla che sia in esecuzione e che l'indirizzo sia giusto."
            default:
                "Controlla la connessione e riprova."
            }
        case .noResults:
            "Il modello ha cercato qualcosa di troppo specifico: riprova riformulando."
        case .decoding:
            "Se è un SearXNG, verifica che il formato JSON sia abilitato nel suo `settings.yml`."
        }
    }
}

/// Come si trasformano i risultati nel testo da rimandare al modello.
nonisolated enum SearchFormatter {

    /// Compatto e leggibile: il modello non deve sprecare token in decorazioni,
    /// ma deve poter citare la fonte.
    static func text(for results: [SearchResult], query: String) -> String {
        guard !results.isEmpty else {
            return "Nessun risultato per «\(query)»."
        }

        var lines = ["Risultati della ricerca per «\(query)»:", ""]
        for (index, result) in results.enumerated() {
            lines.append("\(index + 1). \(result.title)")
            lines.append("   \(result.url)")
            if !result.snippet.isEmpty {
                lines.append("   \(result.snippet)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}

extension SearchEngineKind {

    /// Costruisce il motore scelto, con la chiave che gli serve.
    @MainActor
    func makeEngine(settings: SearchSettings, keychain: any SecretStoring) -> any SearchEngine {
        switch self {
        case .brave:
            BraveSearchEngine(key: keychain.secret(for: BraveSearchEngine.keychainAccount))
        case .tavily:
            TavilySearchEngine(key: keychain.secret(for: TavilySearchEngine.keychainAccount))
        case .searxng:
            SearXNGSearchEngine(baseURL: settings.searxngURL)
        }
    }
}
