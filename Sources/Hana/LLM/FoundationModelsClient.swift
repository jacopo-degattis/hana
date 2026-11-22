import Foundation
import FoundationModels

/// Il modello di Apple, quello che gira sul Mac.
///
/// Non parla HTTP e non vuole chiavi: e' un'altra specie di provider, e per
/// questo ha un client suo. Il resto dell'app non se ne accorge, perche' espone
/// la stessa interfaccia degli altri.
@MainActor
final class FoundationModelsClient: LLMClient {

    private let instructions: String

    init(instructions: String) {
        self.instructions = instructions
    }

    // MARK: - Conversazione

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<LLMDelta, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    let model = SystemLanguageModel.default
                    guard case .available = model.availability else {
                        throw LLMError.modelUnavailable(Self.describe(model.availability))
                    }

                    let session = LanguageModelSession(instructions: instructions)

                    // Il flusso restituisce la risposta *intera* a ogni passo, non
                    // il pezzo nuovo: il delta si ricava da quello che c'era prima.
                    var previous = ""
                    for try await snapshot in session.streamResponse(to: Self.prompt(from: request.messages)) {
                        try Task.checkCancellation()

                        let text = snapshot.content
                        guard text.count > previous.count else { continue }
                        let delta = String(text.dropFirst(previous.count))
                        previous = text
                        continuation.yield(LLMDelta(content: delta))
                    }

                    if previous.isEmpty {
                        throw LLMError.emptyResponse
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: LLMError.network(URLError(.cancelled)))
                } catch let error as LLMError {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: LLMError.modelUnavailable(error.localizedDescription))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func listModels() async throws -> [String] {
        guard case .available = SystemLanguageModel.default.availability else {
            throw LLMError.modelUnavailable(Self.describe(SystemLanguageModel.default.availability))
        }
        // Ce n'e' uno solo, e non ha un nome che si possa scegliere.
        return ["system"]
    }

    func probe() async -> ConnectionReport {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return .success(
                "Modello di Apple disponibile",
                detail: "Gira sul Mac: nessuna chiave, nessuna connessione."
            )
        case .unavailable(let reason):
            return ConnectionReport(
                outcome: .failure,
                headline: "Modello di Apple non disponibile",
                suggestion: Self.suggestion(for: reason)
            )
        }
    }

    // MARK: - Utilità

    /// Trasforma la conversazione in un unico messaggio.
    ///
    /// Il modello di Apple tiene la sua memoria dentro la sessione, ma Hana ne
    /// crea una nuova a ogni richiesta: cosi' il comportamento e' lo stesso degli
    /// altri provider e non ci sono due storie che divergono.
    private static func prompt(from messages: [ChatMessage]) -> String {
        let turns = messages.filter { $0.role != .system }
        guard turns.count > 1 else { return turns.last?.content ?? "" }

        var lines: [String] = []
        for message in turns.dropLast() {
            let speaker = message.role == .user ? "Utente" : "Assistente"
            lines.append("\(speaker): \(message.content)")
        }
        lines.append("Utente: \(turns.last?.content ?? "")")
        return lines.joined(separator: "\n\n")
    }

    private static func describe(_ availability: SystemLanguageModel.Availability) -> String {
        switch availability {
        case .available:
            "disponibile"
        case .unavailable(let reason):
            suggestion(for: reason)
        }
    }

    private static func suggestion(for reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            "Questo Mac non supporta il modello di Apple. Scegli un provider compatibile con OpenAI."
        case .appleIntelligenceNotEnabled:
            "Attiva Apple Intelligence in Impostazioni di Sistema per usare questo provider."
        case .modelNotReady:
            "Il modello si sta ancora preparando: riprova fra qualche minuto."
        @unknown default:
            "Il modello di Apple non è utilizzabile adesso. Scegli un altro provider."
        }
    }
}
