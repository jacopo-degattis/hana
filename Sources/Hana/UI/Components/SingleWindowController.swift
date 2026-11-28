import AppKit
import SwiftUI

/// Base per le finestre che Hana apre da sola (impostazioni, storico, guida).
///
/// Sono finestre normali, non pannelli: qui l'utente sta lavorando con Hana e
/// vuole il comportamento standard di macOS, con la sua barra del titolo.
@MainActor
class SingleWindowController: NSObject, NSWindowDelegate {

    private var window: NSWindow?
    private static var openWindows: Set<ObjectIdentifier> = []

    override init() { super.init() }

    var title: String { "Hana" }
    var contentSize: NSSize { NSSize(width: 760, height: 540) }
    var styleMask: NSWindow.StyleMask { [.titled, .closable, .miniaturizable, .resizable] }
    var minimumSize: NSSize? { nil }

    /// La vista da ospitare. Sovrascritta dalle sottoclassi.
    func makeRootView() -> AnyView { AnyView(EmptyView()) }

    /// Chiamata ogni volta che la finestra viene mostrata, per rinfrescare i dati.
    func willShow() {}

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        if window == nil {
            window = buildWindow()
        }
        willShow()
        if let window {
            Self.openWindows.insert(ObjectIdentifier(window))
        }
        NSApp.setActivationPolicy(.regular)
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
        // Il comando puo' arrivare dalla barra dei menu mentre un'altra app e'
        // attiva: portare avanti la finestra di Hana da solo non la attiva.
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closingWindow = notification.object as? NSWindow else { return }
        Self.openWindows.remove(ObjectIdentifier(closingWindow))
        if Self.openWindows.isEmpty {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func buildWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: makeRootView())
        let window = NSWindow(contentViewController: hosting)
        window.delegate = self
        window.title = title
        window.styleMask = styleMask
        window.setContentSize(contentSize)
        if let minimumSize {
            window.contentMinSize = minimumSize
        }
        // La finestra sopravvive alla chiusura: riaprirla deve mostrare la stessa
        // istanza, con lo stato dov'e' rimasta.
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.center()
        return window
    }
}
