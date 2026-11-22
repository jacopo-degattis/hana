import SwiftUI

/// La capsula nera che si fonde con il notch.
///
/// Gli angoli superiori sono squadrati perche' il bordo dello schermo e' li': un
/// arrotondamento in alto si vedrebbe come un difetto. Quando la tendina e'
/// attaccata sotto, anche gli angoli inferiori restano squadrati, cosi' le due
/// forme diventano una sola.
struct WingsCapsule: View {

    var bottomRadius: CGFloat
    var fill: Color = Theme.Notch.fill

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: 0,
            style: .continuous
        )
    }

    var body: some View {
        shape
            .fill(fill)
            // Un bordo appena percettibile. Serve su uno sfondo scuro, dove il
            // nero della capsula e il nero della barra dei menu sono quasi
            // identici: senza, si vedrebbero galleggiare solo le icone.
            .overlay(shape.strokeBorder(Theme.Notch.hairline, lineWidth: 0.5))
    }
}

/// Il contenuto della striscia in alto: le due ali ai lati del notch.
struct NotchWingsView: View {

    let session: SessionCoordinator
    let notchWidth: CGFloat
    let wingWidth: CGFloat
    /// Se `false` (monitor esterno, Mac senza notch) non c'e' nulla da lasciare scoperto.
    let hasPhysicalNotch: Bool
    let bottomRadius: CGFloat
    let showsIdleDot: Bool

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)

            // Ala sinistra: quello che sta succedendo all'ascolto.
            leftWing
                .frame(width: wingWidth)

            // Lo spazio del notch fisico: qui non si disegna nulla, perche' li'
            // c'e' la fotocamera.
            if hasPhysicalNotch {
                Color.clear.frame(width: notchWidth)
            }

            // Ala destra: quello che sta succedendo alla risposta.
            rightWing
                .frame(width: wingWidth)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WingsCapsule(bottomRadius: bottomRadius))
        .overlay(alignment: .bottom) {
            // Una riga tenue stacca la capsula dalla barra dei menu sotto,
            // altrimenti il nero sembra un buco.
            Rectangle()
                .fill(Theme.Notch.hairline)
                .frame(height: 0.5)
                .opacity(bottomRadius > 0 ? 1 : 0)
        }
    }

    @ViewBuilder
    private var leftWing: some View {
        switch session.phase {
        case .listening:
            RecordingIndicator(levels: session.audioLevels, isSilent: session.audioLevels.allSatisfy { $0 < 0.05 })
                .transition(.opacity)
        case .preparing:
            PulsingDot(color: Theme.Notch.textSecondary)
                .transition(.opacity)
        default:
            if showsIdleDot {
                Circle()
                    .fill(Theme.Notch.textTertiary)
                    .frame(width: 3, height: 3)
                    .transition(.opacity)
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder
    private var rightWing: some View {
        switch session.phase {
        case .thinking, .finalizing:
            ThinkingIndicator(variant: .ring)
                .transition(.opacity)
        case .searching:
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.Status.processing)
                .transition(.opacity)
        case .streaming:
            ThinkingIndicator(variant: .dots)
                .transition(.opacity)
        case .answered:
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.Status.success)
                .transition(.opacity)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.Status.warning)
                .transition(.opacity)
        default:
            if showsIdleDot {
                Circle()
                    .fill(Theme.Notch.textTertiary)
                    .frame(width: 3, height: 3)
                    .transition(.opacity)
            } else {
                Color.clear
            }
        }
    }
}

/// Un pallino che pulsa piano: "sono qui, sto aspettando".
struct PulsingDot: View {

    var color: Color

    @State private var isLarge = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 5, height: 5)
            .scaleEffect(isLarge ? 1.35 : 0.8)
            .opacity(isLarge ? 0.5 : 1)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isLarge)
            .onAppear { isLarge = true }
    }
}
