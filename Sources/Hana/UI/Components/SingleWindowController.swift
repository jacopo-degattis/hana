import AppKit
import SwiftUI

/// Base per le finestre che Hana apre da sola (impostazioni, storico, guida).
///
/// Sono finestre normali, non pannelli: qui l'utente sta lavorando con Hana e
/// vuole il comportamento standard di macOS, con la sua barra del titolo.
@MainActor
class SingleWindowController {

    private var window: NSWindow?

    init() {}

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
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    private func buildWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: makeRootView())
        let window = NSWindow(contentViewController: hosting)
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
