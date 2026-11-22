import Foundation
import Testing
@testable import Hana

@Suite("Storico")
@MainActor
struct HistoryStoreTests {

    private func makeStore(limit: Int = 500) -> (HistoryStore, URL) {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        settings.history.limit = limit

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hana-test-\(UUID().uuidString).json")

        return (HistoryStore(settings: settings, fileURL: url), url)
    }

    private func makeExchange(
        transcript: String,
        answer: String = "risposta",
        threadID: UUID = UUID(),
        date: Date = Date()
    ) -> Exchange {
        Exchange(
            createdAt: date,
            threadID: threadID,
            transcript: transcript,
            answer: answer,
            providerID: UUID(),
            providerName: "OpenRouter",
            model: "modello-di-prova"
        )
    }

    @Test("Le voci si aggiungono in cima")
    func newestFirst() {
        let (store, _) = makeStore()
        store.add(makeExchange(transcript: "prima", date: Date(timeIntervalSince1970: 100)))
        store.add(makeExchange(transcript: "dopo", date: Date(timeIntervalSince1970: 200)))

        #expect(store.entries.map(\.transcript) == ["dopo", "prima"])
    }

    @Test("Il salvataggio e la rilettura conservano tutto")
    func roundTrip() throws {
        let (store, url) = makeStore()
        let exchange = makeExchange(transcript: "ciao", answer: "**ciao** a te")
        store.add(exchange)
        store.saveNow()

        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        let reopened = HistoryStore(settings: settings, fileURL: url)

        #expect(reopened.entries.count == 1)
        #expect(reopened.entries[0].id == exchange.id)
        #expect(reopened.entries[0].answer == "**ciao** a te")
    }

    @Test("Il limite scarta le voci piu' vecchie")
    func limitTrimsOldest() {
        let (store, _) = makeStore(limit: 10)
        for index in 0..<25 {
            store.add(makeExchange(
                transcript: "voce \(index)",
                date: Date(timeIntervalSince1970: TimeInterval(index))
            ))
        }
        #expect(store.entries.count == 10)
        // La piu' recente resta, la piu' vecchia no.
        #expect(store.entries.first?.transcript == "voce 24")
        #expect(!store.entries.contains { $0.transcript == "voce 0" })
    }

    @Test("La ricerca guarda sia la domanda sia la risposta")
    func searchLooksAtBothSides() {
        let (store, _) = makeStore()
        store.add(makeExchange(transcript: "parlami di Swift", answer: "Swift è un linguaggio"))
        store.add(makeExchange(transcript: "che ore sono", answer: "Le tre"))

        // Una sola voce contiene "Swift", in entrambi i campi: si conta una volta.
        #expect(store.search("swift").count == 1)
        #expect(store.search("linguaggio").count == 1)
        #expect(store.search("ore").count == 1)
        #expect(store.search("  ").count == 2)
        #expect(store.search("inesistente").isEmpty)
    }

    @Test("La ricerca ignora maiuscole e accenti")
    func searchIsDiacriticInsensitive() {
        let (store, _) = makeStore()
        store.add(makeExchange(transcript: "Perché è così?", answer: "Perché sì"))

        #expect(store.search("perche").count == 1)
        #expect(store.search("COSÌ").count == 1)
    }

    @Test("Le voci si raggruppano per giorno")
    func groupingByDay() {
        let (store, _) = makeStore()
        let today = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!

        store.add(makeExchange(transcript: "oggi", date: today))
        store.add(makeExchange(transcript: "ieri", date: yesterday))

        let groups = store.grouped()
        #expect(groups.count == 2)
        #expect(groups[0].entries.first?.transcript == "oggi")
    }

    @Test("I turni della stessa conversazione si ritrovano insieme")
    func threadGroupsTurns() {
        let (store, _) = makeStore()
        let thread = UUID()
        let first = makeExchange(transcript: "prima domanda", threadID: thread, date: Date(timeIntervalSince1970: 1))
        let second = makeExchange(transcript: "seguito", threadID: thread, date: Date(timeIntervalSince1970: 2))
        store.add(second)
        store.add(first)
        store.add(makeExchange(transcript: "altra conversazione"))

        let turns = store.thread(of: first)
        #expect(turns.map(\.transcript) == ["prima domanda", "seguito"])
    }

    @Test("Cancellare una voce la toglie, senza toccare le altre")
    func deleteOne() {
        let (store, _) = makeStore()
        let first = makeExchange(transcript: "prima")
        store.add(first)
        store.add(makeExchange(transcript: "seconda"))

        store.delete(first)
        #expect(store.entries.count == 1)
        #expect(store.entries[0].transcript == "seconda")
    }

    @Test("Con lo storico disattivato non si salva nulla")
    func disabledHistoryKeepsNothing() {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        settings.history.keepHistory = false

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hana-test-\(UUID().uuidString).json")
        let store = HistoryStore(settings: settings, fileURL: url)

        store.add(makeExchange(transcript: "non deve restare"))
        #expect(store.entries.isEmpty)
    }

    @Test("L'esportazione e l'importazione fanno il giro completo")
    func exportImportRoundTrip() throws {
        let (store, _) = makeStore()
        store.add(makeExchange(transcript: "da esportare"))
        store.saveNow()

        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hana-export-\(UUID().uuidString).json")
        try store.export(to: exportURL)

        let (other, _) = makeStore()
        try other.importHistory(from: exportURL)

        #expect(other.entries.count == 1)
        #expect(other.entries[0].transcript == "da esportare")
    }

    @Test("Importare due volte non duplica le voci")
    func importIsIdempotent() throws {
        let (store, _) = makeStore()
        store.add(makeExchange(transcript: "una volta"))
        store.saveNow()

        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hana-export-\(UUID().uuidString).json")
        try store.export(to: exportURL)

        let (other, _) = makeStore()
        try other.importHistory(from: exportURL)
        try other.importHistory(from: exportURL)

        #expect(other.entries.count == 1)
    }

    @Test("Importare un file illeggibile non cancella quello che c'e'")
    func badImportKeepsExisting() {
        let (store, _) = makeStore()
        store.add(makeExchange(transcript: "da tenere"))

        let bad = FileManager.default.temporaryDirectory
            .appendingPathComponent("hana-bad-\(UUID().uuidString).json")
        try? Data("non è JSON".utf8).write(to: bad)

        #expect(throws: (any Error).self) {
            try store.importHistory(from: bad)
        }
        #expect(store.entries.count == 1)
    }

    @Test("Un file di storico corrotto non impedisce l'avvio")
    func corruptFileDoesNotCrash() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hana-corrupt-\(UUID().uuidString).json")
        try Data("{ questo non e' JSON".utf8).write(to: url)

        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        let settings = AppSettings(store: PreferencesStore(defaults: defaults))
        let store = HistoryStore(settings: settings, fileURL: url)

        #expect(store.entries.isEmpty)
        #expect(store.lastError != nil)
    }

    @Test("Una risposta lunga produce un estratto tagliato")
    func previewIsTruncated() {
        let long = String(repeating: "parola ", count: 100)
        let exchange = makeExchange(transcript: "domanda", answer: long)
        #expect(exchange.preview.count <= 141)
        #expect(exchange.preview.hasSuffix("…"))
    }
}
