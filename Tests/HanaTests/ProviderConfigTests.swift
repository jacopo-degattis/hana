import Foundation
import Testing
@testable import Hana

@Suite("Indirizzi dei provider")
struct ProviderConfigTests {

    @Test("Un indirizzo normale produce l'endpoint delle chat")
    func normalBase() {
        let url = ProviderConfig.endpoint(base: "https://api.openai.com/v1", path: "chat/completions")
        #expect(url?.absoluteString == "https://api.openai.com/v1/chat/completions")
    }

    @Test("Lo slash finale non produce uno slash doppio")
    func trailingSlash() {
        let url = ProviderConfig.endpoint(base: "https://api.openai.com/v1/", path: "chat/completions")
        #expect(url?.absoluteString == "https://api.openai.com/v1/chat/completions")
    }

    @Test("Piu' slash finali non producono slash multipli")
    func manyTrailingSlashes() {
        let url = ProviderConfig.endpoint(base: "https://api.openai.com/v1///", path: "models")
        #expect(url?.absoluteString == "https://api.openai.com/v1/models")
    }

    @Test("Uno schema mancante viene aggiunto")
    func missingScheme() {
        let url = ProviderConfig.endpoint(base: "localhost:11434/v1", path: "models")
        #expect(url?.absoluteString == "https://localhost:11434/v1/models")
    }

    @Test("Un proxy con percorso lo conserva")
    func proxyWithPath() {
        let url = ProviderConfig.endpoint(base: "https://proxy.example.com/openai/v1", path: "chat/completions")
        #expect(url?.absoluteString == "https://proxy.example.com/openai/v1/chat/completions")
    }

    @Test("Un indirizzo che punta gia' all'endpoint non viene allungato")
    func alreadyComplete() {
        let url = ProviderConfig.endpoint(base: "https://example.com/v1/chat/completions", path: "chat/completions")
        #expect(url?.absoluteString == "https://example.com/v1/chat/completions")
    }

    @Test("Un indirizzo vuoto non produce nulla")
    func emptyBase() {
        #expect(ProviderConfig.endpoint(base: "   ", path: "models") == nil)
    }

    @Test("Gli spazi attorno all'indirizzo vengono tolti")
    func trimsWhitespace() {
        let url = ProviderConfig.endpoint(base: "  https://api.openai.com/v1  ", path: "models")
        #expect(url?.absoluteString == "https://api.openai.com/v1/models")
    }

    @Test("Il provider predefinito e' OpenRouter")
    func defaultProviderIsOpenRouter() {
        let provider = ProviderConfig.default
        #expect(provider.presetID == "openrouter")
        #expect(provider.baseURL == "https://openrouter.ai/api/v1")
        #expect(provider.requiresKey)
    }

    @Test("OpenRouter porta con se' i suoi header")
    func openRouterHeaders() {
        let provider = ProviderConfig(preset: .openRouter)
        #expect(provider.extraHeaders["X-Title"] == "Hana")
    }

    @Test("OpenCode usa l'endpoint compatibile con Chat Completions")
    func openCodePreset() throws {
        let preset = try #require(ProviderPreset.preset(id: "opencode"))
        let provider = ProviderConfig(preset: preset)
        #expect(provider.requiresKey)
        #expect(provider.model == "glm-5.3-flash")
        #expect(provider.chatCompletionsURL?.absoluteString == "https://opencode.ai/inference/go/openai/v1/chat/completions")
        #expect(provider.modelsURL?.absoluteString == "https://opencode.ai/inference/go/v1/models")
    }

    @Test("OpenCode Go viene riconosciuto dall'indirizzo, non dal nome del preset")
    func openCodeGoByURL() {
        var provider = ProviderConfig(name: "OpenAI", presetID: "openai", baseURL: "https://opencode.ai/inference/go/openai/v1/", model: "test")
        #expect(provider.isOpenCodeGo)
        #expect(provider.modelsURL?.absoluteString == "https://opencode.ai/inference/go/v1/models")
        provider.baseURL = "https://opencode.ai/zen/go/v1"
        #expect(provider.isOpenCodeGo)
        provider.baseURL = "https://opencode.ai.example.com/inference/go/openai/v1"
        #expect(!provider.isOpenCodeGo)
        provider.baseURL = "https://opencode.ai/inference/openai/v1"
        #expect(!provider.isOpenCodeGo)
    }

    @Test("I provider locali non chiedono la chiave")
    func localProvidersNeedNoKey() {
        #expect(!ProviderConfig(preset: ProviderPreset.preset(id: "ollama")!).requiresKey)
        #expect(!ProviderConfig(preset: ProviderPreset.preset(id: "lmstudio")!).requiresKey)
        #expect(!ProviderConfig(preset: ProviderPreset.preset(id: "apple")!).requiresKey)
    }

    @Test("Un provider senza indirizzo o modello non e' configurato")
    func incompleteProviderIsNotConfigured() {
        var provider = ProviderConfig(preset: .openRouter)
        provider.baseURL = ""
        #expect(!provider.isConfigured)

        provider.baseURL = "https://example.com/v1"
        provider.model = ""
        #expect(!provider.isConfigured)
    }

    @Test("Il provider Apple e' configurato anche senza indirizzo")
    func appleProviderIsAlwaysConfigured() {
        let provider = ProviderConfig(preset: ProviderPreset.preset(id: "apple")!)
        #expect(provider.isConfigured)
    }
}

@Suite("Scelta dei modelli nel provider")
struct ProviderModelTests {

    @Test("La configurazione Zen precedente passa a Go senza perdere identità e modello")
    func migratesOpenCode() {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let store = PreferencesStore(defaults: defaults)
        var old = ProviderConfig(preset: ProviderPreset.preset(id: "opencode")!)
        old.name = "OpenCode Zen"
        old.baseURL = "https://opencode.ai/inference/openai/v1"
        old.model = "kimi-k3"
        store.write([old], key: "providers")
        store.write(old.id, key: "activeProviderID")
        let settings = AppSettings(store: store)
        #expect(settings.activeProvider.id == old.id)
        #expect(settings.activeProvider.name == "OpenCode Go")
        #expect(settings.activeProvider.model == "kimi-k3")
        #expect(settings.activeProvider.baseURL == "https://opencode.ai/inference/go/openai/v1")
        #expect(store.read([ProviderConfig].self, key: "providers") == settings.providers)
    }

    private func settings() -> AppSettings {
        // Un dominio separato per non sporcare le preferenze vere.
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        return AppSettings(store: PreferencesStore(defaults: defaults))
    }

    @Test("Il primo avvio parte con OpenRouter attivo")
    func firstLaunchUsesOpenRouter() {
        let settings = settings()
        #expect(settings.providers.count == 1)
        #expect(settings.activeProvider.presetID == "openrouter")
    }

    @Test("L'ultimo provider non si puo' cancellare")
    func cannotRemoveLastProvider() {
        let settings = settings()
        #expect(!settings.remove(settings.providers[0]))
        #expect(settings.providers.count == 1)
    }

    @Test("Aggiungere e togliere provider")
    func addAndRemove() {
        let settings = settings()
        settings.addProvider(from: ProviderPreset.preset(id: "groq")!)
        #expect(settings.providers.count == 2)

        let groq = settings.providers[1]
        #expect(settings.remove(groq))
        #expect(settings.providers.count == 1)
        #expect(settings.providers[0].presetID == "openrouter")
    }

    @Test("Cancellare il provider attivo ne sceglie un altro")
    func removingActiveSwitches() {
        let settings = settings()
        settings.addProvider(from: ProviderPreset.preset(id: "groq")!)
        let groq = settings.providers[1]
        settings.activeProviderID = groq.id

        settings.remove(groq)
        #expect(settings.activeProviderID == settings.providers[0].id)
    }

    @Test("La copia ha un nome diverso")
    func duplicateGetsUniqueName() {
        let settings = settings()
        settings.duplicate(settings.providers[0])
        #expect(settings.providers.count == 2)
        #expect(settings.providers[0].name != settings.providers[1].name)
        #expect(settings.providers[1].name.contains("copia"))
    }

    @Test("Il ripristino lascia un solo provider")
    func resetKeepsOneProvider() {
        let settings = settings()
        settings.addProvider(from: ProviderPreset.preset(id: "groq")!)
        settings.resetToDefaults()
        #expect(settings.providers.count == 1)
        #expect(settings.systemPrompt == DefaultSystemPrompt.text)
    }
}
