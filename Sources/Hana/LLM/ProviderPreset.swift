import Foundation

/// Che tipo di motore c'e' dietro un provider.
enum ProviderKind: String, Codable, Sendable, CaseIterable {
    /// Qualunque endpoint che parla il dialetto `/chat/completions` di OpenAI.
    case openAICompatible
    /// Il modello di Apple che gira sul Mac, senza rete e senza chiave.
    case appleOnDevice

    var title: String {
        switch self {
        case .openAICompatible: "Compatibile OpenAI"
        case .appleOnDevice: "Apple on-device"
        }
    }
}

/// Un provider pronto all'uso: l'utente sceglie il nome e Hana compila il resto.
struct ProviderPreset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let kind: ProviderKind
    let baseURL: String
    let defaultModel: String
    let requiresKey: Bool
    let docsURL: String?
    let extraHeaders: [String: String]
    let note: String?

    init(
        id: String,
        name: String,
        kind: ProviderKind = .openAICompatible,
        baseURL: String,
        defaultModel: String,
        requiresKey: Bool = true,
        docsURL: String? = nil,
        extraHeaders: [String: String] = [:],
        note: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
        self.defaultModel = defaultModel
        self.requiresKey = requiresKey
        self.docsURL = docsURL
        self.extraHeaders = extraHeaders
        self.note = note
    }
}

extension ProviderPreset {

    static let openRouter = ProviderPreset(
        id: "openrouter",
        name: "OpenRouter",
        baseURL: "https://openrouter.ai/api/v1",
        defaultModel: "openai/gpt-4o-mini",
        docsURL: "https://openrouter.ai/keys",
        extraHeaders: [
            // OpenRouter li usa per attribuire il traffico. Non sono obbligatori,
            // ma senza di essi alcune funzioni di classifica non funzionano.
            "HTTP-Referer": "https://github.com/hana",
            "X-Title": "Hana",
        ],
        note: "Un'unica chiave per moltissimi modelli, anche gratuiti."
    )

    static let all: [ProviderPreset] = [
        openRouter,
        ProviderPreset(
            id: "opencode",
            name: "OpenCode Go",
            baseURL: "https://opencode.ai/inference/go/openai/v1",
            defaultModel: "glm-5.3-flash",
            docsURL: "https://opencode.ai/docs/console/go/",
            note: "Richiede un abbonamento OpenCode Go e la relativa chiave. Il servizio è pensato per agenti di programmazione."
        ),
        ProviderPreset(
            id: "openai",
            name: "OpenAI",
            baseURL: "https://api.openai.com/v1",
            defaultModel: "gpt-4o-mini",
            docsURL: "https://platform.openai.com/api-keys"
        ),
        ProviderPreset(
            id: "groq",
            name: "Groq",
            baseURL: "https://api.groq.com/openai/v1",
            defaultModel: "llama-3.3-70b-versatile",
            docsURL: "https://console.groq.com/keys",
            note: "Molto veloce: le risposte arrivano quasi subito."
        ),
        ProviderPreset(
            id: "deepseek",
            name: "DeepSeek",
            baseURL: "https://api.deepseek.com/v1",
            defaultModel: "deepseek-chat",
            docsURL: "https://platform.deepseek.com/api_keys"
        ),
        ProviderPreset(
            id: "mistral",
            name: "Mistral",
            baseURL: "https://api.mistral.ai/v1",
            defaultModel: "mistral-large-latest",
            docsURL: "https://console.mistral.ai/api-keys"
        ),
        ProviderPreset(
            id: "together",
            name: "Together",
            baseURL: "https://api.together.xyz/v1",
            defaultModel: "meta-llama/Llama-3.3-70B-Instruct-Turbo",
            docsURL: "https://api.together.ai/settings/api-keys"
        ),
        ProviderPreset(
            id: "xai",
            name: "xAI",
            baseURL: "https://api.x.ai/v1",
            defaultModel: "grok-2-latest",
            docsURL: "https://console.x.ai"
        ),
        ProviderPreset(
            id: "ollama",
            name: "Ollama",
            baseURL: "http://localhost:11434/v1",
            defaultModel: "llama3.2",
            requiresKey: false,
            docsURL: "https://ollama.com",
            note: "Gira sul tuo Mac: niente chiave, niente rete."
        ),
        ProviderPreset(
            id: "lmstudio",
            name: "LM Studio",
            baseURL: "http://localhost:8080/v1",
            defaultModel: "local-model",
            requiresKey: false,
            docsURL: "https://lmstudio.ai",
            note: "Gira sul tuo Mac: niente chiave, niente rete."
        ),
        ProviderPreset(
            id: "apple",
            name: "Apple on-device",
            kind: .appleOnDevice,
            baseURL: "",
            defaultModel: "system",
            requiresKey: false,
            note: "Il modello di Apple che gira sul Mac. Gratis, offline, senza chiave."
        ),
        ProviderPreset(
            id: "custom",
            name: "Personalizzato",
            baseURL: "",
            defaultModel: "",
            requiresKey: false,
            note: "Qualunque endpoint compatibile con OpenAI."
        ),
    ]

    static func preset(id: String) -> ProviderPreset? {
        all.first { $0.id == id }
    }

    static var openAICompatible: [ProviderPreset] {
        all.filter { $0.kind == .openAICompatible }
    }
}
