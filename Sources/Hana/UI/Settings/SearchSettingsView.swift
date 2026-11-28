import SwiftUI

/// Se e come Hana cerca sul web.
struct SearchSettingsView: View {

    private let environment = AppEnvironment.shared

    @State private var apiKey = ""
    @State private var showsKey = false
    @State private var report: ConnectionReport?
    @State private var isTesting = false
    @State private var keySaveTask: Task<Void, Never>?

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Search",
            subtitle: "Let Hana search the web for current information."
        ) {
            SettingsCard(
                title: "Web search",
                footnote: "The model decides when a web search is needed."
            ) {
                Toggle("Allow the model to search", isOn: $settings.search.isEnabled)
            }

            if settings.search.isEnabled {
                engineCard
                verificationCard
            }

            SettingsCard(
                title: "How it works",
                footnote: nil
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    ExplainRow("The model decides whether to search.")
                    ExplainRow("The search query appears in the panel.")
                    ExplainRow("Sources appear below the expanded response and remain in history.")
                    ExplainRow("A local model may take longer because it needs an additional reasoning step.")
                }
            }
        }
        .onAppear {
            loadKey()
        }
        .onChange(of: settings.search.engine) { _, _ in
            // Ogni motore ha la sua chiave: cambiando motore il campo mostra
            // quella giusta, non quella di prima.
            loadKey()
            report = nil
        }
    }

    // MARK: - Motore

    private var engineCard: some View {
        @Bindable var settings = environment.settings

        return SettingsCard(
            title: "Search engine",
            footnote: settings.search.engine.explanation
        ) {
            Picker("", selection: $settings.search.engine) {
                ForEach(SearchEngineKind.allCases) { engine in
                    Text(engine.title).tag(engine)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if settings.search.engine.requiresKey {
                SettingsRow(
                    title: "API key",
                    subtitle: keySubtitle,
                    symbolName: "key"
                ) {
                    HStack(spacing: 6) {
                        if showsKey {
                            TextField(settings.search.engine.keyPlaceholder, text: keyBinding)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                                .font(.system(size: 12, design: .monospaced))
                        } else {
                            SecureField(settings.search.engine.keyPlaceholder, text: keyBinding)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                        }

                        Button {
                            showsKey.toggle()
                        } label: {
                            Image(systemName: showsKey ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)

                        if let source = settings.search.engine.keySource,
                           let url = URL(string: source.url) {
                            Link(destination: url) {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .help("Apri \(source.label)")
                        }
                    }
                }
            } else {
                SettingsRow(
                    title: "Instance URL",
                    subtitle: "JSON output must be enabled in settings.yml.",
                    symbolName: "link"
                ) {
                    TextField("http://localhost:8888", text: $settings.search.searxngURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                        .font(.system(size: 12, design: .monospaced))
                }
            }

            SettingsRow(
                title: "Results to pass to the model",
                subtitle: "Each result uses context space; more is not always better."
            ) {
                Stepper(value: $settings.search.maxResults, in: 1...10) {
                    Text("\(settings.search.maxResults)")
                        .monospacedDigit()
                }
                .frame(width: 90)
            }
        }
    }

    // MARK: - Verifica

    private var verificationCard: some View {
        SettingsCard(
            title: "Test",
            footnote: "Runs a test search to check the key and address."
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
                        Text("Test search engine")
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

    /// La riga sotto il campo: dove si prende la chiave, per questo motore.
    private var keySubtitle: String {
        guard let source = environment.settings.search.engine.keySource else {
            return "Stored in macOS Keychain."
        }
        return "Si prende su \(source.label) ed è gratuita. Resta nel Portachiavi."
    }

    private func loadKey() {
        guard let account = environment.settings.search.engine.keychainAccount else {
            apiKey = ""
            return
        }
        apiKey = environment.keychain.secret(for: account) ?? ""
    }

    private var keyBinding: Binding<String> {
        Binding(get: { apiKey }, set: { value in
            apiKey = value
            scheduleKeySave()
        })
    }

    private func scheduleKeySave() {
        guard let account = environment.settings.search.engine.keychainAccount else { return }

        keySaveTask?.cancel()
        let key = apiKey
        keySaveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            try? environment.keychain.setSecret(key, for: account)
        }
    }

    private func runProbe() async {
        isTesting = true
        report = nil

        let searchSettings = environment.settings.search
        let engine = searchSettings.engine.makeEngine(
            settings: searchSettings,
            keychain: environment.keychain
        )
        report = await engine.probe()
        isTesting = false
    }
}

/// Una riga esplicativa, con il pallino.
private struct ExplainRow: View {

    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•")
                .foregroundStyle(.secondary)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
