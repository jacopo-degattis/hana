import Foundation

/// Divide una risposta in blocchi.
///
/// Scritto a mano invece di usare una libreria per una ragione precisa: una
/// risposta che arriva in streaming e' quasi sempre Markdown *incompleto*. Un
/// parser rigoroso fallirebbe o rimanderebbe tutto alla fine; questo invece
/// accetta di avere un blocco aperto e lo disegna comunque, cosi' il codice
/// compare mentre arriva invece che tutto insieme alla fine.
nonisolated enum MarkdownBlockParser {

    static func parse(_ source: String) -> MarkdownParseResult {
        var blocks: [MarkdownBlock] = []
        var isComplete = true

        let lines = source.components(separatedBy: .newlines)
        var index = 0

        while index < lines.count {
            let line = lines[index]

            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                index += 1
                continue
            }

            // Blocco di codice
            if let fence = fenceInfo(line) {
                var code: [String] = []
                var cursor = index + 1
                var closed = false

                while cursor < lines.count {
                    if fenceInfo(lines[cursor]) != nil {
                        closed = true
                        break
                    }
                    code.append(lines[cursor])
                    cursor += 1
                }

                blocks.append(.codeBlock(
                    language: fence.isEmpty ? nil : fence,
                    code: code.joined(separator: "\n"),
                    isOpen: !closed
                ))
                if !closed { isComplete = false }
                index = closed ? cursor + 1 : cursor
                continue
            }

            // Riga orizzontale
            if isRule(line) {
                blocks.append(.rule)
                index += 1
                continue
            }

            // Titolo
            if let heading = headingInfo(line) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                index += 1
                continue
            }

            // Tabella
            if index + 1 < lines.count, line.contains("|"), isTableSeparator(lines[index + 1]) {
                let headers = splitTableRow(line)
                var rows: [[String]] = []
                var cursor = index + 2
                while cursor < lines.count, lines[cursor].contains("|"),
                      !lines[cursor].trimmingCharacters(in: .whitespaces).isEmpty {
                    rows.append(splitTableRow(lines[cursor]))
                    cursor += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                index = cursor
                continue
            }

            // Citazione
            if line.trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                var collected: [String] = []
                var cursor = index
                while cursor < lines.count,
                      lines[cursor].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    collected.append(stripQuoteMarker(lines[cursor]))
                    cursor += 1
                }
                blocks.append(.quote(collected.joined(separator: "\n")))
                index = cursor
                continue
            }

            // Elenco puntato
            if bulletInfo(line) != nil {
                var items: [String] = []
                var cursor = index
                while cursor < lines.count, let content = bulletInfo(lines[cursor]) {
                    items.append(content)
                    cursor += 1
                    // Le righe rientrate appartengono all'elemento precedente.
                    while cursor < lines.count,
                          !lines[cursor].trimmingCharacters(in: .whitespaces).isEmpty,
                          bulletInfo(lines[cursor]) == nil,
                          orderedInfo(lines[cursor]) == nil,
                          lines[cursor].hasPrefix(" ") || lines[cursor].hasPrefix("\t") {
                        if let last = items.popLast() {
                            items.append(last + "\n" + lines[cursor].trimmingCharacters(in: .whitespaces))
                        }
                        cursor += 1
                    }
                }
                blocks.append(.bulletList(items))
                index = cursor
                continue
            }

            // Elenco numerato
            if orderedInfo(line) != nil {
                var items: [MarkdownBlock.OrderedItem] = []
                var cursor = index
                while cursor < lines.count, let parsed = orderedInfo(lines[cursor]) {
                    items.append(parsed)
                    cursor += 1
                }
                blocks.append(.orderedList(items))
                index = cursor
                continue
            }

            // Paragrafo: righe consecutive fino a una riga vuota o a una struttura
            var paragraph: [String] = []
            var cursor = index
            while cursor < lines.count {
                let candidate = lines[cursor]
                if candidate.trimmingCharacters(in: .whitespaces).isEmpty { break }
                if cursor > index, startsStructure(candidate, lines: lines, at: cursor) { break }
                paragraph.append(candidate.trimmingCharacters(in: .whitespaces))
                cursor += 1
            }
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                index = cursor
            } else {
                index += 1
            }
        }

        return MarkdownParseResult(blocks: blocks, isComplete: isComplete)
    }

    // MARK: - Riconoscimento delle righe

    /// Restituisce la lingua di un recinto ``` se la riga ne apre o chiude uno.
    static func fenceInfo(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") else { return nil }
        let marker = String(trimmed.prefix(3))
        let rest = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces)
        // Un recinto di chiusura non ha lingua.
        return marker.isEmpty ? nil : rest
    }

    static func headingInfo(_ line: String) -> (level: Int, text: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("#") else { return nil }
        let hashes = trimmed.prefix { $0 == "#" }.count
        guard hashes <= 6 else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.isEmpty || rest.hasPrefix(" ") else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        // Un titolo non finisce con # se non ha spazio prima.
        return (hashes, text)
    }

    static func bulletInfo(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        for marker in ["- ", "* ", "+ "] where trimmed.hasPrefix(marker) {
            return String(trimmed.dropFirst(marker.count))
        }
        return nil
    }

    static func orderedInfo(_ line: String) -> MarkdownBlock.OrderedItem? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let digits = trimmed.prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3 else { return nil }
        let rest = trimmed.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        guard let number = Int(digits) else { return nil }
        return MarkdownBlock.OrderedItem(number: number, text: String(rest.dropFirst(2)))
    }

    static func isRule(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3 else { return false }
        let characters = Set(trimmed.filter { !$0.isWhitespace })
        return characters.count == 1 && (characters.contains("-") || characters.contains("*") || characters.contains("_"))
    }

    static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") else { return false }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let stripped = cell.replacingOccurrences(of: ":", with: "")
                .trimmingCharacters(in: .whitespaces)
            return stripped.count >= 3 && stripped.allSatisfy { $0 == "-" }
        }
    }

    static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func stripQuoteMarker(_ line: String) -> String {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix(">") else { return trimmed }
        trimmed.removeFirst()
        return trimmed.hasPrefix(" ") ? String(trimmed.dropFirst()) : trimmed
    }

    /// `true` se la riga apre una struttura nuova: usato per chiudere un paragrafo.
    private static func startsStructure(_ line: String, lines: [String], at index: Int) -> Bool {
        if fenceInfo(line) != nil { return true }
        if headingInfo(line) != nil { return true }
        if isRule(line) { return true }
        if bulletInfo(line) != nil { return true }
        if orderedInfo(line) != nil { return true }
        if line.trimmingCharacters(in: .whitespaces).hasPrefix(">") { return true }
        if line.contains("|"), index + 1 < lines.count, isTableSeparator(lines[index + 1]) { return true }
        return false
    }
}
