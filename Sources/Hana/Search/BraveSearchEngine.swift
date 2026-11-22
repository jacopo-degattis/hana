import Foundation

/// La ricerca tramite Brave Search.
///
/// E' l'unica opzione che non richiede niente da installare: il client sta qui
/// dentro, e fuori serve solo una chiave gratuita. In cambio restituisce
/// titoli, indirizzi e un estratto — non il testo delle pagine — quindi il
/// modello lavora su meno contesto rispetto a Tavily, ma su risultati migliori.
///
/// Il piano gratuito di Brave permette circa 2.000 ricerche al mese: quando
/// finiscono risponde 429 e non addebita nulla.
@MainActor
final class BraveSearchEngine: SearchEngine {

    static let displayName = "Brave Search"

    /// L'account con cui la chiave sta nel Portachiavi.
    static let keychainAccount = "search.brave"

    private static let endpoint = URL(string: "https://api.search.brave.com/res/v1/web/search")!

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
        guard let url = makeURL(query: query, limit: limit) else { throw SearchError.notConfigured }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // Brave vuole la chiave in un header suo, non come Bearer.
        request.setValue(key, forHTTPHeaderField: "X-Subscription-Token")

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
            // Brave usa 429 anche quando il piano gratuito e' esaurito, non solo
            // per il ritmo: il messaggio lo dice.
            case 429: throw SearchError.rateLimited
            case 422: throw SearchError.decoding(Self.validationMessage(from: data) ?? "parametri non validi")
            default: throw SearchError.serverError(http.statusCode)
            }
        }

        let payload: Reply
        do {
            payload = try JSONDecoder().decode(Reply.self, from: data)
        } catch {
            throw SearchError.decoding(error.localizedDescription)
        }

        let results = (payload.web?.results ?? []).prefix(limit).map { item in
            SearchResult(
                title: Self.clean(item.title) ?? "Senza titolo",
                url: item.url ?? "",
                snippet: Self.condense(item.description)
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
            return .success("Brave raggiungibile", detail: detail, latency: latency, modelCount: results.count)
        } catch SearchError.rateLimited {
            // Sul piano gratuito il limite mensile e' una condizione normale, non
            // un guasto: va detto in modo diverso.
            return .warning(
                "Chiave valida, ma il piano gratuito ha esaurito le ricerche del mese.",
                suggestion: "Si azzera all'inizio del mese successivo. Nel frattempo Hana risponde senza cercare."
            )
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Utilità

    private func makeURL(query: String, limit: Int) -> URL? {
        var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            // Brave accetta al massimo 20 risultati per richiesta.
            URLQueryItem(name: "count", value: String(min(max(limit, 1), 20))),
            URLQueryItem(name: "safesearch", value: "off"),
            URLQueryItem(name: "search_lang", value: "it"),
            URLQueryItem(name: "country", value: "IT"),
        ]
        return components?.url
    }

    /// Brave restituisce frammenti con entità HTML: `<strong>` per le parole
    /// cercate, `&amp;` per le e commerciali.
    private static func clean(_ text: String?) -> String? {
        guard let text else { return nil }
        var result = text
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    private static func condense(_ text: String?, limit: Int = 500) -> String {
        guard let text = clean(text) else { return "" }
        let flattened = text.replacingOccurrences(of: "\n", with: " ")
        return flattened.count <= limit ? flattened : String(flattened.prefix(limit)) + "…"
    }

    private static func validationMessage(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = object["error"] as? [String: Any], let detail = error["detail"] as? String {
            return detail
        }
        return object["detail"] as? String
    }

    // MARK: - Forme

    private struct Reply: Decodable {
        struct Web: Decodable {
            struct Item: Decodable {
                var title: String?
                var url: String?
                var description: String?
            }
            var results: [Item]?
        }
        var web: Web?
    }
}
