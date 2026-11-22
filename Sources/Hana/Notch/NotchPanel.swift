import AppKit
import SwiftUI

/// Un pannello che non ruba mai il fuoco all'app in primo piano.
///
/// Hana compare sopra qualunque cosa stia facendo l'utente: se aprire la tendina
/// portasse Hana in primo piano, il cursore sparirebbe dal campo di testo in cui
/// stava scrivendo. `.nonactivatingPanel` evita esattamente questo: la finestra
/// puo' diventare key per ricevere la tastiera, senza attivare l'app.
@MainActor
final class NotchPanel: NSPanel {

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        // L'ombra la disegna SwiftUI, che sa seguire la forma arrotondata.
        hasShadow = false
        // Sopra la barra dei menu, sotto qualunque cosa di sistema piu' urgente.
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovableByWindowBackground = false
        isMovable = false
        // Diventa key solo se dentro c'e' qualcosa che vuole la tastiera.
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
