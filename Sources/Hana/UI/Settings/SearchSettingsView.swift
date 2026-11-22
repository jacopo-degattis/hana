import SwiftUI

/// Se e come Hana cerca sul web.
struct SearchSettingsView: View {

    private let environment = AppEnvironment.shared

    @State private var tavilyKey = ""
    @State private var showsKey = false
    @State private var report: ConnectionReport?
    @State private var isTesting = false
    @State private var keySaveTask: Task<Void, Never>?

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Ricerca",
            subtitle: "Quando una risposta dipende da fatti recenti, Hana può cercarli sul web invece di inventarli."
        ) {
            SettingsCard(
                title: "Ricerca sul web",
                footnote: "Hana non cerca da sola: è il modello a chiedere di cercare, quando ritiene di non sapere abbastanza. Se sa già rispondere, risponde e basta."
            ) {
                Toggle("Permetti al modello di cercare", isOn: $settings.search.isEnabled)
            }

            if settings.search.isEnabled {
                engineCard
                verificationCard
            }

            SettingsCard(
                title: "Come funziona",
                footnote: nil
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    ExplainRow("Il modello decide se cercare. Non tutte le domande ne hanno bisogno.")
                    ExplainRow("La domanda che cerca viene mostrata nella tendina, così vedi se ha capito.")
                    ExplainRow("Le fonti finiscono in fondo alla risposta aperta, e restano nello storico.")
                    ExplainRow("Con un modello locale l'attesa aumenta: due ragionamenti invece di uno.")
                }
            }
        }
        .onAppear {
            tavilyKey = environment.keychain.secret(for: TavilySearchEngine.keychainAccount) ?? ""
        }
    }

    // MARK: - Motore

    private var engineCard: some View {
        @Bindable var settings = environment.settings

        return SettingsCard(
            title: "Motore",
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
                    title: "Chiave API",
                    subtitle: "Si trova su tavily.com. Resta nel Portachiavi.",
                    symbolName: "key"
                ) {
                    HStack(spacing: 6) {
                        if showsKey {
                            TextField("tvly-…", text: $tavilyKey)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                                .font(.system(size: 12, design: .monospaced))
                        } else {
                            SecureField("tvly-…", text: $tavilyKey)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                        }

                        Button {
                            showsKey.toggle()
                        } label: {
                            Image(systemName: showsKey ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .onChange(of: tavilyKey) { _, _ in
                    scheduleKeySave()
                }
            } else {
                SettingsRow(
                    title: "Indirizzo dell'istanza",
                    subtitle: "Deve avere il formato JSON abilitato nel suo settings.yml.",
                    symbolName: "link"
                ) {
                    TextField("http://localhost:8888", text: $settings.search.searxngURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                        .font(.system(size: 12, design: .monospaced))
                }
            }

            SettingsRow(
                title: "Risultati da passare al modello",
                subtitle: "Ognuno occupa spazio nel contesto: troppi non aiutano."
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
            title: "Verifica",
            footnote: "Fa una ricerca di prova vera, per controllare che la chiave e l'indirizzo siano giusti."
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
                        Text("Verifica il motore")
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

    private func scheduleKeySave() {
        keySaveTask?.cancel()
        let key = tavilyKey
        keySaveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            try? environment.keychain.setSecret(key, for: TavilySearchEngine.keychainAccount)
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
