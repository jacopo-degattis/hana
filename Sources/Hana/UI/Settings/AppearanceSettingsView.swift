import SwiftUI

/// Come si presenta la tendina del notch.
struct AppearanceSettingsView: View {

    private let environment = AppEnvironment.shared

    var body: some View {
        @Bindable var settings = environment.settings

        SettingsPane(
            title: "Aspetto",
            subtitle: "Quanto spazio prende la tendina e quando sparisce da sola."
        ) {
            preview

            SettingsCard(title: "Dimensioni") {
                SettingsRow(
                    title: "Larghezza chiusa",
                    subtitle: String(format: "%.0f punti", settings.appearance.peekWidth)
                ) {
                    Slider(value: $settings.appearance.peekWidth, in: 300...520, step: 10)
                        .frame(width: 180)
                }

                SettingsRow(
                    title: "Larghezza aperta",
                    subtitle: String(format: "%.0f punti", settings.appearance.expandedWidth)
                ) {
                    Slider(value: $settings.appearance.expandedWidth, in: 420...800, step: 10)
                        .frame(width: 180)
                }

                SettingsRow(
                    title: "Altezza massima da aperta",
                    subtitle: String(format: "%.0f punti", settings.appearance.maxExpandedHeight)
                ) {
                    Slider(value: $settings.appearance.maxExpandedHeight, in: 300...800, step: 20)
                        .frame(width: 180)
                }

                SettingsRow(
                    title: "Righe nella tendina chiusa",
                    subtitle: "Oltre il limite il testo sfuma."
                ) {
                    Stepper(value: $settings.appearance.peekLineLimit, in: 1...8) {
                        Text("\(settings.appearance.peekLineCount)")
                            .monospacedDigit()
                    }
                    .frame(width: 120)
                }
            }

            SettingsCard(
                title: "Comportamento",
                footnote: "Il notch si allarga solo quando apri la tendina: mentre ascolti restano soltanto le due ali ai lati della fotocamera."
            ) {
                Toggle("Allarga il notch quando apri la tendina", isOn: $settings.appearance.widenWingsOnExpand)
                Toggle("Mostra un pallino quando Hana è inattiva", isOn: $settings.behavior.showIdleDot)
                Toggle("Segui lo schermo dove sta il puntatore", isOn: $settings.appearance.followCursorScreen)
                Toggle("Disegna il notch anche su schermi che non ce l'hanno", isOn: $settings.appearance.forceVirtualNotch)
            }

            SettingsCard(
                title: "Chiusura automatica",
                footnote: "Disattivata, la tendina resta finché non la scarti o la apri."
            ) {
                Toggle("Scarta da sola dopo un po'", isOn: $settings.appearance.autoDismissEnabled)

                if settings.appearance.autoDismissEnabled {
                    SettingsRow(
                        title: "Dopo",
                        subtitle: String(format: "%.0f secondi", settings.appearance.autoDismissDelay)
                    ) {
                        Slider(value: $settings.appearance.autoDismissDelay, in: 4...60, step: 1)
                            .frame(width: 180)
                    }
                }
            }
        }
    }

    /// Un'anteprima in scala di come si vedra' la tendina.
    ///
    /// Vale la pena averla: le due larghezze si regolano con uno slider, e senza
    /// vederle sarebbe difficile capire cosa cambia.
    private var preview: some View {
        @Bindable var settings = environment.settings

        return VStack(alignment: .leading, spacing: 8) {
            Text("Anteprima")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                // La capsula del notch.
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Capsule()
                        .fill(Theme.Status.recording)
                        .frame(width: 16, height: 3)
                    Color.clear.frame(width: 74)
                    Circle()
                        .fill(Theme.Status.processing)
                        .frame(width: 7, height: 7)
                    Spacer(minLength: 0)
                }
                .frame(height: 22)
                .frame(width: 190)
                .background(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0, bottomLeadingRadius: 8,
                        bottomTrailingRadius: 8, topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(Theme.Notch.fill)
                )

                // La tendina chiusa.
                VStack(alignment: .leading, spacing: 4) {
                    Text("Risposta pronta")
                        .font(Theme.Font.overlayTitle(11))
                        .foregroundStyle(Theme.Notch.textPrimary)
                    Text("Ecco un esempio di come apparirà la risposta nella tendina chiusa, su più righe.")
                        .font(Theme.Font.overlayBody(11))
                        .foregroundStyle(Theme.Notch.textPrimary.opacity(0.85))
                        .lineLimit(settings.appearance.peekLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(width: settings.appearance.peekWidth * 0.62, alignment: .leading)
                .background(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0, bottomLeadingRadius: 10,
                        bottomTrailingRadius: 10, topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(Theme.Notch.fill)
                )
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.85))
            )
        }
    }
}

private extension AppearanceSettings {
    var peekLineCount: Int { peekLineLimit }
}
