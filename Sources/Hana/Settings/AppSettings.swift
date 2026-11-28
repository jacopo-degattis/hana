import Foundation
import Observation

// MARK: - Gruppi di impostazioni

/// Come e quando parte una sessione.
struct BehaviorSettings: Codable, Hashable, Sendable {
    var activationMode: ActivationMode = .toggle
    var hotKey: KeyCombo = .default
    /// Quanto silenzio serve, in secondi, prima di chiudere in modalita' voice activity.
    var silenceTimeout: TimeInterval = 1.5
    /// 0 = serve parlare forte per attivarsi, 1 = basta un sussurro.
    var vadSensitivity: Double = 0.5
    var playSounds = true
    var hapticsEnabled = true
    /// Un pallino tenue ai lati del notch anche quando Hana e' inattiva.
    var showIdleDot = false
}

/// Come appare e si comporta la tendina.
struct AppearanceSettings: Codable, Hashable, Sendable {
    var peekWidth: CGFloat = Theme.Metrics.peekWidth
    var expandedWidth: CGFloat = Theme.Metrics.expandedWidth
    var maxExpandedHeight: CGFloat = Theme.Metrics.maxExpandedHeight
    var peekLineLimit = Theme.Metrics.peekLineLimit
    /// Quando la tendina si apre, la capsula nera si allarga fino a coprirne la larghezza.
    var widenWingsOnExpand = false
    /// Disattivata per default: la tendina resta finche' non la scarti.
    var autoDismissEnabled = false
    var autoDismissDelay: TimeInterval = 12
    /// Mostra la tendina sullo schermo dove sta il puntatore invece che sul principale.
    var followCursorScreen = true
    /// Su un Mac senza notch, disegna comunque una capsula in alto al centro.
    var forceVirtualNotch = false
}

/// Come si trasforma la voce in testo.
struct TranscriptionSettings: Codable, Hashable, Sendable {
    /// `nil` = automatica, segue la lingua di sistema.
    var localeIdentifier: String?
    var showPartialTranscript = true
    /// Libera la memoria del modello quando Hana resta inattiva a lungo.
    var releaseModelWhenIdle = false
}

/// Se e come Hana cerca sul web.
struct SearchSettings: Codable, Hashable, Sendable {
    var isEnabled = false
    var engine: SearchEngineKind = .brave
    /// L'indirizzo di un'istanza SearXNG.
    var searxngURL = "http://localhost:8888"
    /// Quanti risultati passare al modello: troppi riempiono il contesto senza
    /// aggiungere molto.
    var maxResults = 5

    /// `true` quando c'e' tutto per provare a cercare.
    func isConfigured(keychain: any SecretStoring) -> Bool {
        guard isEnabled else { return false }

        if let account = engine.keychainAccount {
            return keychain.secret(for: account)?.isEmpty == false
        }
        return !searxngURL.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// Cosa finisce nello storico.
struct HistorySettings: Codable, Hashable, Sendable {
    var keepHistory = true
    var limit = 500
}

// MARK: - Impostazioni

/// Tutte le preferenze di Hana.
///
/// Sono raggruppate in struct `Codable`: ogni gruppo si salva con una sola
/// scrittura su `UserDefaults` e un campo nuovo non richiede migrazioni, perche'
/// una chiave mancante semplicemente prende il valore predefinito.
@MainActor
@Observable
final class AppSettings {

    private enum Key {
        static let providers = "providers"
        static let activeProvider = "activeProviderID"
        static let behavior = "behavior"
        static let appearance = "appearance"
        static let transcription = "transcription"
        static let search = "search"
        static let history = "history"
        static let systemPrompt = "systemPrompt"
        static let onboarding = "hasCompletedOnboarding"
        static let schema = "settingsSchemaVersion"
    }

    /// La versione dello schema: serve il giorno in cui un campo dovra' cambiare
    /// significato e le impostazioni salvate andranno convertite.
    static let currentSchemaVersion = 1

    private let store: PreferencesStore

    // MARK: Provider

    var providers: [ProviderConfig] {
        didSet { store.write(providers, key: Key.providers) }
    }

    var activeProviderID: UUID {
        didSet { store.write(activeProviderID, key: Key.activeProvider) }
    }

    /// Il provider con cui Hana parla adesso.
    var activeProvider: ProviderConfig {
        providers.first { $0.id == activeProviderID } ?? providers.first ?? ProviderConfig.default
    }

    // MARK: Gruppi

    var behavior: BehaviorSettings {
        didSet { store.write(behavior, key: Key.behavior) }
    }

    var appearance: AppearanceSettings {
        didSet { store.write(appearance, key: Key.appearance) }
    }

    var transcription: TranscriptionSettings {
        didSet { store.write(transcription, key: Key.transcription) }
    }

    var search: SearchSettings {
        didSet { store.write(search, key: Key.search) }
    }

    var history: HistorySettings {
        didSet { store.write(history, key: Key.history) }
    }

    // MARK: Prompt di sistema

    var systemPrompt: String {
        didSet { store.write(systemPrompt, key: Key.systemPrompt) }
    }

    // MARK: Primo avvio

    var hasCompletedOnboarding: Bool {
        didSet { store.write(hasCompletedOnboarding, key: Key.onboarding) }
    }

    // MARK: - Ciclo di vita

    init(store: PreferencesStore = PreferencesStore()) {
        self.store = store

        let savedProviders = store.read([ProviderConfig].self, key: Key.providers)
        let initialProviders = ((savedProviders?.isEmpty == false) ? savedProviders! : [ProviderConfig.default]).map { provider in
            var updated = provider
            if provider.presetID == "opencode", provider.baseURL == "https://opencode.ai/inference/openai/v1" {
                updated.baseURL = "https://opencode.ai/inference/go/openai/v1"
                if updated.name == "OpenCode Zen" { updated.name = "OpenCode Go" }
            }
            return updated
        }
        self.providers = initialProviders
        if let savedProviders, savedProviders != initialProviders {
            store.write(initialProviders, key: Key.providers)
        }

        let savedActive = store.read(UUID.self, key: Key.activeProvider)
        if let savedActive, initialProviders.contains(where: { $0.id == savedActive }) {
            self.activeProviderID = savedActive
        } else {
            self.activeProviderID = initialProviders[0].id
        }

        self.behavior = store.read(BehaviorSettings.self, key: Key.behavior) ?? BehaviorSettings()
        self.appearance = store.read(AppearanceSettings.self, key: Key.appearance) ?? AppearanceSettings()
        self.transcription = store.read(TranscriptionSettings.self, key: Key.transcription) ?? TranscriptionSettings()
        self.search = store.read(SearchSettings.self, key: Key.search) ?? SearchSettings()
        self.history = store.read(HistorySettings.self, key: Key.history) ?? HistorySettings()
        self.systemPrompt = store.read(String.self, key: Key.systemPrompt) ?? DefaultSystemPrompt.text
        self.hasCompletedOnboarding = store.read(Bool.self, key: Key.onboarding) ?? false

        store.write(Self.currentSchemaVersion, key: Key.schema)
    }

    // MARK: - Provider

    /// Sostituisce un provider esistente, o lo aggiunge se e' nuovo.
    func upsert(_ provider: ProviderConfig) {
        if let index = providers.firstIndex(where: { $0.id == provider.id }) {
            providers[index] = provider
        } else {
            providers.append(provider)
        }
    }

    func addProvider(from preset: ProviderPreset) {
        let provider = ProviderConfig(preset: preset)
        providers.append(provider)
        if providers.count == 1 {
            activeProviderID = provider.id
        }
    }

    /// Duplica un provider per farne una variante (stesso endpoint, altro modello).
    func duplicate(_ provider: ProviderConfig) {
        var copy = provider
        copy.id = UUID()
        copy.name = uniqueName(basedOn: provider.name)
        providers.append(copy)
    }

    /// Rimuove un provider. L'ultimo non si tocca: Hana deve sempre poter parlare
    /// con qualcosa.
    func remove(_ provider: ProviderConfig) -> Bool {
        guard providers.count > 1 else { return false }
        providers.removeAll { $0.id == provider.id }
        if activeProviderID == provider.id, let first = providers.first {
            activeProviderID = first.id
        }
        return true
    }

    private func uniqueName(basedOn name: String) -> String {
        var candidate = "\(name) copia"
        var counter = 2
        while providers.contains(where: { $0.name == candidate }) {
            candidate = "\(name) copia \(counter)"
            counter += 1
        }
        return candidate
    }

    // MARK: - Ripristino

    /// Riporta tutto ai valori di fabbrica, lasciando il Keychain intatto
    /// (le chiavi API sono dell'utente, non un'impostazione).
    func resetToDefaults() {
        let provider = providers.first ?? ProviderConfig.default
        providers = [provider]
        activeProviderID = provider.id
        behavior = BehaviorSettings()
        appearance = AppearanceSettings()
        transcription = TranscriptionSettings()
        search = SearchSettings()
        history = HistorySettings()
        systemPrompt = DefaultSystemPrompt.text
    }
}
