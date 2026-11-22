import Observation

/// Tiene da parte l'ultimo risultato del parser.
///
/// Il motivo e' pratico: il corpo di una vista SwiftUI viene rivalutato ogni
/// volta che cambia qualunque stato osservato, compreso un semplice passaggio
/// del puntatore sulla tendina. Senza questa memoria, ogni hover ri-analizzerebbe
/// l'intera risposta.
@MainActor
final class MarkdownRenderCache {

    private var cachedSource: String?
    private var cachedResult: MarkdownParseResult?

    func result(for source: String) -> MarkdownParseResult {
        if cachedSource == source, let cachedResult {
            return cachedResult
        }
        let parsed = MarkdownBlockParser.parse(source)
        cachedSource = source
        cachedResult = parsed
        return parsed
    }
}
