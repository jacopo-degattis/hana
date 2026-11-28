import SwiftUI

/// La scorciatoia e il modo in cui una sessione comincia e finisce.
struct ShortcutSettingsView: View {

    private let environment = AppEnvironment.shared

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Shortcut",
            subtitle: "Choose how to activate Hana and finish speaking."
        ) {
            SettingsCard(
                title: "Key combination",
                footnote: "Hana registers its shortcut with macOS and does not need Accessibility permission or monitor your typing."
            ) {
                SettingsRow(
                    title: "Global shortcut",
                    subtitle: "Works even when Hana is not in the foreground.",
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

            SettingsCard(title: "How a request starts and ends") {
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
                    title: "Silence detection",
                    footnote: "Hana waits until you have spoken for at least half a second before counting silence."
                ) {
                    SettingsRow(
                        title: "Silence before sending",
                        subtitle: String(format: "%.1f secondi", settings.behavior.silenceTimeout)
                    ) {
                        Slider(value: $settings.behavior.silenceTimeout, in: 0.6...4, step: 0.1)
                            .frame(width: 180)
                    }

                    SettingsRow(
                        title: "Sensitivity",
                        subtitle: "Higher sensitivity detects quieter speech."
                    ) {
                        Slider(value: $settings.behavior.vadSensitivity, in: 0...1)
                            .frame(width: 180)
                    }
                }
            }
        }
    }
}
