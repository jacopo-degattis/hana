import AppKit
import Foundation

/// Una verifica della conversazione con il provider, da riga di comando.
///
/// Si avvia con `Hana --probe-llm <indirizzo> [modello]`: configura il provider
/// attivo su quell'indirizzo, prova la connessione e poi manda una richiesta,
/// stampando i pezzi di risposta man mano che arrivano.
///
/// Serve a provare tutta la catena HTTP — richiesta, streaming, conteggio dei
/// token, gestione degli errori — contro un server finto, senza consumare
/// credito e senza dipendere da un servizio esterno.
@MainActor
enum LLMProbe {

    static var arguments: (url: String, model: String)? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--probe-llm"), index + 1 < arguments.count else {
            return nil
        }
        let model = index + 2 < arguments.count ? arguments[index + 2] : "modello-di-prova"
        return (arguments[index + 1], model)
    }

    static func run(environment: AppEnvironment, url: String, model: String) async {
        print("── Sonda del provider ──────────────────────────────────")
        print("indirizzo: \(url)")
        print("modello:   \(model)")

        var provider = environment.settings.activeProvider
        provider.baseURL = url
        provider.model = model
        provider.requiresKey = false
        provider.extraHeaders = [:]
        environment.settings.upsert(provider)
        environment.settings.activeProviderID = provider.id

        let client = OpenAICompatibleClient(provider: provider, keychain: environment.keychain)

        print("\n[1] verifica della connessione")
        let report = await client.probe()
        print("    esito: \(report.outcome)")
        print("    \(report.headline)")
        if let detail = report.detail { print("    \(detail)") }
        if let suggestion = report.suggestion { print("    suggerimento: \(suggestion)") }

        print("\n[2] elenco dei modelli")
        do {
            let models = try await client.listModels()
            print("    \(models.count) modelli: \(models.prefix(5).joined(separator: ", "))")
        } catch {
            print("    errore: \(error.localizedDescription)")
        }

        print("\n[3] richiesta in streaming")
        let request = LLMRequest(
            messages: [
                .system("Rispondi in modo conciso."),
                .user("Elenca tre cose da ricordare domani."),
            ],
            model: model,
            temperature: 0.5
        )

        var answer = ""
        var reasoning = ""
        var usage: TokenUsage?
        var chunks = 0

        do {
            for try await delta in client.stream(request) {
                chunks += 1
                answer += delta.content
                reasoning += delta.reasoning
                if let reported = delta.usage { usage = reported }
            }
            print("    pezzi ricevuti: \(chunks)")
            print("    risposta: \(answer.count) caratteri")
            print("    ---")
            print(answer.split(separator: "\n").map { "    " + $0 }.joined(separator: "\n"))
            if !reasoning.isEmpty {
                print("    ragionamento: \(reasoning.count) caratteri")
            }
            if let usage {
                print("    token: prompt \(usage.promptTokens ?? 0), risposta \(usage.completionTokens ?? 0), totale \(usage.totalTokens ?? 0)")
            }
        } catch {
            print("    errore: \(error.localizedDescription)")
            if let suggestion = (error as? LocalizedError)?.recoverySuggestion {
                print("    suggerimento: \(suggestion)")
            }
        }

        print("\n[4] errore provocato: endpoint inesistente")
        var broken = provider
        broken.baseURL = url + "/non-esiste"
        let brokenClient = OpenAICompatibleClient(provider: broken, keychain: environment.keychain)
        let brokenReport = await brokenClient.probe()
        print("    esito: \(brokenReport.outcome)")
        print("    \(brokenReport.headline)")
        if let suggestion = brokenReport.suggestion { print("    suggerimento: \(suggestion)") }

        print("────────────────────────────────────────────────────────")
        NSApp.terminate(nil)
    }
}
