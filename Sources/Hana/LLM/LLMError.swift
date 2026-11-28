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
            "No provider configured."
        case .missingAPIKey:
            "API key missing."
        case .invalidURL(let value):
            "Invalid provider address: \(value)"
        case .unauthorized(let message):
            message ?? "The API key was rejected."
        case .forbidden(let message):
            message ?? "The provider rejected the request."
        case .notFound(let message):
            message ?? "The model or endpoint does not exist."
        case .rateLimited:
            "The provider is receiving too many requests."
        case .serverError(let status, let message):
            message ?? "The provider returned an error (\(status))."
        case .network(let error):
            "Could not reach the provider: \(error.localizedDescription)"
        case .decoding(let detail):
            "Unexpected provider response: \(detail)"
        case .emptyResponse:
            "The model returned an empty response."
        case .modelUnavailable(let reason):
            "The model is unavailable: \(reason)"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notConfigured:
            "Choose a provider in Settings."
        case .missingAPIKey:
            "Enter your API key in Provider settings."
        case .invalidURL:
            "Check the address, such as https://openrouter.ai/api/v1."
        case .unauthorized:
            "Check that the complete API key is valid."
        case .forbidden:
            "Your account may not have access to this model."
        case .notFound:
            "Check the model name and provider address."
        case .rateLimited(let retryAfter):
            if let retryAfter {
                "Riprova fra \(Int(retryAfter.rounded())) secondi."
            } else {
                "Wait a few seconds and retry, or choose another model."
            }
        case .serverError:
            "This is usually temporary. Try again shortly."
        case .network(let error):
            switch error.code {
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                "Check the provider address and ensure any local server is running."
            case .notConnectedToInternet:
                "Your Mac appears to be offline."
            case .timedOut:
                "The provider timed out. Retry or choose a faster model."
            default:
                "Check your connection and try again."
            }
        case .decoding:
            "The address may not point to an OpenAI-compatible endpoint."
        case .emptyResponse:
            "Try the request again."
        case .modelUnavailable:
            "Choose another model in Provider settings."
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
