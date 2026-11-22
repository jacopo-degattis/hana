import AppKit
import Observation
import SwiftUI

/// Quale sezione delle impostazioni e' aperta.
///
/// Esiste perche' la finestra si apre da fuori — dal menu, o da un errore che
/// suggerisce dove rimediare — e in quel caso deve aprirsi gia' sulla scheda
/// giusta.
@MainActor
@Observable
final class SettingsNavigation {
    var section: SettingsSection = .general
}

/// La finestra delle impostazioni.
///
/// Una finestra normale, non un pannello: qui l'utente sta configurando Hana e
/// si aspetta il comportamento standard di macOS.
@MainActor
final class SettingsWindowController: SingleWindowController {

    static let shared = SettingsWindowController()

    let navigation = SettingsNavigation()

    override var title: String { "Impostazioni Hana" }
    override var contentSize: NSSize { NSSize(width: 880, height: 620) }
    override var minimumSize: NSSize? { NSSize(width: 800, height: 540) }

    /// Apre la finestra su una sezione precisa.
    func show(section: SettingsSection) {
        navigation.section = section
        show()
    }

    override func makeRootView() -> AnyView {
        AnyView(SettingsRootView(navigation: navigation))
    }
}
