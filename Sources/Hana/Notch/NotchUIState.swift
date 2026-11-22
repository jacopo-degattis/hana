import AppKit
import SwiftUI

/// Lo stato puramente visivo dell'overlay.
///
/// Separato dallo stato della sessione: `SessionCoordinator` sa *cosa* sta
/// succedendo, questo sa solo come e' disposta la tendina. Tenerli distinti
/// significa che aprire e chiudere la tendina non tocca la conversazione, e che
/// una sessione nuova non eredita la disposizione di quella precedente.
@MainActor
@Observable
final class NotchUIState {

    /// La tendina e' aperta in modalita' estesa.
    private(set) var isExpanded = false
    /// Il puntatore e' sopra la tendina.
    var isHovering = false
    /// L'utente ha scartato la tendina: non deve ricomparire da sola.
    private(set) var isDismissed = false
    /// Il campo di follow-up ha il fuoco.
    var isComposing = false

    /// `true` quando la tendina occupa spazio a schermo.
    var isVisible = false

    func expand() {
        guard !isExpanded else { return }
        isExpanded = true
    }

    func collapse() {
        guard isExpanded else { return }
        isExpanded = false
    }

    func toggleExpanded() {
        isExpanded.toggle()
    }

    /// L'utente ha scartato: la tendina sparisce e resta nascosta.
    func markDismissed() {
        isDismissed = true
        isExpanded = false
        isComposing = false
    }

    /// Una sessione nuova azzera tutto, compreso lo scarto.
    func beginNewSession() {
        isDismissed = false
        isExpanded = false
        isHovering = false
        isComposing = false
    }
}
