import SwiftUI

/// La waveform che accompagna l'ascolto.
///
/// Le altezze arrivano gia' pronte da `AudioLevelMeter`: qui non si calcola
/// nulla, si disegna e basta. Cosi' l'animazione resta fluida anche a 60 fps
/// perche' non fa altro che leggere dei numeri.
struct RecordingIndicator: View {

    let levels: [Float]
    var isSilent: Bool = false

    private let barWidth: CGFloat = 2.5
    private let barSpacing: CGFloat = 2.5
    private let maxHeight: CGFloat = 15
    private let minHeight: CGFloat = 2.5

    var body: some View {
        HStack(alignment: .center, spacing: barSpacing) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule(style: .continuous)
                    .fill(Theme.Status.recording)
                    .frame(width: barWidth, height: height(for: level))
            }
        }
        .frame(height: maxHeight)
        // In silenzio resta acceso ma spento: si capisce che Hana sta ascoltando
        // e che semplicemente non c'e' ancora niente da sentire.
        .opacity(isSilent ? 0.5 : 1)
        .animation(.easeOut(duration: 0.1), value: isSilent)
    }

    private func height(for level: Float) -> CGFloat {
        let clamped = CGFloat(min(max(level, 0), 1))
        return minHeight + clamped * (maxHeight - minHeight)
    }
}

/// L'indicatore di elaborazione, ai lati opposti della registrazione.
struct ThinkingIndicator: View {

    enum Variant {
        /// Un anello che gira: il modello sta pensando, non e' ancora arrivato nulla.
        case ring
        /// Tre puntini che pulsano: la risposta sta arrivando.
        case dots
    }

    var variant: Variant

    var body: some View {
        if Motion.reduceMotion {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.Status.processing)
                .frame(width: 14, height: 14)
        } else {
            switch variant {
            case .ring:
                ring
            case .dots:
                dots
            }
        }
    }

    private var ring: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            // Si prende solo la parte frazionaria del tempo: moltiplicare un
            // numero grande come un timestamp per 300 farebbe perdere precisione.
            let phase = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 1.4) / 1.4

            Circle()
                .strokeBorder(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Theme.Status.processing.opacity(0.12),
                            Theme.Status.processing.opacity(0.35),
                            Theme.Status.processing,
                        ]),
                        center: .center
                    ),
                    lineWidth: 2
                )
                .frame(width: 14, height: 14)
                .rotationEffect(.degrees(phase * 360))
        }
    }

    private var dots: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 0.9) / 0.9

            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { index in
                    let offset = Double(index) / 3
                    let local = (phase - offset + 1).truncatingRemainder(dividingBy: 1)
                    // Una gobba stretta: ogni puntino si accende a turno.
                    let intensity = max(0, 1 - abs(local - 0.5) * 4)
                    Circle()
                        .fill(Theme.Status.processing)
                        .frame(width: 3.5, height: 3.5)
                        .opacity(0.3 + intensity * 0.7)
                        .scaleEffect(0.8 + intensity * 0.4)
                }
            }
            .frame(height: 14)
        }
    }
}
