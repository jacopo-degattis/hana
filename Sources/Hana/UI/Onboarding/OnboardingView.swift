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
            case .permissions: "Permissions"
            case .provider: "Model"
            case .tryIt: "Try it"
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
                Text("Press a shortcut, speak, and read the response below the notch.")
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
                Button("Back") {
                    withAnimation(Motion.content) { step = step.previous }
                }
            }

            Spacer()

            Button("Skip introduction") {
                finish()
            }
            .controlSize(.small)

            if step == .tryIt {
                Button("Done") { finish() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Next") {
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
                "Two permissions are needed",
                detail: "Hana uses your microphone and the local macOS dictation model. Audio stays on your Mac; only the text you send reaches the model."
            )

            VStack(spacing: 12) {
                PermissionRow(
                    title: "Microphone",
                    symbolName: "mic",
                    status: environment.permissions.microphone,
                    onRequest: { Task { await environment.permissions.requestMicrophone() } },
                    onOpenSettings: { environment.permissions.openMicrophoneSettings() }
                )
                PermissionRow(
                    title: "Dictation",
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
                    message: "All set. You can continue."
                )
            } else {
                Button("Request both permissions") {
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
                "Choose a provider",
                detail: "Hana supports OpenAI-compatible endpoints. OpenRouter provides access to many models with one key."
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
                    SettingsRow(title: "Address", symbolName: "link") {
                        TextField("", text: .constant(preset.baseURL))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                            .font(.system(size: 12, design: .monospaced))
                            .disabled(true)
                    }
                }

                if preset.requiresKey {
                    SettingsRow(
                        title: "API key",
                        subtitle: preset.docsURL.map { "Si trova su \($0)" },
                        symbolName: "key"
                    ) {
                        SecureField("paste your API key", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                            .onChange(of: apiKey) { _, _ in didSave = false }
                    }
                }

                SettingsRow(title: "Model", symbolName: "cube") {
                    TextField("model-name", text: $model)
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
                            Text("Checking…")
                        }
                    } else {
                        Text("Test connection")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTesting)

                if didSave {
                    Label("Saved", systemImage: "checkmark.circle.fill")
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
                "Try it now",
                detail: "Press the shortcut, say something, and watch the indicators beside the notch."
            )

            VStack(alignment: .leading, spacing: 14) {
                SettingsRow(
                    title: "Your shortcut",
                    subtitle: "Works from any application without additional permissions.",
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
                    Text("Hold the shortcut while speaking, then release it.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Image(systemName: hasHeardSomething ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(hasHeardSomething ? Theme.Status.success : .secondary)
                    Text(hasHeardSomething
                        ? "Voice detected. The response will appear below the notch."
                        : "Waiting for your first request…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            SettingsCard(title: "What to look for") {
                BulletRow("The bars to the left of the notch react to your voice.")
                BulletRow("A ring appears on the right while the model thinks.")
                BulletRow("The panel stays below the notch until you dismiss or expand it.")
                BulletRow("Expand it to read the full response, including formatted Markdown and code.")
            }

            Button("Review the shortcut in settings") {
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
