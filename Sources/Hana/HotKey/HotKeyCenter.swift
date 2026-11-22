import Foundation
import Observation

/// Traduce la pressione fisica della scorciatoia in intenzioni per la sessione.
///
/// La stessa combinazione deve comportarsi in tre modi diversi a seconda della
/// modalita' scelta, e ci sono un paio di casi limite che vale la pena gestire
/// qui invece che nel coordinatore:
///
/// - in `toggle` un rilascio immediato non deve fermare subito la sessione;
/// - in `pushToTalk` un tocco brevissimo e' quasi sempre un errore, non una
///   richiesta di parlare;
/// - se il rilascio non arriva mai (succede con alcune combinazioni), un
///   watchdog chiude comunque la sessione invece di lasciarla appesa.
@MainActor
@Observable
final class HotKeyCenter {

    /// Sotto questa soglia un press+release e' considerato un tocco accidentale.
    static let accidentalTapThreshold: TimeInterval = 0.28
    /// Oltre questo tempo senza rilascio, la sessione viene chiusa a forza.
    static let releaseWatchdogTimeout: TimeInterval = 120

    private(set) var combo: KeyCombo
    private(set) var isPressed = false
    private(set) var registrationError: CarbonHotKey.RegistrationError?
    /// `true` quando la scorciatoia e' registrata e funzionante.
    var isRegistered: Bool { hotKey != nil && registrationError == nil }

    var mode: ActivationMode {
        didSet {
            guard mode != oldValue else { return }
            // Cambiando modalita' una pressione a meta' non ha piu' senso.
            resetPressState()
        }
    }

    /// Chiamata quando la scorciatoia chiede qualcosa alla sessione.
    var onTrigger: ((HotKeyTrigger) -> Void)?

    private var hotKey: CarbonHotKey?
    private var pressedAt: Date?
    private var watchdog: Task<Void, Never>?
    /// In `toggle`, alterna fra "sto ascoltando" e "non sto ascoltando".
    private var toggleIsListening = false

    init(combo: KeyCombo = .default, mode: ActivationMode = .toggle) {
        self.combo = combo
        self.mode = mode
        register()
    }

    // MARK: - Registrazione

    /// Cambia la scorciatoia e la registra subito.
    func update(combo newCombo: KeyCombo) {
        guard newCombo != combo else { return }
        let previous = combo
        combo = newCombo
        unregister()
        register()
        if registrationError != nil {
            // La nuova combinazione non si registra: meglio tornare a quella che
            // funzionava che lasciare l'utente senza scorciatoia.
            Log.hotkey.error("Registrazione fallita per \(newCombo.displayString, privacy: .public), torno a \(previous.displayString, privacy: .public)")
            combo = previous
            registrationError = nil
            register()
            if registrationError == nil {
                registrationError = .failed(OSStatus(-1))
            }
        }
    }

    private func register() {
        unregister()
        registrationError = nil
        do {
            hotKey = try CarbonHotKey(combo: combo) { [weak self] event in
                self?.handle(event)
            }
        } catch let error as CarbonHotKey.RegistrationError {
            hotKey = nil
            registrationError = error
            Log.hotkey.error("Scorciatoia non registrata: \(error.localizedDescription, privacy: .public)")
        } catch {
            hotKey = nil
            registrationError = .failed(OSStatus(-1))
        }
    }

    private func unregister() {
        hotKey = nil
        resetPressState()
    }

    private func resetPressState() {
        watchdog?.cancel()
        watchdog = nil
        isPressed = false
        pressedAt = nil
        toggleIsListening = false
    }

    // MARK: - Gestione degli eventi

    private func handle(_ event: CarbonHotKey.Event) {
        switch event {
        case .pressed:
            handlePress()
        case .released:
            handleRelease()
        }
    }

    private func handlePress() {
        isPressed = true
        pressedAt = Date()

        switch mode {
        case .toggle, .voiceActivity:
            toggleIsListening.toggle()
            onTrigger?(toggleIsListening ? .start : .stop)

        case .pushToTalk:
            startReleaseWatchdog()
            onTrigger?(.start)
        }
    }

    private func handleRelease() {
        let held = pressedAt.map { Date().timeIntervalSince($0) } ?? 0
        isPressed = false

        switch mode {
        case .toggle, .voiceActivity:
            // In toggle il rilascio non significa nulla: la sessione si chiude
            // alla prossima pressione. Il `pressedAt` si azzera e basta.
            pressedAt = nil

        case .pushToTalk:
            watchdog?.cancel()
            watchdog = nil
            pressedAt = nil

            if held < Self.accidentalTapThreshold {
                // Tocco accidentale: annulla quello che il press aveva avviato.
                Log.hotkey.debug("Tocco accidentale (\(held, format: .fixed(precision: 2))s), annullo")
                onTrigger?(.cancel)
            } else {
                onTrigger?(.stop)
            }
        }
    }

    private func startReleaseWatchdog() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.releaseWatchdogTimeout))
            guard !Task.isCancelled, let self, self.isPressed else { return }
            Log.hotkey.error("Rilascio mai arrivato dopo \(Self.releaseWatchdogTimeout, format: .fixed(precision: 0))s: chiudo la sessione")
            self.isPressed = false
            self.pressedAt = nil
            self.onTrigger?(.stop)
        }
    }

    // MARK: - Stato per l'interfaccia

    /// Allinea lo stato interno a una sessione chiusa per altre vie (Esc, errore,
    /// click fuori), cosi' la prossima pressione riparte da zero.
    func sessionDidEnd() {
        toggleIsListening = false
        watchdog?.cancel()
        watchdog = nil
        pressedAt = nil
    }
}
