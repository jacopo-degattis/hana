import Foundation

/// Legge il flusso di eventi che un endpoint compatibile OpenAI manda in
/// streaming.
///
/// E' un parser incrementale perche' i pezzi che arrivano dalla rete non
/// rispettano i confini degli eventi: un pacchetto TCP puo' contenere tre eventi
/// e mezzo, e il mezzo evento arriva dopo. Serve quindi tenere il resto da parte
/// e riprenderlo al giro successivo.
///
/// E' una struct con metodi puri: si prova con sequenze di byte inventate, senza
/// rete e senza server.
nonisolated struct SSEParser {

    struct Event: Equatable, Sendable {
        var name: String?
        var data: String
        var id: String?

        /// `true` per l'evento che chiude lo stream.
        var isDone: Bool { data == "[DONE]" }
    }

    private var buffer = Data()

    /// Aggiunge un pezzo di flusso e restituisce gli eventi completi che ne
    /// risultano.
    mutating func feed(_ chunk: Data) -> [Event] {
        buffer.append(chunk)

        var events: [Event] = []
        while let separator = nextSeparator() {
            let raw = buffer.subdata(in: 0..<separator.lowerBound)
            buffer.removeSubrange(0..<separator.upperBound)
            if let event = parse(raw) {
                events.append(event)
            }
        }
        return events
    }

    /// Chiude il flusso: quello che resta nel buffer conta come ultimo evento,
    /// perche' non tutti i server terminano con una riga vuota.
    mutating func finish() -> [Event] {
        defer { buffer.removeAll() }
        guard !buffer.isEmpty, let event = parse(buffer) else { return [] }
        return [event]
    }

    mutating func reset() {
        buffer.removeAll()
    }

    // MARK: - Confini

    /// Trova la prima riga vuota, che separa un evento dal successivo.
    ///
    /// Le specifiche ammettono sia `\n\n` sia `\r\n\r\n`: si cerca quello che
    /// compare prima, non uno dei due.
    private func nextSeparator() -> Range<Data.Index>? {
        let newline = Data([0x0A, 0x0A])
        let carriageReturn = Data([0x0D, 0x0A, 0x0D, 0x0A])

        let firstNewline = buffer.range(of: newline)
        let firstCarriage = buffer.range(of: carriageReturn)

        switch (firstNewline, firstCarriage) {
        case (nil, nil):
            return nil
        case (let a?, nil):
            return a
        case (nil, let b?):
            return b
        case (let a?, let b?):
            return a.lowerBound <= b.lowerBound ? a : b
        }
    }

    // MARK: - Campi

    private func parse(_ raw: Data) -> Event? {
        guard let text = String(data: raw, encoding: .utf8) else { return nil }

        var name: String?
        var id: String?
        var dataLines: [String] = []

        for line in text.components(separatedBy: .newlines) {
            let cleaned = line.hasSuffix("\r") ? String(line.dropLast()) : line

            // Le righe che iniziano con ':' sono commenti: i server li usano come
            // battito per tenere viva la connessione.
            if cleaned.isEmpty || cleaned.hasPrefix(":") { continue }

            guard let colon = cleaned.firstIndex(of: ":") else {
                // Un campo senza valore e' ammesso: vale come stringa vuota.
                if cleaned == "data" { dataLines.append("") }
                continue
            }

            let field = String(cleaned[cleaned.startIndex..<colon])
            var value = String(cleaned[cleaned.index(after: colon)...])
            // Un solo spazio dopo i due punti fa parte della sintassi, non del dato.
            if value.hasPrefix(" ") { value.removeFirst() }

            switch field {
            case "data": dataLines.append(value)
            case "event": name = value
            case "id": id = value
            default: break
            }
        }

        guard !dataLines.isEmpty || name != nil else { return nil }
        return Event(name: name, data: dataLines.joined(separator: "\n"), id: id)
    }
}
