import SwiftUI

/// La trascrizione dal vivo.
///
/// Il testo gia' confermato e quello ancora provvisorio si vedono uno accanto
/// all'altro, con il provvisorio piu' tenue: si capisce a colpo d'occhio cosa
/// Hana ha capito davvero e cosa sta ancora valutando.
struct LiveTranscriptView: View {

    let finalized: String
    let volatile: String
    var lineLimit: Int?

    var body: some View {
        if finalized.isEmpty, volatile.isEmpty {
            HStack(spacing: 7) {
                PulsingDot(color: Theme.Status.recording)
                Text("Go ahead, speak…")
                    .font(Theme.Font.overlayBody())
                    .foregroundStyle(Theme.Notch.textTertiary)
            }
            .frame(height: 18)
        } else {
            Text(combined)
                .font(Theme.Font.overlayBody())
                .lineSpacing(2.5)
                .lineLimit(lineLimit)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var combined: AttributedString {
        var result = AttributedString(finalized)
        result.foregroundColor = Theme.Notch.textPrimary

        var tail = AttributedString(volatile)
        tail.foregroundColor = Theme.Notch.textSecondary.opacity(0.65)
        result.append(tail)

        return result
    }
}

/// "Thinking…" con il tempo che passa.
///
/// Il conto dei secondi non e' decorazione: senza, un modello lento sembra un'app
/// bloccata, e si finisce per premere di nuovo la scorciatoia.
struct ThinkingLine: View {

    var startedAt: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            HStack(spacing: 7) {
                ThinkingIndicator(variant: .dots)
                Text(message(at: timeline.date))
                    .font(Theme.Font.overlayBody())
                    .foregroundStyle(Theme.Notch.textSecondary)
            }
        }
    }

    private func message(at date: Date) -> String {
        guard let startedAt else { return "Thinking…" }
        let seconds = Int(date.timeIntervalSince(startedAt).rounded())
        if seconds < 3 { return "Thinking…" }
        if seconds < 10 { return "Thinking… \(seconds)s" }
        return "Still thinking… \(seconds)s"
    }
}

/// Una riga di stato con eventuale barra di avanzamento.
struct StatusLine: View {

    let text: String
    var showsProgress: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                ThinkingIndicator(variant: .dots)
                Text(text)
                    .font(Theme.Font.overlayBody())
                    .foregroundStyle(Theme.Notch.textSecondary)
            }

            if let showsProgress {
                ProgressView(value: showsProgress)
                    .progressViewStyle(.linear)
                    .tint(Theme.Status.processing)
                    .frame(height: 3)
            }
        }
    }
}

/// Un guasto, detto in modo che si possa fare qualcosa.
struct FailureSummary: View {

    let failure: SessionFailure
    let compact: Bool

    @Environment(\.drawerActions) private var actions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(failure.message)
                .font(Theme.Font.overlayBody())
                .foregroundStyle(Theme.Notch.textSecondary)
                .lineSpacing(2.5)
                .lineLimit(compact ? 2 : nil)
                .fixedSize(horizontal: false, vertical: true)

            if !compact {
                if let suggestion = failure.suggestion {
                    Text(suggestion)
                        .font(Theme.Font.overlayBody(12))
                        .foregroundStyle(Theme.Notch.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    if failure.isRetryable {
                        Button("Try again") { actions.retry() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                    if failure.settingsSection != nil {
                        Button("Open settings") { actions.openSettings(failure.settingsSection) }
                            .controlSize(.small)
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Il ragionamento del modello, nascosto dietro un interruttore.
///
/// C'e' perche' alcuni provider lo espongono e a volte e' utile; ma sta chiuso
/// per default, perche' quasi mai e' quello che si voleva leggere.
struct ReasoningDisclosure: View {

    let text: String

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(Motion.content) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                    Text("Reasoning")
                        .font(Theme.Font.overlayCaption(11))
                }
                .foregroundStyle(Theme.Notch.textTertiary)
            }
            .buttonStyle(.plain)

            if isExpanded {
                Text(text)
                    .font(Theme.Font.overlayBody(12))
                    .foregroundStyle(Theme.Notch.textSecondary)
                    .lineSpacing(2.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Theme.Notch.surface.opacity(0.5))
                    )
            }
        }
    }
}

/// La riga che dice cosa Hana sta cercando, e da quanto.
///
/// La domanda va mostrata: e' l'unica cosa che permette di capire se sta
/// cercando la cosa giusta, e a volte basta vederla per accorgersi che non lo e'.
struct SearchStatusLine: View {

    let query: String
    var startedAt: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Status.processing)

                Text(message(at: timeline.date))
                    .font(Theme.Font.overlayBody())
                    .foregroundStyle(Theme.Notch.textSecondary)
                    .lineLimit(2)
            }
        }
    }

    private func message(at date: Date) -> String {
        guard let startedAt else { return "Searching for «\(query)»" }
        let seconds = Int(date.timeIntervalSince(startedAt).rounded())
        return seconds < 3 ? "Searching for «\(query)»" : "Searching for «\(query)» · \(seconds)s"
    }
}

/// Le fonti consultate, in fondo alla tendina aperta.
///
/// Stanno in fondo e non in cima perche' la risposta viene prima: le fonti si
/// guardano quando si vuole verificare, non quando si vuole leggere.
struct SourcesView: View {

    let sources: [SearchResult]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(sources.count == 1 ? "Source" : "Sources")
                .font(Theme.Font.overlayCaption(10.5))
                .foregroundStyle(Theme.Notch.textTertiary)
                .textCase(.uppercase)

            ForEach(Array(sources.enumerated()), id: \.offset) { index, source in
                SourceRow(index: index + 1, source: source)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

/// Una fonte, cliccabile.
struct SourceRow: View {

    let index: Int
    let source: SearchResult

    @State private var isHovering = false

    private var host: String {
        URL(string: source.url)?.host() ?? source.url
    }

    var body: some View {
        Button {
            guard let url = URL(string: source.url) else { return }
            NSWorkspace.shared.open(url)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(index).")
                    .font(Theme.Font.overlayCaption(10.5))
                    .foregroundStyle(Theme.Notch.textTertiary)
                    .monospacedDigit()

                VStack(alignment: .leading, spacing: 1) {
                    Text(source.title)
                        .font(Theme.Font.overlayBody(12))
                        .foregroundStyle(isHovering ? Theme.Status.processing : Theme.Notch.textPrimary)
                        .lineLimit(1)
                    Text(host)
                        .font(Theme.Font.overlayCaption(10))
                        .foregroundStyle(Theme.Notch.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isHovering ? Theme.Status.processing : Theme.Notch.textTertiary)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering ? Theme.Notch.surface : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(Motion.hover) { isHovering = hovering }
        }
        .help(source.url)
    }
}
