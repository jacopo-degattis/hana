import Foundation
import ServiceManagement

/// Avvio automatico all'accesso, tramite `SMAppService`.
///
/// Lo stato vero e' quello del sistema, non la nostra preferenza: l'utente puo'
/// disattivare l'elemento di login da Impostazioni di Sistema senza dirlo a
/// Hana. L'interfaccia legge sempre `status`, cosi' non mostra una spunta su
/// qualcosa che non accadra'.
enum LaunchAtLogin {

    enum LaunchError: LocalizedError {
        case registrationFailed(String)

        var errorDescription: String? {
            switch self {
            case .registrationFailed(let message):
                "Non riesco a impostare l'avvio automatico: \(message)"
            }
        }

        var recoverySuggestion: String? {
            "Puoi gestirlo a mano in Impostazioni di Sistema > Generali > Elementi login."
        }
    }

    nonisolated static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// `true` quando macOS ha registrato l'elemento ma aspetta un consenso
    /// dell'utente prima di attivarlo davvero.
    nonisolated static var requiresApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    nonisolated static func set(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        do {
            if enabled {
                guard service.status != .enabled else { return }
                try service.register()
            } else {
                guard service.status != .notRegistered else { return }
                try service.unregister()
            }
        } catch {
            throw LaunchError.registrationFailed(error.localizedDescription)
        }
    }

    /// Apre il pannello di Sistema dove si gestiscono gli elementi di login.
    nonisolated static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
