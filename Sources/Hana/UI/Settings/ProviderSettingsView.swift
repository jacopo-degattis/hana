import SwiftUI

/// I provider: chi risponde alle domande di Hana.
struct ProviderSettingsView: View {

    private let environment = AppEnvironment.shared

    @State private var selection: UUID?
    @State private var apiKey = ""
    @State private var showsKey = false
    @State private var models: [String] = []
    @State private var isLoadingModels = false
    @State private var modelError: String?
    @State private var report: ConnectionReport?
    @State private var isTesting = false
    @State private var keySaveTask: Task<Void, Never>?

    var body: some View {
        @Bindable var settings = environment.settings

        HStack(spacing: 0) {
            providerList
            Divider()
            detail
        }
        .onAppear {
            if selection == nil { selection = settings.activeProviderID }
            loadKey()
        }
        .onChange(of: selection) { _, _ in
            models = []
            modelError = nil
            report = nil
            loadKey()
        }
    }

    // MARK: - Elenco

    private var providerList: some View {
        @Bindable var settings = environment.settings

        return VStack(alignment: .leading, spacing: 0) {
            List(selection: $selection) {
                ForEach(settings.providers) { provider in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(provider.id == settings.activeProviderID ? Theme.Status.success : Color.secondary.opacity(0.35))
                            .frame(width: 6, height: 6)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(provider.name)
                                .lineLimit(1)
                            Text(provider.model.isEmpty ? "no model" : provider.model)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .tag(provider.id)
                }
            }
            .listStyle(.sidebar)

            Divider()

            Menu {
                ForEach(ProviderPreset.all) { preset in
                    Button(preset.name) {
                        let provider = ProviderConfig(preset: preset)
                        settings.providers.append(provider)
                        selection = provider.id
                    }
                }
            } label: {
                Label("Add provider", systemImage: "plus")
                    .font(.callout)
            }
            .menuStyle(.borderlessButton)
            .padding(10)
        }
        .frame(width: 210)
    }

    // MARK: - Dettaglio

    @ViewBuilder
    private var detail: some View {
        if let index = selectedIndex {
            form(index: index)
        } else {
            SettingsPane(title: "Provider", subtitle: "Select a provider from the list or add one.") {
                EmptyView()
            }
        }
    }

    private func form(index: Int) -> some View {
        @Bindable var settings = environment.settings
        let provider = settings.providers[index]

        return SettingsPane(
            title: provider.name,
            subtitle: provider.preset?.note ?? "An OpenAI-compatible endpoint."
        ) {
            SettingsCard(title: "Identity") {
                SettingsRow(title: "Name", symbolName: "tag") {
                    TextField("", text: $settings.providers[index].name)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }

                SettingsRow(
                    title: "Use this provider",
                    subtitle: settings.activeProviderID == provider.id
                        ? "Hana is using this provider."
                        : "Use this provider for future requests."
                ) {
                    if settings.activeProviderID == provider.id {
                        Label("Active", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.Status.success)
                    } else {
                        Button("Activate") {
                            settings.activeProviderID = provider.id
                            environment.session.refreshProviderLabels()
                        }
                        .controlSize(.small)
                    }
                }

                HStack(spacing: 10) {
                    Button("Duplicate") {
                        settings.duplicate(provider)
                    }
                    .controlSize(.small)

                    Button("Delete", role: .destructive) {
                        let id = provider.id
                        if settings.remove(provider) {
                            selection = settings.activeProviderID
                            try? environment.keychain.deleteSecret(for: id.uuidString)
                        }
                    }
                    .controlSize(.small)
                    .disabled(settings.providers.count <= 1)

                    if let url = provider.preset?.docsURL, let link = URL(string: url) {
                        Link("Where to find your key", destination: link)
                            .font(.caption)
                    }
                }
            }

            if provider.kind == .openAICompatible {
                connectionCard(index: index)
                modelCard(index: index)
                generationCard(index: index)
            } else {
                SettingsCard(title: "Apple model") {
                    Text("This model runs on your Mac without a network connection or API key.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    generationCard(index: index)
                }
            }

            verificationCard
        }
    }

    // MARK: - Connessione

    private func connectionCard(index: Int) -> some View {
        @Bindable var settings = environment.settings
        let provider = settings.providers[index]

        return SettingsCard(
            title: "Connection",
            footnote: provider.requiresKey
                ? "The key stays in macOS Keychain, never in plain text on disk or in logs."
                : "This provider does not require an API key."
        ) {
            SettingsRow(title: "Address", subtitle: "Usually ends in /v1", symbolName: "link") {
                TextField("https://…/v1", text: $settings.providers[index].baseURL)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                    .font(.system(size: 12, design: .monospaced))
            }

            if provider.requiresKey {
                SettingsRow(title: "API key", symbolName: "key") {
                    HStack(spacing: 6) {
                        if showsKey {
                            TextField("sk-…", text: keyBinding(for: provider))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                                .font(.system(size: 12, design: .monospaced))
                        } else {
                            SecureField("sk-…", text: keyBinding(for: provider))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                        }

                        Button {
                            showsKey.toggle()
                        } label: {
                            Image(systemName: showsKey ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                        .help(showsKey ? "Hide" : "Show")
                    }
                }
            }
        }
    }

    // MARK: - Modello

    private func modelCard(index: Int) -> some View {
        @Bindable var settings = environment.settings

        return SettingsCard(
            title: "Model",
            footnote: modelError
        ) {
            SettingsRow(title: "Model", symbolName: "brain") {
                HStack(spacing: 6) {
                    if models.isEmpty {
                        TextField("model-name", text: $settings.providers[index].model)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                            .font(.system(size: 12, design: .monospaced))
                    } else {
                        Picker("", selection: $settings.providers[index].model) {
                            // Il modello configurato potrebbe non comparire
                            // nell'elenco: va comunque mostrato, altrimenti
                            // sembrerebbe che non ce ne sia nessuno.
                            if !models.contains(settings.providers[index].model) {
                                Text(settings.providers[index].model.isEmpty ? "—" : settings.providers[index].model)
                                    .tag(settings.providers[index].model)
                            }
                            ForEach(models, id: \.self) { model in
                                Text(model).tag(model)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240)
                    }

                    Button {
                        Task { await loadModels() }
                    } label: {
                        if isLoadingModels {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(isLoadingModels)
                    .help("Fetch available models from the provider")
                }
            }
        }
    }

    // MARK: - Generazione

    private func generationCard(index: Int) -> some View {
        @Bindable var settings = environment.settings

        return SettingsCard(
            title: "Response settings",
            footnote: "Lower temperature makes responses more predictable; higher temperature makes them more varied."
        ) {
            SettingsRow(
                title: "Temperature",
                subtitle: String(format: "%.1f", settings.providers[index].temperature)
            ) {
                Slider(value: $settings.providers[index].temperature, in: 0...2, step: 0.1)
                    .frame(width: 180)
            }

            SettingsRow(
                title: "Token limit",
                subtitle: settings.providers[index].maxTokens == nil
                    ? "No limit: the provider decides."
                    : "\(settings.providers[index].maxTokens ?? 0) token al massimo"
            ) {
                HStack(spacing: 8) {
                    if let tokens = settings.providers[index].maxTokens {
                        Stepper(value: Binding(
                            get: { tokens },
                            set: { settings.providers[index].maxTokens = $0 }
                        ), in: 64...32000, step: 64) {
                            EmptyView()
                        }
                        .frame(width: 90)
                    }
                    Toggle("Limit", isOn: Binding(
                        get: { settings.providers[index].maxTokens != nil },
                        set: { settings.providers[index].maxTokens = $0 ? 2048 : nil }
                    ))
                    .toggleStyle(.checkbox)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("System prompt")
                    Spacer()
                    Button("Restore default") {
                        settings.providers[index].systemPromptOverride = nil
                    }
                    .controlSize(.small)
                    .disabled(settings.providers[index].systemPromptOverride == nil)
                }

                TextEditor(text: Binding(
                    get: { settings.providers[index].systemPromptOverride ?? settings.systemPrompt },
                    set: { settings.providers[index].systemPromptOverride = $0 }
                ))
                .font(.system(size: 12))
                .frame(height: 110)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )

                if settings.providers[index].systemPromptOverride != nil {
                    Text("This provider uses a custom prompt instead of the global prompt.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Verifica

    private var verificationCard: some View {
        SettingsCard(
            title: "Test",
            footnote: "Sends a test request to check your provider configuration."
        ) {
            HStack(spacing: 10) {
                Button {
                    Task { await runProbe() }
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

                if let report {
                    ConnectionReportView(report: report)
                }
            }
        }
    }

    // MARK: - Logica

    private var selectedIndex: Int? {
        environment.settings.providers.firstIndex { $0.id == selection }
    }

    private func loadKey() {
        guard let index = selectedIndex else { return }
        let provider = environment.settings.providers[index]
        apiKey = environment.keychain.secret(for: provider.keychainAccount) ?? ""
    }

    private func keyBinding(for provider: ProviderConfig) -> Binding<String> {
        Binding(get: { apiKey }, set: { value in
            apiKey = value
            scheduleKeySave(provider: provider)
        })
    }

    /// Salva la chiave poco dopo l'ultima digitazione, invece che a ogni tasto.
    private func scheduleKeySave(provider: ProviderConfig) {
        keySaveTask?.cancel()
        let key = apiKey
        let account = provider.keychainAccount
        keySaveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            do {
                try environment.keychain.setSecret(key, for: account)
            } catch {
                Log.store.error("Chiave non salvata: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func loadModels() async {
        guard let index = selectedIndex else { return }
        isLoadingModels = true
        modelError = nil

        let provider = environment.settings.providers[index]
        let client = OpenAICompatibleClient(provider: provider, keychain: environment.keychain)
        do {
            models = try await client.listModels()
            if models.isEmpty {
                modelError = "The provider returned no models. Enter one manually."
            }
        } catch {
            modelError = error.localizedDescription
        }

        isLoadingModels = false
    }

    private func runProbe() async {
        guard let index = selectedIndex else { return }
        isTesting = true
        report = nil

        let provider = environment.settings.providers[index]
        let client: LLMClient = switch provider.kind {
        case .openAICompatible: OpenAICompatibleClient(provider: provider, keychain: environment.keychain)
        case .appleOnDevice: FoundationModelsClient(instructions: "")
        }

        report = await client.probe()
        isTesting = false
    }
}

/// L'esito di una verifica, in una riga leggibile.
struct ConnectionReportView: View {

    let report: ConnectionReport

    private var tint: Color {
        switch report.outcome {
        case .success: Theme.Status.success
        case .warning: Theme.Status.warning
        case .failure: Theme.Status.danger
        }
    }

    private var symbol: String {
        switch report.outcome {
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .failure: "xmark.octagon.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                Text(report.headline)
                    .font(.callout.weight(.medium))
            }
            if let detail = report.detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let suggestion = report.suggestion {
                Text(suggestion)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
