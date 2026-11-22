import AppKit

/// L'icona di Hana nella barra dei menu.
///
/// Serve anche quando l'overlay del notch e' nascosto: e' il punto di accesso
/// stabile all'app, l'unico modo di arrivare a impostazioni e storico senza
/// ricordarsi una scorciatoia.
@MainActor
final class MenuBarController {

    private let statusItem: NSStatusItem
    private let settings: AppSettings

    /// Click sinistro: mostra o nasconde la tendina.
    var onToggleDrawer: (() -> Void)?
    /// "Nuova richiesta": avvia una sessione come farebbe la scorciatoia.
    var onNewRequest: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onOpenHistory: (() -> Void)?
    var onShowOnboarding: (() -> Void)?
    var onQuit: (() -> Void)?

    /// Riga di stato in cima al menu, per esempio "Sto ascoltando…".
    var statusText: () -> String = { "Pronta" }
    /// `true` mentre una sessione e' in corso: cambia l'icona e le voci abilitate.
    var isBusy: () -> Bool = { false }

    private var activityAnimation: Timer?
    private var activityFrame = 0

    init(settings: AppSettings) {
        self.settings = settings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = HanaMark.statusItemImage
            button.imagePosition = .imageOnly
            button.toolTip = "Hana — \(settings.behavior.hotKey.displayString)"
            button.target = self
            button.action = #selector(handleClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    // Nessun deinit: l'oggetto vive quanto l'app, e `NSStatusItem` non e'
    // `Sendable`, quindi non si potrebbe comunque rimuovere da li'.

    // MARK: - Aspetto

    /// Ricarica il tooltip quando cambia la scorciatoia.
    func refreshTooltip() {
        statusItem.button?.toolTip = "Hana — \(settings.behavior.hotKey.displayString)"
    }

    /// Un'animazione discreta mentre Hana lavora, cosi' si capisce a colpo
    /// d'occhio che non e' ferma.
    func setBusy(_ busy: Bool) {
        guard busy != (activityAnimation != nil) else { return }
        if busy {
            startActivityAnimation()
        } else {
            stopActivityAnimation()
        }
    }

    private func startActivityAnimation() {
        activityFrame = 0
        let timer = Timer(timeInterval: 0.45, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.activityFrame = (self.activityFrame + 1) % 3
                let symbol = ["waveform", "waveform.badge.mic", "waveform"][self.activityFrame]
                self.statusItem.button?.image = NSImage(
                    systemSymbolName: symbol,
                    accessibilityDescription: "Hana sta lavorando"
                )
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        activityAnimation = timer
    }

    private func stopActivityAnimation() {
        activityAnimation?.invalidate()
        activityAnimation = nil
        statusItem.button?.image = HanaMark.statusItemImage
    }

    // MARK: - Click

    @objc private func handleClick() {
        let isRightClick = NSApp.currentEvent?.type == .rightMouseUp
            || NSApp.currentEvent?.modifierFlags.contains(.control) == true

        if isRightClick {
            showMenu()
        } else {
            onToggleDrawer?()
        }
    }

    private func showMenu() {
        let menu = buildMenu()
        // Il trucco consueto per far comparire un menu da un NSStatusItem senza
        // lasciarlo attaccato: si assegna, si simula il click, si stacca.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let status = NSMenuItem(title: statusText(), action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        let provider = settings.activeProvider
        let providerItem = NSMenuItem(
            title: "\(provider.name) · \(provider.model)",
            action: nil,
            keyEquivalent: ""
        )
        providerItem.isEnabled = false
        menu.addItem(providerItem)

        menu.addItem(.separator())

        let newRequest = NSMenuItem(title: "Nuova richiesta", action: #selector(newRequest), keyEquivalent: "")
        newRequest.target = self
        newRequest.isEnabled = !isBusy()
        newRequest.image = NSImage(systemSymbolName: "mic", accessibilityDescription: nil)
        menu.addItem(newRequest)

        let toggle = NSMenuItem(title: "Mostra o nascondi la tendina", action: #selector(toggleDrawer), keyEquivalent: "")
        toggle.target = self
        toggle.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: nil)
        menu.addItem(toggle)

        menu.addItem(.separator())

        let history = NSMenuItem(title: "Storico…", action: #selector(openHistory), keyEquivalent: "")
        history.target = self
        history.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)
        menu.addItem(history)

        let onboarding = NSMenuItem(title: "Guida introduttiva…", action: #selector(showOnboarding), keyEquivalent: "")
        onboarding.target = self
        onboarding.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
        menu.addItem(onboarding)

        let settingsItem = NSMenuItem(title: "Impostazioni…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Esci da Hana", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    @objc private func newRequest() { onNewRequest?() }
    @objc private func toggleDrawer() { onToggleDrawer?() }
    @objc private func openSettings() { onOpenSettings?() }
    @objc private func openHistory() { onOpenHistory?() }
    @objc private func showOnboarding() { onShowOnboarding?() }
    @objc private func quit() { onQuit?() }
}
