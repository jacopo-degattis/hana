import Foundation
import Observation

/// Lo storico delle conversazioni, su disco.
///
/// Un file JSON invece di un database: le voci sono poche centinaia, l'utente
/// puo' aprirlo e leggerlo, e non c'e' nessuna migrazione da gestire quando si
/// aggiunge un campo. Il formato e' incapsulato in una busta con numero di
/// versione, cosi' il giorno in cui servira' convertirlo si sapra' da cosa.
@MainActor
@Observable
final class HistoryStore {

    /// La busta che sta su disco.
    private struct File: Codable {
        var schemaVersion: Int
        var entries: [Exchange]
    }

    static let currentSchemaVersion = 1

    /// Le voci, dalla piu' recente alla piu' vecchia.
    private(set) var entries: [Exchange] = []
    private(set) var lastError: String?

    private let settings: AppSettings
    private let fileURL: URL
    private var saveTask: Task<Void, Never>?

    init(settings: AppSettings, fileURL: URL = AppPaths.historyFile) {
        self.settings = settings
        self.fileURL = fileURL
        load()
    }

    // MARK: - Lettura e scrittura

    func load() {
        do {
            guard let file = try JSONFileStore.read(File.self, from: fileURL) else { return }
            entries = file.entries.sorted { $0.createdAt > $1.createdAt }
            if file.schemaVersion > Self.currentSchemaVersion {
                // Uno storico scritto da una versione piu' nuova: si legge lo
                // stesso, ma senza salvarlo sopra finche' non si aggiorna Hana.
                lastError = "Lo storico è stato scritto da una versione più recente di Hana."
            }
        } catch {
            lastError = "Non riesco a leggere lo storico: \(error.localizedDescription)"
            Log.store.error("Storico illeggibile: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Salva con un piccolo ritardo: durante una conversazione si aggiunge una
    /// voce per turno, non serve scrivere su disco ogni volta.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        guard settings.history.keepHistory else { return }
        do {
            try JSONFileStore.write(
                File(schemaVersion: Self.currentSchemaVersion, entries: entries),
                to: fileURL
            )
            lastError = nil
        } catch {
            lastError = "Non riesco a salvare lo storico: \(error.localizedDescription)"
            Log.store.error("Storico non salvato: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Modifica

    func add(_ exchange: Exchange) {
        guard settings.history.keepHistory else { return }
        entries.insert(exchange, at: 0)
        trimToLimit()
        scheduleSave()
    }

    func delete(_ exchange: Exchange) {
        entries.removeAll { $0.id == exchange.id }
        scheduleSave()
    }

    func deleteAll() {
        entries.removeAll()
        saveNow()
    }

    /// Toglie le voci piu' vecchie oltre il limite scelto.
    private func trimToLimit() {
        let limit = max(settings.history.limit, 10)
        guard entries.count > limit else { return }
        entries.removeLast(entries.count - limit)
    }

    /// Applica subito il limite, quando l'utente lo abbassa nelle impostazioni.
    func applyLimit() {
        trimToLimit()
        scheduleSave()
    }

    // MARK: - Ricerca

    /// Cerca in quello che si e' detto e in quello che e' stato risposto.
    func search(_ query: String) -> [Exchange] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return entries }

        return entries.filter { exchange in
            exchange.transcript.localizedStandardContains(trimmed)
                || exchange.answer.localizedStandardContains(trimmed)
                || exchange.model.localizedStandardContains(trimmed)
                || exchange.providerName.localizedStandardContains(trimmed)
        }
    }

    /// Raggruppa per giorno, per l'elenco.
    func grouped(_ source: [Exchange]? = nil) -> [(day: Date, entries: [Exchange])] {
        let calendar = Calendar.current
        let items = source ?? entries
        let grouped = Dictionary(grouping: items) { exchange in
            calendar.startOfDay(for: exchange.createdAt)
        }
        return grouped
            .map { (day: $0.key, entries: $0.value.sorted { $0.createdAt > $1.createdAt }) }
            .sorted { $0.day > $1.day }
    }

    /// Tutti i turni della stessa conversazione, in ordine.
    func thread(of exchange: Exchange) -> [Exchange] {
        entries
            .filter { $0.threadID == exchange.threadID }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: - Esportazione

    func export(to url: URL) throws {
        try JSONFileStore.write(
            File(schemaVersion: Self.currentSchemaVersion, entries: entries),
            to: url
        )
    }

    func importHistory(from url: URL) throws {
        guard let file = try JSONFileStore.read(File.self, from: url) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Si uniscono invece di sostituire: importare non deve mai distruggere
        // quello che c'e' gia'.
        let known = Set(entries.map(\.id))
        entries.append(contentsOf: file.entries.filter { !known.contains($0.id) })
        entries.sort { $0.createdAt > $1.createdAt }
        trimToLimit()
        saveNow()
    }
}
