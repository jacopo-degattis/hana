import AppKit
import SwiftUI

/// Lo storico: cosa hai chiesto e cosa ti è stato risposto.
struct HistoryWindowView: View {

    private let environment = AppEnvironment.shared

    @State private var query = ""
    @State private var selection: Exchange.ID?

    var body: some View {
        let store = environment.history
        let results = store.search(query)

        NavigationSplitView {
            list(results: results, store: store)
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
        } detail: {
            if let exchange = results.first(where: { $0.id == selection }) {
                HistoryDetailView(exchange: exchange, thread: store.thread(of: exchange))
            } else {
                ContentUnavailableView(
                    "Nessuna voce selezionata",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Scegli una conversazione dall'elenco per rileggerla.")
                )
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Cerca in quello che hai detto e nelle risposte")
        .onAppear {
            if selection == nil { selection = results.first?.id }
        }
    }

    @ViewBuilder
    private func list(results: [Exchange], store: HistoryStore) -> some View {
        if results.isEmpty {
            ContentUnavailableView(
                query.isEmpty ? "Ancora nessuna conversazione" : "Nessun risultato",
                systemImage: query.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass",
                description: Text(query.isEmpty
                    ? "Le conversazioni che fai con la scorciatoia finiscono qui."
                    : "Prova con un'altra parola.")
            )
        } else {
            List(selection: $selection) {
                ForEach(store.grouped(results), id: \.day) { group in
                    Section(dayLabel(group.day)) {
                        ForEach(group.entries) { exchange in
                            HistoryRow(exchange: exchange)
                                .tag(exchange.id)
                                .contextMenu {
                                    Button("Copia la risposta") {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(exchange.answer, forType: .string)
                                    }
                                    Button("Elimina", role: .destructive) {
                                        store.delete(exchange)
                                        if selection == exchange.id { selection = nil }
                                    }
                                }
                        }
                    }
                }
            }
        }
    }

    private func dayLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Oggi" }
        if calendar.isDateInYesterday(date) { return "Ieri" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

/// Una riga dell'elenco.
struct HistoryRow: View {

    let exchange: Exchange

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(exchange.transcript)
                .font(.callout.weight(.medium))
                .lineLimit(2)

            if !exchange.answer.isEmpty {
                Text(exchange.preview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                Text(exchange.createdAt.formatted(date: .omitted, time: .shortened))
                Text("·")
                Text(exchange.model)
                    .truncationMode(.middle)
                    .lineLimit(1)
                if let failure = exchange.failure {
                    Text("·")
                    Text(failure.title)
                        .foregroundStyle(Theme.Status.danger)
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 3)
    }
}

/// Il dettaglio di una conversazione, con tutti i suoi turni.
struct HistoryDetailView: View {

    let exchange: Exchange
    let thread: [Exchange]

    private let environment = AppEnvironment.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header

                ForEach(thread) { turn in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "quote.opening")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                                .padding(.top, 3)
                            Text(turn.transcript)
                                .font(.callout)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )

                        if !turn.answer.isEmpty {
                            MarkdownView(text: turn.answer, style: .document)
                                .padding(.horizontal, 2)
                        }

                        if let failure = turn.failure {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Theme.Status.danger)
                                Text("\(failure.title) — \(failure.message)")
                                    .font(.callout)
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(exchange.answer, forType: .string)
                } label: {
                    Label("Copia la risposta", systemImage: "doc.on.doc")
                }
                .disabled(exchange.answer.isEmpty)

                Button {
                    environment.session.submitFollowUp(exchange.transcript)
                } label: {
                    Label("Chiedi di nuovo", systemImage: "arrow.clockwise")
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(exchange.transcript)
                .font(Theme.Font.settingsTitle(18))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Label(exchange.providerName, systemImage: "brain")
                Label(exchange.model, systemImage: "cube")
                Label(exchange.createdAt.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                if let usage = exchange.usage, let total = usage.totalTokens {
                    Label("\(total) token", systemImage: "number")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
