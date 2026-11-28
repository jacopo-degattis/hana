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
                footnote: "Per un aspetto più sobrio lascia disattivato l'allargamento: la tendina resta separata dal notch, senza coprire la barra dei menu."
            ) {
                Toggle("Unisci la tendina al notch quando la espandi", isOn: $settings.appearance.widenWingsOnExpand)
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

    /// Anteprima sulla tonalita' di un desktop, non su uno sfondo nero.
    /// Mostra la tendina compatta e il distacco discreto dal notch.
    private var preview: some View {
        @Bindable var settings = environment.settings

        return VStack(alignment: .leading, spacing: 8) {
            Text("Anteprima · tendina compatta")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    HStack(spacing: 2) {
                        ForEach(0..<5, id: \.self) { index in
                            Capsule()
                                .fill(Theme.Status.recording)
                                .frame(width: 2, height: index == 2 ? 9 : 5)
                        }
                    }
                    .frame(width: 32)
                    Color.clear.frame(width: 84)
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.Status.processing)
                        .frame(width: 32)
                    Spacer(minLength: 0)
                }
                .frame(width: 164, height: 24)
                .background(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0, bottomLeadingRadius: 10,
                        bottomTrailingRadius: 10, topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(Theme.Notch.fill)
                )

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.Status.success)
                        Text("Risposta pronta")
                            .font(Theme.Font.overlayTitle(11))
                            .foregroundStyle(Theme.Notch.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.Notch.textSecondary)
                    }
                    .padding(.bottom, 8)

                    Rectangle()
                        .fill(Theme.Notch.separator)
                        .frame(height: 0.5)
                        .padding(.bottom, 9)

                    Text("Ecco come apparirà una risposta: leggibile, discreta e senza bordi marcati.")
                        .font(Theme.Font.overlayBody(11))
                        .foregroundStyle(Theme.Notch.textPrimary)
                        .lineLimit(settings.appearance.peekLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(width: settings.appearance.peekWidth * 0.62, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.Notch.drawerTint.opacity(0.96))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.Notch.hairline, lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.17), radius: 9, y: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.67, green: 0.72, blue: 0.77),
                                Color(red: 0.52, green: 0.58, blue: 0.65),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
        }
    }
}

private extension AppearanceSettings {
    var peekLineCount: Int { peekLineLimit }
}
