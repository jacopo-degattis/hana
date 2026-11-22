import Foundation

/// La ricerca tramite Tavily.
///
/// E' il motore piu' adatto qui per una ragione precisa: restituisce gia' il
/// **testo** delle pagine, non solo titoli e link. Cosi' non serve scaricare e
/// ripulire l'HTML, che sarebbe stato il pezzo piu' fragile di tutta la catena.
@MainActor
final class TavilySearchEngine: SearchEngine {

    static let displayName = "Tavily"

    /// L'account con cui la chiave sta nel Portachiavi.
    static let keychainAccount = "search.tavily"

    private static let endpoint = URL(string: "https://api.tavily.com/search")!

    private let key: String?
    private let session: URLSession

    init(key: String?, session: URLSession? = nil) {
        self.key = key
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 20
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: - Ricerca

    func search(_ query: String, limit: Int) async throws -> [SearchResult] {
        guard let key, !key.isEmpty else { throw SearchError.missingKey }

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        // Tavily accetta anche la chiave nel corpo: si manda in entrambi i modi
        // perche' le versioni dell'API non sono tutte allineate.
        request.httpBody = try JSONEncoder().encode(Query(
            query: query,
            maxResults: limit,
            searchDepth: "basic",
            includeAnswer: false,
            apiKey: key
        ))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw SearchError.network(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw SearchError.network(URLError(.badServerResponse))
        }
        guard (200..<300).contains(http.statusCode) else {
            switch http.statusCode {
            case 401, 403: throw SearchError.unauthorized
            case 429: throw SearchError.rateLimited
            default: throw SearchError.serverError(http.statusCode)
            }
        }

        let payload: Reply
        do {
            payload = try JSONDecoder().decode(Reply.self, from: data)
        } catch {
            throw SearchError.decoding(error.localizedDescription)
        }

        let results = (payload.results ?? []).prefix(limit).map { item in
            SearchResult(
                title: item.title ?? item.url ?? "Senza titolo",
                url: item.url ?? "",
                snippet: Self.condense(item.content)
            )
        }

        return Array(results)
    }

    // MARK: - Verifica

    func probe() async -> ConnectionReport {
        guard let key, !key.isEmpty else {
            return .failure(SearchError.missingKey)
        }

        let started = Date()
        do {
            let results = try await search("notizie di oggi", limit: 3)
            let latency = Date().timeIntervalSince(started)
            let detail = results.isEmpty
                ? "Connessione riuscita, ma la ricerca di prova non ha dato risultati."
                : String(format: "Risposta in %.0f ms · %d risultati", latency * 1000, results.count)
            return .success("Tavily raggiungibile", detail: detail, latency: latency, modelCount: results.count)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Forme

    private struct Query: Encodable {
        var query: String
        var maxResults: Int
        var searchDepth: String
        var includeAnswer: Bool
        var apiKey: String

        enum CodingKeys: String, CodingKey {
            case query
            case maxResults = "max_results"
            case searchDepth = "search_depth"
            case includeAnswer = "include_answer"
            case apiKey = "api_key"
        }
    }

    private struct Reply: Decodable {
        struct Item: Decodable {
            var title: String?
            var url: String?
            var content: String?
        }
        var results: [Item]?
    }

    /// Tavily restituisce anche il testo intero della pagina: al modello ne basta
    /// un pezzo, e mandarlo tutto sprecherebbe la finestra di contesto.
    private static func condense(_ text: String?, limit: Int = 700) -> String {
        guard let text else { return "" }
        let flattened = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flattened.count <= limit ? flattened : String(flattened.prefix(limit)) + "…"
    }
}
