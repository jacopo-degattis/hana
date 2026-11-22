import Foundation

/// La ricerca tramite una istanza SearXNG.
///
/// SearXNG e' un metabuscatore libero: gira su un server tuo, non chiede chiavi
/// e non profila nessuno. Restituisce titoli e frammenti, non il testo delle
/// pagine.
///
/// Richiede che l'istanza abbia il formato JSON abilitato: nel `settings.yml`
/// deve comparire `json` fra i `formats`. Senza, la ricerca risponde in HTML e
/// qui non si riesce a leggerla.
@MainActor
final class SearXNGSearchEngine: SearchEngine {

    static let displayName = "SearXNG"

    private let baseURL: String
    private let session: URLSession

    init(baseURL: String, session: URLSession? = nil) {
        self.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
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
        guard !baseURL.isEmpty, let url = makeURL(query: query) else {
            throw SearchError.notConfigured
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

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

        return Array((payload.results ?? []).prefix(limit).map { item in
            SearchResult(
                title: item.title ?? "Senza titolo",
                url: item.url ?? "",
                snippet: Self.condense(item.content)
            )
        })
    }

    // MARK: - Verifica

    func probe() async -> ConnectionReport {
        guard !baseURL.isEmpty else {
            return .failure(SearchError.notConfigured)
        }

        let started = Date()
        do {
            let results = try await search("notizie di oggi", limit: 3)
            let latency = Date().timeIntervalSince(started)
            let detail = results.isEmpty
                ? "Connessione riuscita, ma la ricerca di prova non ha dato risultati."
                : String(format: "Risposta in %.0f ms · %d risultati", latency * 1000, results.count)
            return .success("SearXNG raggiungibile", detail: detail, latency: latency, modelCount: results.count)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Utilità

    private func makeURL(query: String) -> URL? {
        var trimmed = baseURL
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "http://" + trimmed
        }
        while trimmed.hasSuffix("/") { trimmed.removeLast() }

        var components = URLComponents(string: trimmed + "/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "language", value: "it"),
        ]
        return components?.url
    }

    private static func condense(_ text: String?, limit: Int = 700) -> String {
        guard let text else { return "" }
        let flattened = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flattened.count <= limit ? flattened : String(flattened.prefix(limit)) + "…"
    }

    private struct Reply: Decodable {
        struct Item: Decodable {
            var title: String?
            var url: String?
            var content: String?
        }
        var results: [Item]?
    }
}
