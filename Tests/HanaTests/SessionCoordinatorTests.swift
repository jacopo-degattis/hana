import Foundation
import Testing
@testable import Hana

@Suite("Coordinatore di sessione", .serialized)
@MainActor
struct SessionCoordinatorTests {

    private func makeSettings() -> AppSettings {
        let defaults = UserDefaults(suiteName: "com.hana.tests.\(UUID().uuidString)")!
        return AppSettings(store: PreferencesStore(defaults: defaults))
    }

    private func makeCoordinator(
        text: String = "Riassumi in tre punti cosa devo fare domani",
        answer: String = "Ecco tre punti.",
        capture: PreviewAudioSource = PreviewAudioSource()
    ) -> (SessionCoordinator, PreviewLLMClient) {
        let settings = makeSettings()
        let coordinator = SessionCoordinator(
            settings: settings,
            permissions: PermissionsService(),
            keychain: InMemorySecretStore(),
            capture: capture,
            transcriber: PreviewTranscriber(text: text)
        )
        coordinator.requiresSystemPermissions = false

        let client = PreviewLLMClient(answer: answer)
        coordinator.clientFactory = { _ in client }
        return (coordinator, client)
    }

    /// Aspetta che la fase soddisfi la condizione, o scade.
    private func wait(
        _ coordinator: SessionCoordinator,
        _ matches: (SessionPhase) -> Bool,
        timeout: TimeInterval = 5
    ) async {
        var waited = 0.0
        while !matches(coordinator.phase), waited < timeout {
            try? await Task.sleep(for: .milliseconds(20))
            waited += 0.02
        }
    }

    @Test("Una sessione arriva alla risposta con la trascrizione giusta")
    func sessionReachesAnswer() async {
        let (coordinator, _) = makeCoordinator(text: "Che ore sono a Tokyo?")

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        #expect(coordinator.phase == .answered)
        #expect(coordinator.answer == "Ecco tre punti.")
        #expect(coordinator.submittedTranscript == "Che ore sono a Tokyo?")
    }

    /// Questa e' la regressione che conta.
    ///
    /// La trascrizione definitiva arriva *dopo* che l'utente ha smesso di
    /// parlare, cioe' quando la sessione e' gia' passata alla generazione. Se il
    /// lettore della trascrizione fosse legato al token della sessione, l'ultimo
    /// pezzo verrebbe scartato e Hana risponderebbe "non ho sentito nulla" dopo
    /// aver sentito benissimo.
    @Test("La trascrizione definitiva non va persa quando si smette di parlare")
    func finalTranscriptSurvivesGeneration() async {
        let (coordinator, _) = makeCoordinator(text: "Una richiesta qualunque")

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })

        // Si chiude l'ascolto senza aspettare: la trascrizione definitiva deve
        // ancora arrivare e deve essere raccolta lo stesso.
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        #expect(coordinator.submittedTranscript == "Una richiesta qualunque")
        #expect(coordinator.phase == .answered)
    }

    @Test("Senza parlato la sessione finisce in errore, non in attesa")
    func silenceEndsInFailure() async {
        let (coordinator, _) = makeCoordinator(text: "")

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { if case .failed = $0 { true } else { false } })

        guard case .failed(let failure) = coordinator.phase else {
            Issue.record("atteso un guasto, trovato \(coordinator.phase)")
            return
        }
        #expect(failure.isRetryable)
        #expect(coordinator.answer.isEmpty)
    }

    @Test("Annullare riporta tutto a zero")
    func cancelResets() async {
        let (coordinator, _) = makeCoordinator()

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.cancel()

        #expect(coordinator.phase == .idle)
        #expect(coordinator.answer.isEmpty)
        #expect(coordinator.liveTranscript.isEmpty)
    }

    @Test("Un errore del modello diventa un guasto leggibile")
    func modelFailureIsReported() async {
        let settings = makeSettings()
        let coordinator = SessionCoordinator(
            settings: settings,
            permissions: PermissionsService(),
            keychain: InMemorySecretStore(),
            capture: PreviewAudioSource(),
            transcriber: PreviewTranscriber(text: "Domanda")
        )
        coordinator.requiresSystemPermissions = false
        coordinator.clientFactory = { _ in FailingLLMClient() }

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { if case .failed = $0 { true } else { false } })

        guard case .failed(let failure) = coordinator.phase else {
            Issue.record("atteso un guasto")
            return
        }
        #expect(failure.message.contains("chiave API"))
        #expect(failure.settingsSection == .providers)
    }

    @Test("Un seguito conserva la conversazione")
    func followUpKeepsContext() async {
        let (coordinator, client) = makeCoordinator(text: "Prima domanda")

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        coordinator.submitFollowUp("E poi?")
        await wait(coordinator, { $0 == .answered && $0 != .idle })

        #expect(coordinator.submittedTranscript == "E poi?")
        #expect(client.lastRequest?.messages.count ?? 0 >= 3)
        #expect(client.lastRequest?.messages.first?.role == .system)
        #expect(client.lastRequest?.messages.last?.content == "E poi?")
    }

    @Test("Rigenerare non accumula la risposta precedente nel contesto")
    func regenerateDoesNotDuplicate() async {
        let (coordinator, client) = makeCoordinator(text: "Domanda")

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        let messagesAfterFirst = client.lastRequest?.messages.count ?? 0

        coordinator.regenerate()
        await wait(coordinator, { $0 == .answered })

        // Rigenerando, la risposta precedente esce dalla memoria: il contesto
        // non deve crescere.
        #expect(client.lastRequest?.messages.count == messagesAfterFirst)
        #expect(coordinator.answer == "Ecco tre punti.")
    }

    @Test("Il prompt di sistema del provider viene mandato per primo")
    func systemPromptIsSent() async {
        let (coordinator, client) = makeCoordinator()

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        let system = client.lastRequest?.messages.first
        #expect(system?.role == .system)
        #expect(system?.content.contains("Hana") == true)
    }

    @Test("Lo scambio concluso viene consegnato allo storico")
    func exchangeIsReported() async {
        let (coordinator, _) = makeCoordinator(text: "Domanda")
        var received: Exchange?

        coordinator.onExchangeCompleted = { received = $0 }

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        #expect(received?.transcript == "Domanda")
        #expect(received?.answer == "Ecco tre punti.")
        #expect(received?.model.isEmpty == false)
    }

    @Test("Il provider attivo e' quello che compare nello scambio")
    func exchangeRecordsProvider() async {
        let (coordinator, _) = makeCoordinator(text: "Domanda")
        var received: Exchange?
        coordinator.onExchangeCompleted = { received = $0 }

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        #expect(received?.providerName == "OpenRouter")
    }

    @Test("Una nuova richiesta azzera la conversazione precedente")
    func newRequestClearsConversation() async {
        let (coordinator, client) = makeCoordinator(text: "Prima")

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        coordinator.dismiss()
        #expect(coordinator.phase == .idle)

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })
        coordinator.finishListening()
        await wait(coordinator, { $0 == .answered })

        // Solo il prompt di sistema e la nuova domanda.
        #expect(client.lastRequest?.messages.count == 2)
    }

    @Test("Durante una sessione non ne parte un'altra")
    func busySessionIgnoresNewRequests() async {
        let (coordinator, _) = makeCoordinator()

        coordinator.startListening()
        await wait(coordinator, { $0.isCapturingAudio })

        // Una seconda pressione mentre si ascolta chiude l'ascolto, non ne apre
        // un altro.
        coordinator.startListening()
        #expect(coordinator.phase.isCapturingAudio || coordinator.phase == .finalizing)
    }
}
