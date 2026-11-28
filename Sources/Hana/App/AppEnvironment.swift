import AppKit
import Observation

/// Il punto in cui Hana costruisce se stessa.
///
/// Un unico posto in cui nascono impostazioni, servizi e controller, cosi' non
/// ci sono dipendenze sparse e l'ordine di creazione e' esplicito. Le viste lo
/// leggono da qui: essendo un'app e non una libreria, un punto di accesso
/// condiviso e' piu' chiaro di un ambiente passato a mano ovunque.
@MainActor
@Observable
final class AppEnvironment {

    static let shared = AppEnvironment()

    let settings: AppSettings
    let keychain: KeychainStore
    let permissions: PermissionsService
    let hotKeys: HotKeyCenter
    let menuBar: MenuBarController
    let session: SessionCoordinator
    let overlay: NotchOverlayController
    let history: HistoryStore

    private init() {
        let settings = AppSettings(store: Probes.preferencesStore)
        let keychain = KeychainStore()
        let permissions = PermissionsService()
        let session = SessionCoordinator(settings: settings, permissions: permissions, keychain: keychain)

        self.settings = settings
        self.keychain = keychain
        self.permissions = permissions
        self.session = session
        self.history = HistoryStore(settings: settings)
        self.hotKeys = HotKeyCenter(
            combo: settings.behavior.hotKey,
            mode: settings.behavior.activationMode
        )
        self.menuBar = MenuBarController(settings: settings)
        self.overlay = NotchOverlayController(settings: settings, session: session)

        wireHotKeys()
        wireMenuBar()
        wireSession()
    }

    /// Avvia le parti dell'app che devono girare da subito. Chiamata dal
    /// `AppDelegate` quando l'applicazione e' pronta.
    func start() {
        overlay.start()
        observeSettings()

        if !permissions.canListen {
            Log.app.info("Permessi mancanti: microfono \(self.permissions.microphone.label, privacy: .public), dettatura \(self.permissions.speech.label, privacy: .public)")
        }
        Log.app.info("Hana avviata — provider attivo: \(self.settings.activeProvider.name, privacy: .public), scorciatoia \(self.settings.behavior.hotKey.displayString, privacy: .public)")
    }

    // MARK: - Collegamenti

    private func wireHotKeys() {
        hotKeys.onTrigger = { [weak self] trigger in
            self?.session.handle(trigger: trigger)
        }
    }

    private func wireMenuBar() {
        menuBar.onToggleDrawer = { [weak self] in
            self?.overlay.toggleVisibility()
        }
        menuBar.onNewRequest = { [weak self] in
            self?.session.startListening()
        }
        menuBar.onOpenSettings = {
            SettingsWindowController.shared.show()
        }
        menuBar.onOpenHistory = {
            HistoryWindowController.shared.show()
        }
        menuBar.onShowOnboarding = {
            OnboardingWindowController.shared.show()
        }
        menuBar.onQuit = {
            NSApp.terminate(nil)
        }
        menuBar.statusText = { [weak self] in
            self?.statusText ?? "Pronta"
        }
        menuBar.isBusy = { [weak self] in
            self?.session.phase.isBusy ?? false
        }
    }

    private func wireSession() {
        session.onPhaseChange = { [weak self] phase in
            self?.menuBar.setBusy(phase.isBusy)
        }
        session.onExchangeCompleted = { [weak self] exchange in
            self?.handleCompletedExchange(exchange)
        }
    }

    private func handleCompletedExchange(_ exchange: Exchange) {
        history.add(exchange)
    }

    /// Tiene allineati scorciatoia, modalita' ed etichette quando cambiano nelle
    /// impostazioni.
    ///
    /// `withObservationTracking` avvisa *prima* che il valore cambi, quindi il
    /// lavoro va rimandato di un giro: cosi' legge il valore nuovo.
    private func observeSettings() {
        withObservationTracking { [weak self] in
            _ = self?.settings.behavior
            _ = self?.settings.appearance
            _ = self?.settings.activeProviderID
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.applySettings()
                self?.observeSettings()
            }
        }
    }

    private func applySettings() {
        hotKeys.update(combo: settings.behavior.hotKey)
        hotKeys.mode = settings.behavior.activationMode
        session.refreshProviderLabels()
        menuBar.refreshTooltip()
        overlay.refreshContent()
    }

    // MARK: - Stato per l'interfaccia

    var statusText: String {
        switch session.phase {
        case .idle: "Pronta"
        case .preparing(let reason): reason.message
        case .listening: "Ti ascolto…"
        case .finalizing: "Trascrivo…"
        case .thinking: "Sto pensando…"
        case .searching(_, let query): "Cerco «\(query)»"
        case .streaming: "Sto scrivendo…"
        case .answered: "Risposta pronta"
        case .failed(let failure): failure.title
        }
    }
}
