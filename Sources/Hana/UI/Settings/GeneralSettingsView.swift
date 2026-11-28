import SwiftUI

/// Impostazioni di carattere generale: avvio, suoni, permessi.
struct GeneralSettingsView: View {

    private let environment = AppEnvironment.shared

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchError: String?

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "General",
            subtitle: "Choose how Hana starts and behaves."
        ) {
            SettingsCard(title: "Startup") {
                SettingsRow(
                    title: "Open Hana at login",
                    subtitle: "Hana starts automatically and stays in the menu bar.",
                    symbolName: "power"
                ) {
                    Toggle("", isOn: $launchAtLogin)
                        .labelsHidden()
                        .onChange(of: launchAtLogin) { _, newValue in
                            setLaunchAtLogin(newValue)
                        }
                }

                if LaunchAtLogin.requiresApproval {
                    InlineNotice(
                        symbolName: "exclamationmark.triangle",
                        tint: Theme.Status.warning,
                        message: "macOS still needs to approve the login item.",
                        actionTitle: "Open System Settings",
                        action: { LaunchAtLogin.openSystemSettings() }
                    )
                }

                if let launchError {
                    InlineNotice(
                        symbolName: "xmark.octagon",
                        tint: Theme.Status.danger,
                        message: launchError
                    )
                }
            }

            SettingsCard(title: "During a session") {
                Toggle("Play sounds when recording starts and stops", isOn: $settings.behavior.playSounds)
                Toggle("Haptic feedback", isOn: $settings.behavior.hapticsEnabled)
                Toggle("Show a dot next to the notch while idle", isOn: $settings.behavior.showIdleDot)
            }

            SettingsCard(
                title: "Permissions",
                footnote: "Hana uses the local macOS dictation model; audio stays on your Mac."
            ) {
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

            SettingsCard(
                title: "Maintenance",
                footnote: "API keys remain in Keychain."
            ) {
                HStack(spacing: 10) {
                    Button("Restore default settings") {
                        environment.settings.resetToDefaults()
                    }
                    Button("Review the introduction") {
                        OnboardingWindowController.shared.show()
                    }
                }
            }
        }
        .onAppear {
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.set(enabled)
            launchError = nil
        } catch {
            launchError = error.localizedDescription
            // La preferenza non e' passata: riallinea il controllo allo stato vero.
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }
}

/// Una riga di permesso con lo stato e l'azione giusta per quello stato.
struct PermissionRow: View {

    let title: String
    let symbolName: String
    let status: PermissionsService.Status
    let onRequest: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        SettingsRow(title: title, symbolName: symbolName) {
            HStack(spacing: 8) {
                StatusPill(status: status)
                switch status {
                case .notDetermined:
                    Button("Allow", action: onRequest)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                case .denied:
                    Button("Open Settings", action: onOpenSettings)
                        .controlSize(.small)
                case .granted, .restricted:
                    EmptyView()
                }
            }
        }
    }
}

/// Pastiglia colorata con lo stato di un permesso.
struct StatusPill: View {

    let status: PermissionsService.Status

    private var tint: Color {
        switch status {
        case .granted: Theme.Status.success
        case .denied: Theme.Status.danger
        case .restricted: Theme.Status.warning
        case .notDetermined: .secondary
        }
    }

    var body: some View {
        Text(status.label)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(0.14)))
    }
}

/// Avviso in linea, con azione facoltativa.
struct InlineNotice: View {

    let symbolName: String
    let tint: Color
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbolName)
                .foregroundStyle(tint)
            Text(message)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.10)))
    }
}
