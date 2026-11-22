import Foundation

/// In che punto del suo percorso e' Hana.
///
/// Una sola sorgente di verita' per l'interfaccia: le ali del notch, la tendina
/// e l'icona della barra dei menu derivano tutte da qui, quindi non possono
/// raccontare cose diverse.
enum SessionPhase: Equatable, Sendable {
    case idle
    /// Permessi, modello di dettatura, connessione: prima di ascoltare.
    case preparing(PreparingReason)
    case listening(startedAt: Date)
    /// L'audio e' fermo, si aspetta la trascrizione definitiva.
    case finalizing
    case thinking(startedAt: Date)
    /// Il modello ha chiesto di cercare, e Hana sta cercando.
    case searching(startedAt: Date, query: String)
    case streaming(startedAt: Date)
    case answered
    case failed(SessionFailure)

    enum PreparingReason: Equatable, Sendable {
        case permissions
        case downloadingModel(progress: Double?)
        case warmup
        case connecting

        var message: String {
            switch self {
            case .permissions: "Servono i permessi"
            case .downloadingModel: "Scarico il modello di dettatura"
            case .warmup: "Preparo il modello"
            case .connecting: "Contatto il modello"
            }
        }
    }

    /// `true` mentre Hana sta facendo qualcosa: l'icona della barra dei menu si anima.
    var isBusy: Bool {
        switch self {
        case .idle, .answered, .failed: false
        case .preparing, .listening, .finalizing, .thinking, .searching, .streaming: true
        }
    }

    /// `true` se una nuova richiesta puo' partire adesso.
    var canStartNewRequest: Bool {
        switch self {
        case .idle, .answered, .failed: true
        case .preparing, .listening, .finalizing, .thinking, .searching, .streaming: false
        }
    }

    /// `true` quando la tendina deve essere a schermo.
    var showsDrawer: Bool {
        switch self {
        case .idle: false
        case .preparing, .listening, .finalizing, .thinking, .searching, .streaming, .answered, .failed: true
        }
    }

    /// `true` mentre l'ala sinistra mostra la registrazione.
    var isCapturingAudio: Bool {
        if case .listening = self { return true }
        return false
    }

    /// La domanda che Hana sta cercando, quando sta cercando.
    var searchQuery: String? {
        if case .searching(_, let query) = self { return query }
        return nil
    }

    /// `true` mentre l'ala destra mostra l'elaborazione.
    var isWorking: Bool {
        switch self {
        case .thinking, .streaming, .finalizing, .searching: true
        default: false
        }
    }

    var startedAt: Date? {
        switch self {
        case .listening(let date), .thinking(let date), .streaming(let date), .searching(let date, _): date
        default: nil
        }
    }
}

/// Un guasto, raccontato in modo che l'utente possa farci qualcosa.
///
/// Non e' un tipo di errore tecnico: e' quello che finisce nella tendina.
struct SessionFailure: Equatable, Sendable {
    var title: String
    var message: String
    var suggestion: String?
    var isRetryable: Bool
    /// La sezione di impostazioni da aprire, se il guasto si risolve da li'.
    var settingsSection: SettingsSection?

    init(
        title: String,
        message: String,
        suggestion: String? = nil,
        isRetryable: Bool = false,
        settingsSection: SettingsSection? = nil
    ) {
        self.title = title
        self.message = message
        self.suggestion = suggestion
        self.isRetryable = isRetryable
        self.settingsSection = settingsSection
    }

    static func emptyTranscript() -> SessionFailure {
        SessionFailure(
            title: "Non ho sentito nulla",
            message: "La registrazione è finita senza voce riconoscibile.",
            suggestion: "Controlla che il microfono giusto sia selezionato in Impostazioni di Sistema > Audio, poi riprova.",
            isRetryable: true
        )
    }

    static func noPermissions() -> SessionFailure {
        SessionFailure(
            title: "Manca un permesso",
            message: "Hana non può ascoltare senza accesso al microfono e alla dettatura.",
            suggestion: "Concedili dalla scheda Generale delle impostazioni.",
            settingsSection: .general
        )
    }

    static func notConfigured() -> SessionFailure {
        SessionFailure(
            title: "Nessun modello configurato",
            message: "Hana non sa a chi chiedere la risposta.",
            suggestion: "Scegli un provider e un modello nella scheda Provider.",
            settingsSection: .providers
        )
    }
}
