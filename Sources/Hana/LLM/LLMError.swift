import Foundation

/// I guasti che possono capitare parlando con un provider.
///
/// Ognuno porta con se' cosa dire all'utente e cosa suggerirgli: un errore che
/// non dice cosa fare e' solo un modo piu' complicato di non dire niente.
enum LLMError: LocalizedError, Equatable {

    case notConfigured
    case missingAPIKey
    case invalidURL(String)
    case unauthorized(String?)
    case forbidden(String?)
    case notFound(String?)
    case rateLimited(retryAfter: TimeInterval?)
    case serverError(status: Int, message: String?)
    case network(URLError)
    case decoding(String)
    case emptyResponse
    case modelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "Nessun provider configurato."
        case .missingAPIKey:
            "Manca la chiave API."
        case .invalidURL(let value):
            "L'indirizzo del provider non è valido: \(value)"
        case .unauthorized(let message):
            message ?? "La chiave API non è stata accettata."
        case .forbidden(let message):
            message ?? "Il provider ha rifiutato la richiesta."
        case .notFound(let message):
            message ?? "Il modello o l'endpoint non esiste."
        case .rateLimited:
            "Il provider sta ricevendo troppe richieste."
        case .serverError(let status, let message):
            message ?? "Il provider ha risposto con un errore (\(status))."
        case .network(let error):
            "Non riesco a raggiungere il provider: \(error.localizedDescription)"
        case .decoding(let detail):
            "La risposta del provider non ha il formato atteso: \(detail)"
        case .emptyResponse:
            "Il modello ha risposto con un messaggio vuoto."
        case .modelUnavailable(let reason):
            "Il modello non è disponibile: \(reason)"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notConfigured:
            "Scegli un provider nella scheda Provider delle impostazioni."
        case .missingAPIKey:
            "Incolla la chiave API nella scheda Provider."
        case .invalidURL:
            "Controlla il campo «Indirizzo»: di solito è qualcosa come https://openrouter.ai/api/v1."
        case .unauthorized:
            "Controlla di aver incollato la chiave intera e che sia ancora valida."
        case .forbidden:
            "Il tuo account potrebbe non avere accesso a questo modello."
        case .notFound:
            "Controlla il nome del modello e l'indirizzo del provider: su questo server uno dei due non esiste."
        case .rateLimited(let retryAfter):
            if let retryAfter {
                "Riprova fra \(Int(retryAfter.rounded())) secondi."
            } else {
                "Aspetta qualche secondo e riprova, o passa a un altro modello."
            }
        case .serverError:
            "Di solito è temporaneo: riprova fra poco."
        case .network(let error):
            switch error.code {
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                "Controlla l'indirizzo del provider. Se è un server locale, verifica che sia in esecuzione."
            case .notConnectedToInternet:
                "Sembra che il Mac non sia connesso a internet."
            case .timedOut:
                "Il provider non ha risposto in tempo: riprova, o scegli un modello più veloce."
            default:
                "Controlla la connessione e riprova."
            }
        case .decoding:
            "Di solito significa che l'indirizzo punta a qualcosa che non parla il dialetto di OpenAI."
        case .emptyResponse:
            "Riprova: a volte basta ripetere la richiesta."
        case .modelUnavailable:
            "Scegli un altro modello nella scheda Provider."
        }
    }

    var isRetryable: Bool {
        switch self {
        case .rateLimited, .serverError, .network, .emptyResponse: true
        default: false
        }
    }

    /// La scheda di impostazioni da aprire per risolverlo, se ce n'e' una.
    var settingsSection: SettingsSection? {
        switch self {
        case .notConfigured, .missingAPIKey, .invalidURL, .unauthorized, .notFound, .modelUnavailable:
            .providers
        default:
            nil
        }
    }

    /// Costruisce l'errore giusto a partire da una risposta HTTP.
    static func fromStatus(
        _ status: Int,
        message: String?,
        retryAfter: TimeInterval? = nil
    ) -> LLMError {
        switch status {
        case 401: .unauthorized(message)
        case 403: .forbidden(message)
        case 404: .notFound(message)
        case 429: .rateLimited(retryAfter: retryAfter)
        default: .serverError(status: status, message: message)
        }
    }
}
