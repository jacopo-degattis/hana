import SwiftUI

/// La guida introduttiva: tre passi, e alla fine Hana funziona.
///
/// Ogni passo verifica da solo di essere stato completato, invece di limitarsi a
/// spiegare: chi arriva in fondo ha davvero i permessi, un provider che risponde
/// e una scorciatoia provata.
struct OnboardingView: View {

    var onFinish: () -> Void

    private let environment = AppEnvironment.shared

    @State private var step: Step = .permissions

    enum Step: Int, CaseIterable {
        case permissions
        case provider
        case tryIt

        var title: String {
            switch self {
            case .permissions: "Permessi"
            case .provider: "Modello"
            case .tryIt: "Prova"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            ScrollView {
                content
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            footer
        }
        .frame(width: 620, height: 520)
    }

    // MARK: - Intestazione

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: HanaMark.coloredImage(size: 40, color: .controlAccentColor))

            VStack(alignment: .leading, spacing: 2) {
                Text("Hana")
                    .font(Theme.Font.settingsTitle(20))
                Text("Premi una scorciatoia, parla, leggi la risposta dal notch.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.rawValue) { candidate in
                    Capsule()
                        .fill(candidate.rawValue <= step.rawValue ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(width: candidate == step ? 22 : 8, height: 8)
                        .animation(Motion.content, value: step)
                }
            }
        }
        .padding(20)
    }

    // MARK: - Contenuto

    @ViewBuilder
    private var content: some View {
        switch step {
        case .permissions: PermissionsStep()
        case .provider: ProviderStep()
        case .tryIt: TryItStep()
        }
    }

    // MARK: - Piede

    private var footer: some View {
        HStack {
            if step != .permissions {
                Button("Indietro") {
                    withAnimation(Motion.content) { step = step.previous }
                }
            }

            Spacer()

            Button("Salta la guida") {
                finish()
            }
            .controlSize(.small)

            if step == .tryIt {
                Button("Fine") { finish() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Avanti") {
                    withAnimation(Motion.content) { step = step.next }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }

    private func finish() {
        environment.settings.hasCompletedOnboarding = true
        onFinish()
    }
}

private extension OnboardingView.Step {
    var next: Self { Self(rawValue: rawValue + 1) ?? self }
    var previous: Self { Self(rawValue: rawValue - 1) ?? self }
}

// MARK: - Passo 1: permessi

private struct PermissionsStep: View {

    private let environment = AppEnvironment.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepTitle(
                "Servono due permessi",
                detail: "Hana ascolta dal microfono e trascrive con il modello di dettatura di macOS. L'audio non lascia il tuo Mac: l'unica cosa che esce è il testo che decidi di inviare al modello."
            )

            VStack(spacing: 12) {
                PermissionRow(
                    title: "Microfono",
                    symbolName: "mic",
                    status: environment.permissions.microphone,
                    onRequest: { Task { await environment.permissions.requestMicrophone() } },
                    onOpenSettings: { environment.permissions.openMicrophoneSettings() }
                )
                PermissionRow(
                    title: "Dettatura",
                    symbolName: "waveform",
                    status: environment.permissions.speech,
                    onRequest: { Task { await environment.permissions.requestSpeech() } },
                    onOpenSettings: { environment.permissions.openSpeechSettings() }
                )
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            if environment.permissions.canListen {
                InlineNotice(
                    symbolName: "checkmark.circle.fill",
                    tint: Theme.Status.success,
                    message: "Tutto a posto: puoi passare avanti."
                )
            } else {
                Button("Chiedi entrambi i permessi") {
                    Task { await environment.permissions.requestAll() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

// MARK: - Passo 2: provider

private struct ProviderStep: View {

    private let environment = AppEnvironment.shared

    @State private var presetID = "openrouter"
    @State private var apiKey = ""
    @State private var model = ""
    @State private var report: ConnectionReport?
    @State private var isTesting = false
    @State private var didSave = false

    private var preset: ProviderPreset {
        ProviderPreset.preset(id: presetID) ?? .openRouter
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepTitle(
                "Scegli chi risponde",
                detail: "Hana parla con qualunque endpoint compatibile con OpenAI. OpenRouter è il più comodo perché con una sola chiave dà accesso a moltissimi modelli."
            )

            VStack(alignment: .leading, spacing: 14) {
                SettingsRow(title: "Provider", symbolName: "brain") {
                    Picker("", selection: $presetID) {
                        ForEach(ProviderPreset.all) { candidate in
                            Text(candidate.name).tag(candidate.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                    .onChange(of: presetID) { _, _ in
                        model = preset.defaultModel
                        report = nil
                        didSave = false
                    }
                }

                if preset.kind == .openAICompatible {
                    SettingsRow(title: "Indirizzo", symbolName: "link") {
                        TextField("", text: .constant(preset.baseURL))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                            .font(.system(size: 12, design: .monospaced))
                            .disabled(true)
                    }
                }

                if preset.requiresKey {
                    SettingsRow(
                        title: "Chiave API",
                        subtitle: preset.docsURL.map { "Si trova su \($0)" },
                        symbolName: "key"
                    ) {
                        SecureField("incolla qui la chiave", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                            .onChange(of: apiKey) { _, _ in didSave = false }
                    }
                }

                SettingsRow(title: "Modello", symbolName: "cube") {
                    TextField("nome-del-modello", text: $model)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 260)
                        .font(.system(size: 12, design: .monospaced))
                        .onChange(of: model) { _, _ in didSave = false }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            HStack(spacing: 10) {
                Button {
                    Task { await test() }
                } label: {
                    if isTesting {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Verifico…")
                        }
                    } else {
                        Text("Verifica connessione")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTesting)

                if didSave {
                    Label("Salvato", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.Status.success)
                }
            }

            if let report {
                ConnectionReportView(report: report)
            }

            if !preset.note.isNilOrEmpty {
                Text(preset.note ?? "")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .onAppear {
            if model.isEmpty { model = preset.defaultModel }
        }
    }

    private func test() async {
        isTesting = true
        report = nil

        // La configurazione si salva prima di provarla: cosi' quello che si
        // verifica e' esattamente quello che Hana usera'.
        save()

        let client: LLMClient = preset.kind == .appleOnDevice
            ? FoundationModelsClient(instructions: environment.settings.systemPrompt)
            : OpenAICompatibleClient(provider: environment.settings.activeProvider, keychain: environment.keychain)

        report = await client.probe()
        isTesting = false
    }

    private func save() {
        var provider = ProviderConfig(preset: preset)
        if provider.model.isEmpty { provider.model = model }
        if !model.isEmpty { provider.model = model }

        environment.settings.upsert(provider)
        environment.settings.activeProviderID = provider.id
        environment.session.refreshProviderLabels()

        if preset.requiresKey, !apiKey.isEmpty {
            try? environment.keychain.setSecret(apiKey, for: provider.keychainAccount)
        }
        didSave = true
    }
}

private extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool {
        switch self {
        case .none: true
        case .some(let value): value.isEmpty
        }
    }
}

// MARK: - Passo 3: prova

private struct TryItStep: View {

    private let environment = AppEnvironment.shared

    @State private var hasHeardSomething = false
    @State private var lastPhase: SessionPhase = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepTitle(
                "Prova adesso",
                detail: "Premi la scorciatoia, di' qualcosa e guarda cosa succede ai lati del notch."
            )

            VStack(alignment: .leading, spacing: 14) {
                SettingsRow(
                    title: "La tua scorciatoia",
                    subtitle: "Funziona da qualunque applicazione, senza chiedere altri permessi.",
                    symbolName: "command"
                ) {
                    Text(environment.hotKeys.combo.displayString)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                        )
                }

                if environment.settings.behavior.activationMode == .pushToTalk {
                    Text("Tieni premuta la scorciatoia mentre parli, poi rilasciala.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Image(systemName: hasHeardSomething ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(hasHeardSomething ? Theme.Status.success : .secondary)
                    Text(hasHeardSomething
                        ? "Ho sentito la tua voce. La risposta comparirà sotto il notch."
                        : "In attesa della prima richiesta…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            SettingsCard(title: "Cosa guardare") {
                BulletRow("Le barre rosse a sinistra del notch si muovono con la tua voce.")
                BulletRow("A destra compare un anello mentre il modello pensa.")
                BulletRow("La tendina sotto il notch resta finché non la scarti o la apri.")
                BulletRow("Aprendola si legge tutto, con il codice e il Markdown resi bene.")
            }

            Button("Rivedi la scorciatoia nelle impostazioni") {
                SettingsWindowController.shared.show(section: .shortcut)
            }
            .controlSize(.small)
        }
        .onAppear {
            environment.session.onPhaseChange = { phase in
                lastPhase = phase
                if phase.isCapturingAudio || phase.showsDrawer {
                    hasHeardSomething = true
                }
            }
        }
    }
}

// MARK: - Pezzi comuni

private struct StepTitle: View {
    let title: String
    let detail: String

    init(_ title: String, detail: String) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(Theme.Font.settingsTitle(18))
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct BulletRow: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•")
                .foregroundStyle(.secondary)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
