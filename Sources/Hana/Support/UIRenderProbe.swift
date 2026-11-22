import AppKit
import SwiftUI

/// Rende le viste di Hana in immagini, per poterle guardare senza guardare lo
/// schermo.
///
/// Si avvia con `Hana --render-ui <cartella>` e scrive un PNG per ogni stato.
/// Le viste sono **quelle vere**, non copie: la sessione viene fatta girare con
/// un microfono, un trascrittore e un modello finti, cosi' ogni immagine mostra
/// esattamente quello che si vedrebbe a schermo.
///
/// Serve a giudicare l'aspetto — spaziature, contrasto, allineamenti — in un
/// ambiente senza permesso di registrazione schermo.
@MainActor
enum UIRenderProbe {

    static var outputDirectory: String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--render-ui"), index + 1 < arguments.count else {
            return nil
        }
        return arguments[index + 1]
    }

    private static let sceneWidth: CGFloat = 900
    private static let sceneHeight: CGFloat = 420
    private static let notchWidth: CGFloat = 185
    private static let menuBarHeight: CGFloat = 33

    static func run(environment: AppEnvironment, directory: String) async {
        let root = URL(fileURLWithPath: directory)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        print("── Rendering dell'interfaccia ──────────────────────────")
        print("cartella: \(root.path)")

        let settings = environment.settings
        settings.transcription.localeIdentifier = "it_IT"

        let session = SessionCoordinator(
            settings: settings,
            permissions: environment.permissions,
            keychain: environment.keychain,
            capture: PreviewAudioSource(),
            transcriber: PreviewTranscriber()
        )
        session.requiresSystemPermissions = false
        session.clientFactory = { _ in PreviewLLMClient() }

        let ui = NotchUIState()
        let actions = DrawerActions()
        var written = 0

        // 1. Ascolto.
        session.startListening()
        await waitFor(session, phase: { $0.isCapturingAudio })
        written += renderScene(
            session: session, ui: ui, settings: settings, actions: actions,
            attached: false, expanded: false,
            to: root.appendingPathComponent("01-ascolto.png")
        )

        // 2. Chiusura dell'ascolto: il modello pensa.
        session.finishListening()
        await waitFor(session, phase: { if case .thinking = $0 { true } else { false } })
        written += renderScene(
            session: session, ui: ui, settings: settings, actions: actions,
            attached: false, expanded: false,
            to: root.appendingPathComponent("02-pensando.png")
        )

        // 3. La risposta in arrivo.
        await waitFor(session, phase: { if case .streaming = $0 { true } else { false } })
        try? await Task.sleep(for: .milliseconds(400))
        written += renderScene(
            session: session, ui: ui, settings: settings, actions: actions,
            attached: false, expanded: false,
            to: root.appendingPathComponent("03-scrivendo.png")
        )

        // 4. Risposta conclusa, tendina chiusa.
        await waitFor(session, phase: { $0 == .answered })
        try? await Task.sleep(for: .milliseconds(200))
        written += renderScene(
            session: session, ui: ui, settings: settings, actions: actions,
            attached: false, expanded: false,
            to: root.appendingPathComponent("04-risposta-chiusa.png")
        )

        // 5. Risposta aperta: qui il notch si allarga e le due forme si uniscono.
        ui.expand()
        written += renderScene(
            session: session, ui: ui, settings: settings, actions: actions,
            attached: true, expanded: true,
            to: root.appendingPathComponent("05-risposta-aperta.png")
        )
        ui.collapse()

        // 6. Un guasto.
        let failureSession = SessionCoordinator(
            settings: settings,
            permissions: environment.permissions,
            keychain: environment.keychain,
            capture: PreviewAudioSource(),
            transcriber: PreviewTranscriber(text: "Parlami del meteo di domani")
        )
        failureSession.requiresSystemPermissions = false
        failureSession.clientFactory = { _ in FailingLLMClient() }
        failureSession.startListening()
        await waitFor(failureSession, phase: { $0.isCapturingAudio })
        failureSession.finishListening()
        await waitFor(failureSession, phase: { if case .failed = $0 { true } else { false } })
        written += renderScene(
            session: failureSession, ui: NotchUIState(), settings: settings, actions: actions,
            attached: false, expanded: false,
            to: root.appendingPathComponent("06-guasto.png")
        )

        // 6b. La stessa risposta su uno sfondo scuro: e' il caso in cui il nero
        // della capsula rischia di sparire nella barra dei menu.
        written += renderScene(
            session: failureSession, ui: NotchUIState(), settings: settings, actions: actions,
            attached: false, expanded: false, dark: true,
            to: root.appendingPathComponent("06b-guasto-su-scuro.png")
        )

        // 7. Le ali da sole, ingrandite, per giudicare gli indicatori.
        written += render(
            wingsCloseUp(session: session),
            to: root.appendingPathComponent("07-ali-ingrandite.png")
        )

        // 8. I mattoncini delle impostazioni.
        //
        // Non si disegnano le pagine intere: `ImageRenderer` non sa disegnare
        // `List`, `ScrollView` e `TextField`, che sono dentro ognuna di esse.
        // I mattoncini invece si vedono, ed e' li' che sta il linguaggio visivo.
        written += render(
            SettingsComponentsSample()
                .padding(20)
                .frame(width: 620)
                .background(Color(nsColor: .windowBackgroundColor)),
            to: root.appendingPathComponent("20-impostazioni-componenti.png")
        )

        // 9. Il Markdown da solo, con un testo ricco.
        written += render(
            MarkdownView(text: SampleContent.markdown)
                .padding(16)
                .frame(width: 520)
                .background(Theme.Notch.fill),
            to: root.appendingPathComponent("08-markdown.png")
        )

        print("immagini scritte: \(written)")
        print("────────────────────────────────────────────────────────")
        NSApp.terminate(nil)
    }

    // MARK: - Scene

    /// La scena completa: sfondo, barra dei menu, capsula e tendina.
    private static func renderScene(
        session: SessionCoordinator,
        ui: NotchUIState,
        settings: AppSettings,
        actions: DrawerActions,
        attached: Bool,
        expanded: Bool,
        dark: Bool = false,
        to url: URL
    ) -> Int {
        let drawerWidth = expanded ? settings.appearance.expandedWidth : settings.appearance.peekWidth

        let drawer = DrawerView(
            session: session,
            ui: ui,
            settings: settings,
            actions: actions,
            attachedToCapsule: attached
        )
        .environment(\.drawerActions, actions)

        // L'altezza della tendina chiusa la decide il controller misurando il
        // testo: qui si misura allo stesso modo, cosi' l'immagine mostra le
        // proporzioni vere.
        let naturalHeight = measuredHeight(of: drawer, width: drawerWidth)
        let drawerHeight = expanded
            ? min(settings.appearance.maxExpandedHeight, 380)
            : naturalHeight

        let wingsWidth = attached
            ? max(notchWidth + Theme.Metrics.wingWidth * 2, drawerWidth)
            : notchWidth + Theme.Metrics.wingWidth * 2

        let scene = VStack(spacing: 0) {
            ZStack {
                MenuBarStrip()
                NotchWingsView(
                    session: session,
                    notchWidth: notchWidth,
                    wingWidth: Theme.Metrics.wingWidth,
                    hasPhysicalNotch: true,
                    bottomRadius: attached ? 0 : Theme.Metrics.notchCornerRadius,
                    showsIdleDot: settings.behavior.showIdleDot
                )
                .frame(width: wingsWidth, height: menuBarHeight)
            }
            .frame(height: menuBarHeight)

            drawer
                .frame(width: drawerWidth, height: drawerHeight)
                .padding(.top, attached ? 0 : Theme.Metrics.drawerGap)

            Spacer(minLength: 0)
        }
        .frame(width: sceneWidth, height: sceneHeight)
        .background(DesktopBackdrop(dark: dark))

        print("  \(url.lastPathComponent): tendina \(Int(drawerWidth))×\(Int(drawerHeight)) (misurata \(Int(naturalHeight)))")
        return render(scene, to: url)
    }

    /// Le due ali ingrandite, per giudicare gli indicatori da vicino.
    private static func wingsCloseUp(session: SessionCoordinator) -> some View {
        VStack(spacing: 22) {
            Text("Ali del notch, ingrandite 4×")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))

            HStack(spacing: 0) {
                RecordingIndicator(levels: [0.25, 0.7, 1.0, 0.55, 0.3])
                    .frame(width: 44)
                Color.clear.frame(width: notchWidth)
                ThinkingIndicator(variant: .ring)
                    .frame(width: 44)
            }
            .frame(height: menuBarHeight)
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: 0, bottomLeadingRadius: 12,
                    bottomTrailingRadius: 12, topTrailingRadius: 0,
                    style: .continuous
                )
                .fill(Theme.Notch.fill)
            )
            .scaleEffect(4, anchor: .top)
            .frame(height: menuBarHeight * 4)

            HStack(spacing: 40) {
                VStack(spacing: 10) {
                    RecordingIndicator(levels: [0.25, 0.7, 1.0, 0.55, 0.3])
                    Text("registrazione").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
                VStack(spacing: 10) {
                    ThinkingIndicator(variant: .ring)
                    Text("pensiero").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
                VStack(spacing: 10) {
                    ThinkingIndicator(variant: .dots)
                    Text("scrittura").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
            }
            .scaleEffect(3)
        }
        .padding(30)
        .frame(width: sceneWidth, height: sceneHeight)
        .background(DesktopBackdrop())
    }

    private static func render(_ view: some View, to url: URL) -> Int {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2

        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            print("  \(url.lastPathComponent): non riuscito")
            return 0
        }

        do {
            try png.write(to: url)
            return 1
        } catch {
            print("  \(url.lastPathComponent): \(error.localizedDescription)")
            return 0
        }
    }

    /// L'altezza naturale di una vista a una larghezza data, secondo SwiftUI.
    private static func measuredHeight(of view: some View, width: CGFloat) -> CGFloat {
        let renderer = ImageRenderer(content: view.frame(width: width))
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = 1
        return renderer.nsImage?.size.height ?? 0
    }

    private static func waitFor(
        _ session: SessionCoordinator,
        phase matches: (SessionPhase) -> Bool,
        timeout: TimeInterval = 8
    ) async {
        var waited = 0.0
        while !matches(session.phase), waited < timeout {
            try? await Task.sleep(for: .milliseconds(50))
            waited += 0.05
        }
    }
}

/// Un modello finto che fallisce, per disegnare lo stato di errore.
@MainActor
final class FailingLLMClient: LLMClient {
    func stream(_ request: LLMRequest) -> AsyncThrowingStream<LLMDelta, Error> {
        AsyncThrowingStream { $0.finish(throwing: LLMError.unauthorized("La chiave API non è stata accettata.")) }
    }
    func listModels() async throws -> [String] { [] }
    func probe() async -> ConnectionReport { .failure(LLMError.missingAPIKey) }
}

/// Un fondo che assomiglia a un desktop: il nero della capsula va giudicato su
/// qualcosa di credibile, non su un fondo bianco.
private struct DesktopBackdrop: View {
    var dark = false

    var body: some View {
        if dark {
            // Uno sfondo scuro, come un desktop con un tema notturno: e' il caso
            // in cui il nero della capsula rischia di sparire nella barra dei menu.
            LinearGradient(
                colors: [
                    Color(white: 0.02),
                    Color(white: 0.05),
                    Color(white: 0.03),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.19, blue: 0.32),
                    Color(red: 0.32, green: 0.24, blue: 0.40),
                    Color(red: 0.55, green: 0.33, blue: 0.36),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

/// La barra dei menu, con qualche voce finta per giudicare il contrasto.
private struct MenuBarStrip: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).opacity(0.45)

            HStack(spacing: 18) {
                HStack(spacing: 16) {
                    Image(systemName: "apple.logo")
                    Text("Finder").font(.system(size: 12, weight: .medium))
                    Text("File").font(.system(size: 12))
                    Text("Modifica").font(.system(size: 12))
                }
                Spacer()
                HStack(spacing: 12) {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75")
                    Image(systemName: "magnifyingglass")
                    Text("ven 20 nov").font(.system(size: 12))
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 14)
        }
    }
}

/// Testi di esempio per le immagini di prova.
enum SampleContent {
    static let markdown = """
    # Titolo di prova

    Un paragrafo con **grassetto**, *corsivo*, `codice inline` e un [link](https://example.com).

    ## Elenco

    - primo punto
    - secondo punto con una riga abbastanza lunga da andare a capo e far vedere come si comporta il rientro

    1. primo
    2. secondo

    > Una citazione, per vedere come si stacca dal resto.

    ```swift
    struct Esempio {
        let valore: Int
    }
    ```

    | Nome | Valore |
    | --- | --- |
    | uno | 1 |
    | due | 2 |
    """
}

/// I mattoncini del linguaggio visivo delle impostazioni, messi uno accanto
/// all'altro per poterli giudicare insieme.
private struct SettingsComponentsSample: View {

    @State private var toggle = true
    @State private var text = "https://openrouter.ai/api/v1"
    @State private var combo = KeyCombo.default

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Generale")
                .font(Theme.Font.settingsTitle(20))

            SettingsCard(
                title: "Avvio",
                footnote: "Le note sotto i gruppi spiegano cosa succede, senza occupare spazio nella riga."
            ) {
                SettingsRow(
                    title: "Apri Hana all'accesso",
                    subtitle: "Hana si avvia da sola e resta nella barra dei menu.",
                    symbolName: "power"
                ) {
                    Toggle("", isOn: $toggle).labelsHidden()
                }

                SettingsRow(title: "Indirizzo", subtitle: "Di solito termina con /v1", symbolName: "link") {
                    TextField("https://…/v1", text: $text)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                }

                SettingsRow(title: "Temperature", subtitle: "0.7") {
                    Slider(value: .constant(0.7), in: 0...2).frame(width: 180)
                }

                SettingsRow(title: "Microfono", symbolName: "mic") {
                    HStack(spacing: 8) {
                        StatusPill(status: .granted)
                        StatusPill(status: .denied)
                        StatusPill(status: .notDetermined)
                    }
                }

                SettingsRow(title: "Scorciatoia globale", symbolName: "command") {
                    KeyComboRecorderView(combo: $combo)
                }

                InlineNotice(
                    symbolName: "exclamationmark.triangle",
                    tint: Theme.Status.warning,
                    message: "Questa combinazione è già usata da macOS.",
                    actionTitle: "Scegline un'altra",
                    action: {}
                )

                ConnectionReportView(report: .success(
                    "Connessione riuscita",
                    detail: "Risposta in 312 ms · 214 modelli disponibili",
                    latency: 0.312,
                    modelCount: 214
                ))

                ConnectionReportView(report: .failure(LLMError.missingAPIKey))
            }
        }
    }
}
