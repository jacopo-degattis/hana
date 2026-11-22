import SwiftUI

/// La scorciatoia e il modo in cui una sessione comincia e finisce.
struct ShortcutSettingsView: View {

    private let environment = AppEnvironment.shared

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Scorciatoia",
            subtitle: "Come chiami Hana e come le dici che hai finito."
        ) {
            SettingsCard(
                title: "Combinazione",
                footnote: "Hana non chiede il permesso di Accessibilità: la scorciatoia è registrata a livello di sistema, quindi funziona da qualunque applicazione senza controllare cosa digiti."
            ) {
                SettingsRow(
                    title: "Scorciatoia globale",
                    subtitle: "Funziona anche quando Hana non è in primo piano.",
                    symbolName: "command"
                ) {
                    KeyComboRecorderView(
                        combo: Binding(
                            get: { environment.settings.behavior.hotKey },
                            set: { environment.settings.behavior.hotKey = $0 }
                        ),
                        onChange: { combo in
                            environment.hotKeys.update(combo: combo)
                        }
                    )
                }

                if let error = environment.hotKeys.registrationError {
                    InlineNotice(
                        symbolName: "exclamationmark.triangle",
                        tint: Theme.Status.danger,
                        message: [error.errorDescription, error.recoverySuggestion]
                            .compactMap { $0 }
                            .joined(separator: " ")
                    )
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle")
                            .foregroundStyle(Theme.Status.success)
                        Text("Registrata e attiva: \(environment.hotKeys.combo.displayString)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SettingsCard(title: "Come inizia e finisce una richiesta") {
                Picker("", selection: $settings.behavior.activationMode) {
                    ForEach(ActivationMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.symbolName).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()

                Text(settings.behavior.activationMode.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if settings.behavior.activationMode == .voiceActivity {
                SettingsCard(
                    title: "Rilevamento del silenzio",
                    footnote: "Hana aspetta che tu abbia parlato almeno mezzo secondo prima di contare una pausa: così una riflessione non fa partire la richiesta a metà."
                ) {
                    SettingsRow(
                        title: "Silenzio prima di inviare",
                        subtitle: String(format: "%.1f secondi", settings.behavior.silenceTimeout)
                    ) {
                        Slider(value: $settings.behavior.silenceTimeout, in: 0.6...4, step: 0.1)
                            .frame(width: 180)
                    }

                    SettingsRow(
                        title: "Sensibilità",
                        subtitle: "Più alta significa che basta parlare piano."
                    ) {
                        Slider(value: $settings.behavior.vadSensitivity, in: 0...1)
                            .frame(width: 180)
                    }
                }
            }
        }
    }
}
