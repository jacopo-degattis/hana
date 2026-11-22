import SwiftUI

/// Tutte le cose che si possono chiedere alla tendina.
///
/// Raggruppate in una struct invece che passate come dieci closure separate:
/// l'elenco dei parametri resta leggibile e aggiungerne una non tocca le viste
/// che non la usano.
struct DrawerActions {
    var expand: () -> Void = {}
    var collapse: () -> Void = {}
    var dismiss: () -> Void = {}
    var copyAnswer: () -> Void = {}
    var regenerate: () -> Void = {}
    var newRequest: () -> Void = {}
    var openHistory: () -> Void = {}
    var openSettings: (SettingsSection?) -> Void = { _ in }
    var submitFollowUp: (String) -> Void = { _ in }
    var retry: () -> Void = {}
}

/// La tendina che scende da sotto la barra dei menu.
struct DrawerView: View {

    let session: SessionCoordinator
    let ui: NotchUIState
    let settings: AppSettings
    let actions: DrawerActions

    /// `true` quando la capsula sopra si allarga fino a coprire la tendina: in
    /// quel caso gli angoli superiori restano squadrati, altrimenti si vedrebbe
    /// una rientranza nel punto di giunzione.
    let attachedToCapsule: Bool

    var body: some View {
        VStack(spacing: 0) {
            DrawerHeaderView(
                session: session,
                ui: ui,
                settings: settings,
                actions: actions
            )

            Divider()
                .overlay(Theme.Notch.separator)

            body(for: session.phase)
                .frame(maxWidth: .infinity, alignment: .leading)

            if ui.isExpanded {
                Divider()
                    .overlay(Theme.Notch.separator)
                DrawerFooterView(
                    session: session,
                    ui: ui,
                    actions: actions
                )
            }
        }
        .background(card)
        .clipShape(cardShape)
        .overlay(cardShape.strokeBorder(Theme.Notch.separator, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        .onHover { hovering in
            ui.isHovering = hovering
        }
    }

    // MARK: - Forma

    private var cardShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: attachedToCapsule ? 0 : Theme.Metrics.cardCornerRadius,
            bottomLeadingRadius: Theme.Metrics.cardCornerRadius,
            bottomTrailingRadius: Theme.Metrics.cardCornerRadius,
            topTrailingRadius: attachedToCapsule ? 0 : Theme.Metrics.cardCornerRadius,
            style: .continuous
        )
    }

    private var card: some View {
        Theme.Notch.fill
    }

    // MARK: - Corpo

    @ViewBuilder
    private func body(for phase: SessionPhase) -> some View {
        if ui.isExpanded {
            expandedBody(for: phase)
        } else {
            peekBody(for: phase)
        }
    }

    @ViewBuilder
    private func peekBody(for phase: SessionPhase) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch phase {
            case .preparing(let reason):
                StatusLine(text: reason.message, showsProgress: progressForPreparing(reason))

            case .listening:
                LiveTranscriptView(
                    finalized: session.transcriptFinalized,
                    volatile: session.transcriptVolatile,
                    lineLimit: settings.appearance.peekLineLimit
                )

            case .finalizing:
                LiveTranscriptView(
                    finalized: session.transcriptFinalized,
                    volatile: session.transcriptVolatile,
                    lineLimit: settings.appearance.peekLineLimit
                )

            case .searching(_, let query):
                SearchStatusLine(query: query, startedAt: phase.startedAt)

            case .thinking, .streaming:
                if session.answer.isEmpty {
                    ThinkingLine(startedAt: phase.startedAt)
                } else {
                    Text(MarkdownPlainText.flatten(session.answer))
                        .font(Theme.Font.overlayBody())
                        .foregroundStyle(Theme.Notch.textPrimary)
                        .lineSpacing(2.5)
                        .lineLimit(settings.appearance.peekLineLimit)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

            case .answered:
                Text(MarkdownPlainText.flatten(session.answer))
                    .font(Theme.Font.overlayBody())
                    .foregroundStyle(Theme.Notch.textPrimary)
                    .lineSpacing(2.5)
                    .lineLimit(settings.appearance.peekLineLimit)
                    .frame(maxWidth: .infinity, alignment: .leading)

            case .failed(let failure):
                FailureSummary(failure: failure, compact: true)

            case .idle:
                EmptyView()
            }
        }
        .padding(.horizontal, Theme.Metrics.drawerPadding)
        .padding(.top, 10)
        .padding(.bottom, 12)
        // La sfumatura in basso dice che c'e' dell'altro senza disegnare una barra.
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.82),
                    .init(color: .black.opacity(0.15), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    @ViewBuilder
    private func expandedBody(for phase: SessionPhase) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 12) {
                // La richiesta, in piccolo: serve a ricordare cosa si e' chiesto
                // quando la risposta e' lunga.
                if !session.activeTranscript.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "quote.opening")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.Notch.textTertiary)
                        Text(session.activeTranscript)
                            .font(Theme.Font.overlayBody(12))
                            .foregroundStyle(Theme.Notch.textSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Theme.Notch.surface.opacity(0.55))
                    )
                }

                switch phase {
                case .preparing(let reason):
                    StatusLine(text: reason.message, showsProgress: progressForPreparing(reason))

                case .listening, .finalizing:
                    LiveTranscriptView(
                        finalized: session.transcriptFinalized,
                        volatile: session.transcriptVolatile,
                        lineLimit: nil
                    )

                case .searching(_, let query):
                    SearchStatusLine(query: query, startedAt: phase.startedAt)

                case .thinking:
                    if session.answer.isEmpty {
                        ThinkingLine(startedAt: phase.startedAt)
                    } else {
                        MarkdownView(text: session.answer)
                    }

                case .streaming, .answered:
                    MarkdownView(text: session.answer)

                case .failed(let failure):
                    FailureSummary(failure: failure, compact: false)
                        .environment(\.drawerActions, actions)

                case .idle:
                    EmptyView()
                }

                if !session.sources.isEmpty {
                    SourcesView(sources: session.sources)
                }

                if !session.reasoning.isEmpty, phase == .answered {
                    ReasoningDisclosure(text: session.reasoning)
                }
            }
            .padding(.horizontal, Theme.Metrics.drawerPadding)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func progressForPreparing(_ reason: SessionPhase.PreparingReason) -> Double? {
        if case .downloadingModel(let progress) = reason { return progress }
        return nil
    }
}

/// Rende disponibili le azioni anche in fondo all'albero delle viste.
extension EnvironmentValues {
    @Entry var drawerActions = DrawerActions()
}
