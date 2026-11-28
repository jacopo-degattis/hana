import Foundation

/// La configurazione di un provider, tutto quello che serve per parlarci.
///
/// La chiave API **non** e' qui: vive nel Keychain e si recupera al momento
/// della richiesta. Questo oggetto finisce in `UserDefaults`, e li' dentro un
/// segreto non ci deve stare.
struct ProviderConfig: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String
    var presetID: String
    var kind: ProviderKind
    var baseURL: String
    var model: String
    var temperature: Double
    /// `nil` significa "non inviare il campo": alcuni endpoint lo rifiutano.
    var maxTokens: Int?
    /// Se valorizzato, sostituisce il prompt di sistema globale.
    var systemPromptOverride: String?
    var extraHeaders: [String: String]
    var requiresKey: Bool

    init(
        id: UUID = UUID(),
        name: String,
        presetID: String,
        kind: ProviderKind = .openAICompatible,
        baseURL: String,
        model: String,
        temperature: Double = 0.7,
        maxTokens: Int? = nil,
        systemPromptOverride: String? = nil,
        extraHeaders: [String: String] = [:],
        requiresKey: Bool = true
    ) {
        self.id = id
        self.name = name
        self.presetID = presetID
        self.kind = kind
        self.baseURL = baseURL
        self.model = model
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.systemPromptOverride = systemPromptOverride
        self.extraHeaders = extraHeaders
        self.requiresKey = requiresKey
    }

    /// Costruisce una configurazione a partire da un preset.
    init(preset: ProviderPreset, name: String? = nil) {
        self.init(
            name: name ?? preset.name,
            presetID: preset.id,
            kind: preset.kind,
            baseURL: preset.baseURL,
            model: preset.defaultModel,
            extraHeaders: preset.extraHeaders,
            requiresKey: preset.requiresKey
        )
    }

    /// L'account con cui la chiave e' salvata nel Keychain.
    var keychainAccount: String { id.uuidString }

    var preset: ProviderPreset? { ProviderPreset.preset(id: presetID) }

    /// Il provider predefinito al primo avvio: OpenRouter, come da specifica.
    static var `default`: ProviderConfig {
        ProviderConfig(preset: .openRouter)
    }

    /// `true` se c'e' abbastanza per tentare una richiesta.
    var isConfigured: Bool {
        switch kind {
        case .appleOnDevice:
            return true
        case .openAICompatible:
            return !baseURL.trimmed.isEmpty && !model.trimmed.isEmpty
        }
    }

    /// L'URL completo dell'endpoint delle chat, tollerante a come l'utente
    /// scrive il base URL: con o senza slash finale, con o senza `/v1`.
    var chatCompletionsURL: URL? {
        Self.endpoint(base: baseURL, path: "chat/completions")
    }

    /// Riconosce Go anche quando l'utente ha configurato un preset OpenAI.
    var isOpenCodeGo: Bool {
        guard let url = chatCompletionsURL, url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "opencode.ai" else { return false }
        let path = url.path.lowercased()
        return path.hasPrefix("/inference/go/") || path.hasPrefix("/zen/go/")
    }

    var modelsURL: URL? {
        if isOpenCodeGo, chatCompletionsURL?.path.lowercased().hasPrefix("/inference/go/") == true {
            return URL(string: "https://opencode.ai/inference/go/v1/models")
        }
        return Self.endpoint(base: baseURL, path: "models")
    }

    /// Unisce base e percorso senza duplicare `/v1` e senza perdere il percorso
    /// di un eventuale proxy (`https://proxy.example.com/openai/v1`).
    static func endpoint(base: String, path: String) -> URL? {
        var trimmed = base.trimmed
        guard !trimmed.isEmpty else { return nil }

        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "https://" + trimmed
        }

        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }

        // Un base URL che punta gia' a una risorsa non va allungato oltre.
        if trimmed.lowercased().hasSuffix("/chat/completions") || trimmed.lowercased().hasSuffix("/models") {
            return URL(string: trimmed)
        }

        return URL(string: trimmed + "/" + path)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
