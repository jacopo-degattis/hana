import AppKit

/// Il ciclo di vita dell'app.
///
/// Fa poche cose: accende l'ambiente, si accorge dei cambi di schermo e decide
/// se mostrare la guida introduttiva al primo avvio.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// Costruito alla prima richiesta: generare l'icona da riga di comando non
    /// deve accendere la barra dei menu.
    private lazy var environment = AppEnvironment.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Il menu principale va installato prima di qualunque finestra: e' quello
        // che rende funzionanti ⌘C, ⌘V e le altre scorciatoie di modifica.
        // Un'app agente non lo mostra, ma senza di esso i campi di testo non
        // ricevono il comando "incolla".
        NSApp.mainMenu = MainMenu.build(settingsAction: #selector(openSettings))

        // Le sonde che non hanno bisogno dell'ambiente girano prima di
        // costruirlo, cosi' non lasciano tracce visibili.
        if let path = IconBuilder.requestedPath {
            IconBuilder.run(outputPath: path)
            return
        }

        if let directory = UIRenderProbe.outputDirectory {
            environment.start()
            Task { @MainActor in
                await UIRenderProbe.run(environment: environment, directory: directory)
            }
            return
        }

        environment.start()
        observeScreenChanges()

        if OverlayProbe.isRequested {
            Task { @MainActor in
                await OverlayProbe.run(environment: environment)
            }
            return
        }

        if KeychainProbe.isRequested {
            Task { @MainActor in
                await KeychainProbe.run()
            }
            return
        }

        if MenuProbe.isRequested {
            MenuProbe.run()
            return
        }

        if let file = TranscriptionProbe.requestedFile {
            Task { @MainActor in
                await TranscriptionProbe.run(environment: environment, file: file)
            }
            return
        }

        if let seconds = MicrophoneProbe.seconds {
            Task { @MainActor in
                await MicrophoneProbe.run(environment: environment, seconds: seconds)
            }
            return
        }

        if let probe = SessionProbe.arguments {
            Task { @MainActor in
                await SessionProbe.run(
                    environment: environment,
                    file: probe.file,
                    baseURL: probe.baseURL,
                    searchURL: probe.searchURL,
                    model: probe.model
                )
            }
            return
        }

        if let probe = LLMProbe.arguments {
            Task { @MainActor in
                await LLMProbe.run(environment: environment, url: probe.url, model: probe.model)
            }
            return
        }

        if !environment.settings.hasCompletedOnboarding {
            // Un istante di respiro: se l'onboarding comparisse prima che l'icona
            // della barra dei menu sia disegnata, sembrerebbe un'app che appare
            // dal nulla.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                OnboardingWindowController.shared.show()
            }
        }
    }

    /// Hana non ha finestre "principali": chiudere l'ultima non deve chiudere l'app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Riapre l'app quando l'utente la lancia di nuovo dal Finder mentre e' gia'
    /// in esecuzione: senza questo, il secondo lancio non farebbe nulla.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.app.info("Hana in chiusura")
    }

    /// Voce "Impostazioni…" del menu applicazione (⌘,).
    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    // MARK: - Schermi

    private func observeScreenChanges() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                Log.ui.debug("Configurazione degli schermi cambiata")
            }
        }
    }
}
