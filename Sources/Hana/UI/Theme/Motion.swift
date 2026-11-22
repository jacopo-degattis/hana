import AppKit
import SwiftUI

/// Le animazioni di Hana, in un unico posto.
///
/// Se l'utente ha attivato "Riduci movimento" le molle diventano dissolvenze
/// brevi: l'interfaccia resta reattiva ma smette di scattare.
enum Motion {

    nonisolated static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Apertura e chiusura della tendina: una molla morbida, senza rimbalzo.
    static var drawer: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.34, dampingFraction: 0.82)
    }

    /// Le ali del notch reagiscono piu' in fretta: sono un segnale di stato.
    static var wings: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.22, dampingFraction: 0.9)
    }

    /// Cambio di contenuto dentro la tendina.
    static var content: Animation {
        .easeOut(duration: reduceMotion ? 0.10 : 0.18)
    }

    /// Comparsa e scomparsa di un elemento.
    static var fade: Animation {
        .easeOut(duration: reduceMotion ? 0.10 : 0.20)
    }

    /// Durata in secondi dell'animazione di apertura, per chi deve sincronizzarsi.
    static var drawerDuration: TimeInterval { reduceMotion ? 0.16 : 0.38 }

    /// Hover su un controllo.
    static var hover: Animation { .easeOut(duration: 0.14) }
}
