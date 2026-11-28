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
                            Text(provider.model.isEmpty ? "nessun modello" : provider.model)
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
                Label("Aggiungi provider", systemImage: "plus")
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
            SettingsPane(title: "Provider", subtitle: "Scegli un provider dall'elenco, o aggiungine uno.") {
                EmptyView()
            }
        }
    }

    private func form(index: Int) -> some View {
        @Bindable var settings = environment.settings
        let provider = settings.providers[index]

        return SettingsPane(
            title: provider.name,
            subtitle: provider.preset?.note ?? "Un endpoint che parla il dialetto di OpenAI."
        ) {
            SettingsCard(title: "Identità") {
                SettingsRow(title: "Nome", symbolName: "tag") {
                    TextField("", text: $settings.providers[index].name)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }

                SettingsRow(
                    title: "Usa questo provider",
                    subtitle: settings.activeProviderID == provider.id
                        ? "È quello con cui Hana sta parlando."
                        : "Passa a questo provider per le prossime richieste."
                ) {
                    if settings.activeProviderID == provider.id {
                        Label("Attivo", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.Status.success)
                    } else {
                        Button("Attiva") {
                            settings.activeProviderID = provider.id
                            environment.session.refreshProviderLabels()
                        }
                        .controlSize(.small)
                    }
                }

                HStack(spacing: 10) {
                    Button("Duplica") {
                        settings.duplicate(provider)
                    }
                    .controlSize(.small)

                    Button("Elimina", role: .destructive) {
                        let id = provider.id
                        if settings.remove(provider) {
                            selection = settings.activeProviderID
                            try? environment.keychain.deleteSecret(for: id.uuidString)
                        }
                    }
                    .controlSize(.small)
                    .disabled(settings.providers.count <= 1)

                    if let url = provider.preset?.docsURL, let link = URL(string: url) {
                        Link("Dove trovare la chiave", destination: link)
                            .font(.caption)
                    }
                }
            }

            if provider.kind == .openAICompatible {
                connectionCard(index: index)
                modelCard(index: index)
                generationCard(index: index)
            } else {
                SettingsCard(title: "Modello di Apple") {
                    Text("Questo provider non usa la rete e non vuole una chiave: il modello gira sul Mac.")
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
            title: "Connessione",
            footnote: provider.requiresKey
                ? "La chiave resta nel Portachiavi di macOS: non finisce mai in chiaro su disco, né nei log."
                : "Questo provider non richiede una chiave."
        ) {
            SettingsRow(title: "Indirizzo", subtitle: "Di solito termina con /v1", symbolName: "link") {
                TextField("https://…/v1", text: $settings.providers[index].baseURL)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                    .font(.system(size: 12, design: .monospaced))
            }

            if provider.requiresKey {
                SettingsRow(title: "Chiave API", symbolName: "key") {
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
                        .help(showsKey ? "Nascondi" : "Mostra")
                    }
                }
            }
        }
    }

    // MARK: - Modello

    private func modelCard(index: Int) -> some View {
        @Bindable var settings = environment.settings

        return SettingsCard(
            title: "Modello",
            footnote: modelError
        ) {
            SettingsRow(title: "Modello", symbolName: "brain") {
                HStack(spacing: 6) {
                    if models.isEmpty {
                        TextField("nome-del-modello", text: $settings.providers[index].model)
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
                    .help("Chiedi al provider l'elenco dei modelli")
                }
            }
        }
    }

    // MARK: - Generazione

    private func generationCard(index: Int) -> some View {
        @Bindable var settings = environment.settings

        return SettingsCard(
            title: "Come risponde",
            footnote: "«Precisa» significa che il modello sceglie sempre la parola più probabile: meno creativa, più ripetibile."
        ) {
            SettingsRow(
                title: "Temperature",
                subtitle: String(format: "%.1f", settings.providers[index].temperature)
            ) {
                Slider(value: $settings.providers[index].temperature, in: 0...2, step: 0.1)
                    .frame(width: 180)
            }

            SettingsRow(
                title: "Limite di token",
                subtitle: settings.providers[index].maxTokens == nil
                    ? "Nessun limite: lo decide il provider."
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
                    Toggle("Limita", isOn: Binding(
                        get: { settings.providers[index].maxTokens != nil },
                        set: { settings.providers[index].maxTokens = $0 ? 2048 : nil }
                    ))
                    .toggleStyle(.checkbox)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Prompt di sistema")
                    Spacer()
                    Button("Ripristina predefinito") {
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
                    Text("Questo provider ha un prompt suo, diverso da quello globale.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Verifica

    private var verificationCard: some View {
        SettingsCard(
            title: "Verifica",
            footnote: "Prova davvero a contattare il provider: è il modo più rapido per capire se la chiave e l'indirizzo sono giusti."
        ) {
            HStack(spacing: 10) {
                Button {
                    Task { await runProbe() }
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
                modelError = "Il provider non ha elencato nessun modello: scrivilo a mano."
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
