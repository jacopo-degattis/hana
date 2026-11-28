import AppKit
import SwiftUI

/// Possiede le due finestre dell'overlay e le tiene allineate.
///
/// Sono due per una ragione precisa: la striscia in alto copre la barra dei menu,
/// e se fosse un'unica finestra con la tendina, ogni click sul nero della capsula
/// verrebbe mangiato da Hana invece di arrivare alla barra dei menu. Tenendole
/// separate, la capsula e' sempre trasparente ai click e la tendina, che sta
/// sotto, e' l'unica parte interattiva.
@MainActor
final class NotchOverlayController {

    private let settings: AppSettings
    /// Il coordinatore osservato. Cambia solo per le sonde, che ne usano uno
    /// costruito su un file audio invece che sul microfono.
    private var session: SessionCoordinator
    let ui = NotchUIState()

    private var wingsPanel: NotchPanel?
    private var wingsHost: NSHostingView<AnyView>?
    private var drawerPanel: NotchPanel?
    private var drawerHost: NSHostingView<AnyView>?

    private var geometry: NotchGeometry?
    private var currentScreen: NSScreen?

    private var autoDismissTask: Task<Void, Never>?
    private var outsideClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    /// Le dimensioni con cui e' stata disegnata l'ultima volta la tendina: se non
    /// cambiano, non si tocca niente.
    private var lastWingsWidth: CGFloat = 0
    private var lastDrawerWidth: CGFloat = 0
    private var lastWingsAttached = false
    private var lastDrawerAttached = false
    private var lastWingsGeometry: NotchGeometry?

    init(settings: AppSettings, session: SessionCoordinator) {
        self.settings = settings
        self.session = session
    }

    // MARK: - Avvio

    func start() {
        session.onPhaseChange = { [weak self] phase in
            self?.phaseDidChange(phase)
        }

        // La geometria va letta subito: senza, il primo cambio di fase
        // troverebbe i pannelli senza sapere dove metterli.
        refreshScreen()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshScreen()
                self?.layout(animated: false)
            }
        }

        installLocalKeyMonitor()
        layout(animated: false)
    }

    // MARK: - Comandi

    func expand() {
        guard session.phase.showsDrawer, !ui.isDismissed else { return }
        cancelAutoDismiss()
        ui.expand()
        layout(animated: true)
        activateDrawerIfNeeded()
    }

    func collapse() {
        ui.collapse()
        layout(animated: true)
        if !session.phase.isBusy, session.phase.showsDrawer {
            scheduleAutoDismissIfNeeded()
        }
    }

    /// La X chiude sempre: durante un'elaborazione interrompe anche la sessione.
    func dismiss() {
        cancelAutoDismiss()
        ui.markDismissed()
        if session.phase.isBusy {
            session.cancel()
        } else {
            session.dismiss()
        }
        layout(animated: true)
        updateOutsideClickMonitor()
    }

    /// Click sull'icona della barra dei menu: se c'e' qualcosa da mostrare la fa
    /// comparire, altrimenti la toglie di mezzo.
    func toggleVisibility() {
        if ui.isDismissed {
            ui.beginNewSession()
            layout(animated: true)
        } else if session.phase.showsDrawer {
            dismiss()
        }
    }

    func refreshContent() {
        // Alcune preferenze (come il pallino a riposo) sono passate come
        // argomenti alle viste: ricostruirle evita valori vecchi in memoria.
        refreshScreen()
        lastWingsWidth = -1
        lastDrawerWidth = -1
        layout(animated: false)
        updateOutsideClickMonitor()
    }

    // MARK: - Fasi

    private func phaseDidChange(_ phase: SessionPhase) {
        if phase.isBusy {
            // Solo una nuova acquisizione riparte compatta. I passaggi successivi
            // (finalizzazione -> attesa -> streaming) mantengono l'espansione.
            if case .preparing = phase {
                ui.beginNewSession()
            } else if ui.isDismissed {
                ui.beginNewSession()
            }
            cancelAutoDismiss()
        }

        refreshScreen()
        layout(animated: true)
        updateOutsideClickMonitor()

        if case .answered = phase {
            scheduleAutoDismissIfNeeded()
        }
        if case .failed = phase {
            scheduleAutoDismissIfNeeded()
        }
    }

    // MARK: - Schermo

    private func refreshScreen() {
        let screen = NotchGeometry.targetScreen(followCursor: settings.appearance.followCursorScreen)
        currentScreen = screen
        guard let screen else {
            geometry = nil
            return
        }
        geometry = NotchGeometry.make(
            for: screen,
            forceVirtualNotch: settings.appearance.forceVirtualNotch
        )
    }

    // MARK: - Disposizione

    private func layout(animated: Bool) {
        guard let geometry else { return }

        let drawerVisible = session.phase.showsDrawer && !ui.isDismissed
        let widen = settings.appearance.widenWingsOnExpand
        let preferredWidth = ui.isExpanded
            ? settings.appearance.expandedWidth
            : settings.appearance.peekWidth
        // Un monitor esterno piccolo o una risoluzione scalata non devono
        // lasciare la finestra parzialmente fuori dallo schermo.
        let drawerWidth = geometry.fittingDrawerWidth(preferredWidth)

        // La capsula in alto si allarga fino a coprire la tendina solo quando la
        // tendina e' aperta: e' quello che crea l'illusione del notch che si apre.
        // In peek resta stretta, con le due ali ai lati della fotocamera: coprire
        // mezza barra dei menu per mostrare un indicatore sarebbe invadente.
        let baseWingsWidth = geometry.notchWidth + Theme.Metrics.wingWidth * 2
        let attached = drawerVisible && ui.isExpanded && widen
        let wingsWidth = attached ? max(baseWingsWidth, drawerWidth) : baseWingsWidth
        let wingsVisible = attached
            || session.phase.isBusy
            || session.phase.showsDrawer
            || settings.behavior.showIdleDot

        if wingsVisible {
            updateWings(geometry: geometry, width: wingsWidth, attached: attached, animated: animated)
        } else {
            hideWings()
        }

        if drawerVisible {
            let availableHeight = geometry.availableDrawerHeight(
                bottomInset: 24 + (attached ? 0 : Theme.Metrics.drawerGap)
            )
            let preferredHeight = ui.isExpanded
                ? settings.appearance.maxExpandedHeight
                : peekHeight(width: drawerWidth)
            let height = max(1, min(preferredHeight, availableHeight))
            updateDrawer(
                geometry: geometry,
                width: drawerWidth,
                height: height,
                attached: attached,
                animated: animated
            )
        } else {
            hideDrawer()
        }
    }

    private func updateWings(
        geometry: NotchGeometry,
        width: CGFloat,
        attached: Bool,
        animated: Bool
    ) {
        let panel = wingsPanel ?? makeWingsPanel()
        wingsPanel = panel

        if width != lastWingsWidth || attached != lastWingsAttached || geometry != lastWingsGeometry {
            wingsHost?.rootView = AnyView(makeWingsView(
                geometry: geometry,
                wingsWidth: width,
                attached: attached
            ))
            lastWingsWidth = width
            lastWingsAttached = attached
            lastWingsGeometry = geometry
        }

        setFrame(geometry.wingsFrame(width: width), on: panel, animated: animated)
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    private func updateDrawer(
        geometry: NotchGeometry,
        width: CGFloat,
        height: CGFloat,
        attached: Bool,
        animated: Bool
    ) {
        let panel = drawerPanel ?? makeDrawerPanel()
        drawerPanel = panel

        if width != lastDrawerWidth || attached != lastDrawerAttached {
            drawerHost?.rootView = AnyView(makeDrawerView(attachedToCapsule: attached))
            lastDrawerWidth = width
            lastDrawerAttached = attached
        }

        let frame = geometry.drawerFrame(
            width: width,
            height: height,
            gap: Theme.Metrics.drawerGap,
            flush: attached
        )
        setFrame(frame, on: panel, animated: animated)
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    private func hideDrawer() {
        guard let panel = drawerPanel, panel.isVisible else { return }
        panel.orderOut(nil)
    }

    private func hideWings() {
        guard let panel = wingsPanel, panel.isVisible else { return }
        panel.orderOut(nil)
    }

    private func setFrame(_ frame: CGRect, on panel: NotchPanel, animated: Bool) {
        // Una finestra che insegue l'animazione finirebbe per ritagliare la forma
        // disegnata da SwiftUI: si muove con la stessa durata e una curva che
        // assomiglia a una molla.
        guard animated, !Motion.reduceMotion, panel.isVisible else {
            panel.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Motion.drawerDuration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().setFrame(frame, display: true)
        }
    }

    // MARK: - Costruzione delle viste

    private func makeWingsPanel() -> NotchPanel {
        let panel = NotchPanel()
        let fallbackGeometry = (NSScreen.main ?? NSScreen.screens.first).map {
            NotchGeometry.make(for: $0, forceVirtualNotch: settings.appearance.forceVirtualNotch)
        }
        let host = NSHostingView(rootView: AnyView(
            Group {
                if let geometry = geometry ?? fallbackGeometry {
                    makeWingsView(geometry: geometry, wingsWidth: 0, attached: false)
                } else {
                    Color.clear
                }
            }
        ))
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        // Le ali non ricevono mai un click: quelli devono arrivare alla barra dei menu.
        panel.ignoresMouseEvents = true
        wingsHost = host
        return panel
    }

    private func makeDrawerPanel() -> NotchPanel {
        let panel = NotchPanel()
        let host = NSHostingView(rootView: AnyView(makeDrawerView(attachedToCapsule: false)))
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.ignoresMouseEvents = false
        drawerHost = host
        return panel
    }

    private func makeWingsView(
        geometry: NotchGeometry,
        wingsWidth: CGFloat,
        attached: Bool
    ) -> some View {
        NotchWingsView(
            session: session,
            notchWidth: geometry.notchWidth,
            wingWidth: Theme.Metrics.wingWidth,
            bottomRadius: geometry.capsuleCornerRadii(drawerAttached: attached).bottom,
            showsIdleDot: settings.behavior.showIdleDot
        )
        .frame(width: wingsWidth, height: geometry.menuBarHeight)
    }

    private func makeDrawerView(attachedToCapsule: Bool) -> some View {
        DrawerView(
            session: session,
            ui: ui,
            settings: settings,
            actions: drawerActions,
            attachedToCapsule: attachedToCapsule
        )
        .environment(\.drawerActions, drawerActions)
    }

    // MARK: - Azioni della tendina

    private var drawerActions: DrawerActions {
        DrawerActions(
            expand: { [weak self] in self?.expand() },
            collapse: { [weak self] in self?.collapse() },
            dismiss: { [weak self] in self?.dismiss() },
            copyAnswer: {},
            regenerate: { [weak self] in self?.session.regenerate() },
            newRequest: { [weak self] in
                self?.ui.beginNewSession()
                self?.session.startListening()
            },
            openHistory: {
                HistoryWindowController.shared.show()
            },
            openSettings: { section in
                SettingsWindowController.shared.show(section: section ?? .general)
            },
            submitFollowUp: { [weak self] text in
                self?.session.submitFollowUp(text)
            },
            retry: { [weak self] in self?.session.retry() }
        )
    }

    // MARK: - Altezza del peek

    /// Quanto deve essere alta la tendina chiusa.
    ///
    /// Si misura il testo con lo stesso corpo e la stessa spaziatura che usa
    /// SwiftUI: cosi' la scheda si stringe su una risposta di due righe invece di
    /// restare vuota per meta'.
    private func peekHeight(width: CGFloat) -> CGFloat {
        let contentWidth = width - Theme.Metrics.drawerPadding * 2
        let chrome: CGFloat = 40 + 0.5 + 10 + 12 // intestazione, separatore, margini
        let lineLimit = settings.appearance.peekLineLimit

        switch session.phase {
        case .idle:
            return chrome + 18
        case .preparing:
            return chrome + 18
        case .listening, .finalizing:
            let text = session.liveTranscript.isEmpty ? "Go ahead, speak…" : session.liveTranscript
            return chrome + measuredTextHeight(text, width: contentWidth, lineLimit: lineLimit)
        case .searching:
            return chrome + 18 + measuredTextHeight("x", width: contentWidth, lineLimit: 1)

        case .thinking:
            if session.answer.isEmpty { return chrome + 18 }
            return chrome + measuredTextHeight(
                MarkdownPlainText.flatten(session.answer),
                width: contentWidth,
                lineLimit: lineLimit
            )
        case .streaming, .answered:
            return chrome + measuredTextHeight(
                MarkdownPlainText.flatten(session.answer),
                width: contentWidth,
                lineLimit: lineLimit
            )
        case .failed(let failure):
            return chrome + measuredTextHeight(failure.message, width: contentWidth, lineLimit: 2)
        }
    }

    private func measuredTextHeight(_ text: String, width: CGFloat, lineLimit: Int) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 13)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2.5
        paragraph.lineBreakMode = .byWordWrapping

        let attributed = NSAttributedString(
            string: text,
            attributes: [.font: font, .paragraphStyle: paragraph]
        )
        let bounding = attributed.boundingRect(
            with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let lineHeight = font.ascender - font.descender + paragraph.lineSpacing
        return min(ceil(bounding.height), ceil(lineHeight) * CGFloat(lineLimit))
    }

    // MARK: - Click fuori e tastiera

    private func updateOutsideClickMonitor() {
        let shouldMonitor = session.phase.showsDrawer
            && !ui.isDismissed
            && !session.phase.isBusy

        if shouldMonitor, outsideClickMonitor == nil {
            // Un monitor globale per il mouse non richiede permessi: a differenza
            // della tastiera, il movimento e i click non sono considerati dati
            // sensibili da macOS.
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown]
            ) { [weak self] _ in
                // L'evento non viene letto: `NSEvent` non e' `Sendable` e la
                // posizione del puntatore si ottiene comunque da qui.
                MainActor.assumeIsolated {
                    self?.handleOutsideClick(at: NSEvent.mouseLocation)
                }
            }
        } else if !shouldMonitor, let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    private func handleOutsideClick(at location: CGPoint) {
        guard let drawerPanel, drawerPanel.isVisible else { return }
        guard !drawerPanel.frame.contains(location) else { return }
        guard !(wingsPanel?.frame.contains(location) ?? false) else { return }
        dismiss()
    }

    /// Esc chiude la tendina, ma solo quando la tendina ha il fuoco della
    /// tastiera: un monitor globale per i tasti richiederebbe il permesso
    /// Accessibilita', che Hana non chiede.
    private func installLocalKeyMonitor() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Si legge solo il codice del tasto prima di attraversare il confine
            // di isolamento: `NSEvent` non e' `Sendable` e non puo' passare di la'.
            let keyCode = event.keyCode
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard keyCode == 53, let self else { return false } // Esc
                // Non intercettare Esc nelle impostazioni o in altre app:
                // questo monitor locale rimane installato per tutta la vita di Hana.
                guard let panel = self.drawerPanel, panel.isVisible,
                      panel.isKeyWindow, !self.ui.isDismissed else { return false }
                if self.ui.isExpanded {
                    self.collapse()
                } else {
                    self.dismiss()
                }
                return true
            }
            return handled ? nil : event
        }
    }

    private func activateDrawerIfNeeded() {
        guard let drawerPanel else { return }
        // `makeKeyAndOrderFront` senza `NSApp.activate`: la tendina prende la
        // tastiera senza portare Hana in primo piano.
        drawerPanel.makeKeyAndOrderFront(nil)
    }

    // MARK: - Chiusura automatica

    private func scheduleAutoDismissIfNeeded() {
        guard settings.appearance.autoDismissEnabled, !ui.isExpanded else { return }
        cancelAutoDismiss()
        let delay = settings.appearance.autoDismissDelay
        autoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            while !Task.isCancelled {
                guard let self else { return }
                if self.ui.isExpanded { return }
                if !self.ui.isHovering { break }
                // Il timer non si perde se scade mentre il cursore e' sopra
                // la risposta: chiude quando l'utente smette di leggerla.
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled, let self else { return }
            self.dismiss()
        }
    }

    private func cancelAutoDismiss() {
        autoDismissTask?.cancel()
        autoDismissTask = nil
    }

    // MARK: - Diagnostica

    /// Ricollega l'overlay a un altro coordinatore.
    ///
    /// Serve alla sonda: per provare l'overlay su un file audio bisogna che
    /// osservi quel coordinatore invece di quello dell'app.
    func attach(session newSession: SessionCoordinator) {
        session = newSession
        newSession.onPhaseChange = { [weak self] phase in
            self?.phaseDidChange(phase)
        }
        refreshScreen()
        // Le viste vanno ricostruite: leggono il coordinatore, e quello vecchio
        // non e' piu' quello giusto.
        lastWingsWidth = 0
        lastDrawerWidth = 0
        lastWingsGeometry = nil
        layout(animated: false)
    }

    /// Una fotografia dello stato dei pannelli, per la sonda da riga di comando.
    /// Serve a verificare posizione e visibilita' senza dover guardare lo schermo.
    var diagnosticDescription: String {
        func describe(_ label: String, _ panel: NotchPanel?) -> String {
            guard let panel else { return "\(label)=assente" }
            let frame = panel.frame
            return String(
                format: "%@=(x %.0f y %.0f w %.0f h %.0f) visibile=%@ clickPassano=%@",
                label,
                frame.minX, frame.minY, frame.width, frame.height,
                panel.isVisible ? "si" : "no",
                panel.ignoresMouseEvents ? "si" : "no"
            )
        }

        var parts = [describe("ali", wingsPanel), describe("tendina", drawerPanel)]
        if let geometry {
            parts.append(String(
                format: "notch=(x %.0f w %.0f) barra=%.0f fisico=%@ schermo=%.0fx%.0f",
                geometry.notchRect.minX,
                geometry.notchWidth,
                geometry.menuBarHeight,
                geometry.hasPhysicalNotch ? "si" : "no",
                geometry.screenFrame.width,
                geometry.screenFrame.height
            ))
        } else {
            parts.append("notch=nessuno schermo")
        }
        return parts.joined(separator: " | ")
    }
}
