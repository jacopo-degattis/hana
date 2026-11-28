import AVFoundation
import Foundation
import Observation
import Speech

/// Il cuore di Hana: tiene insieme ascolto, trascrizione e risposta, e decide
/// cosa mostrare in ogni istante.
///
/// Tutto passa da qui. Le viste non chiamano mai un servizio: leggono `phase` e
/// i testi, e chiedono al coordinatore di fare qualcosa. Cosi' la logica si puo'
/// provare senza interfaccia e non ci sono due punti che decidono la stessa cosa.
@MainActor
@Observable
final class SessionCoordinator {

    // MARK: - Stato osservabile

    private(set) var phase: SessionPhase = .idle

    /// Il testo gia' confermato dal trascrittore.
    private(set) var transcriptFinalized = ""
    /// Il testo ancora provvisorio: cambia mentre si parla.
    private(set) var transcriptVolatile = ""
    /// Il testo della richiesta in corso, congelato quando parte l'invio.
    private(set) var submittedTranscript = ""

    /// La risposta che sta arrivando, token per token.
    private(set) var answer = ""
    /// Il ragionamento del modello, se il provider lo espone.
    private(set) var reasoning = ""

    /// I livelli delle barre della waveform, da 0 a 1.
    private(set) var audioLevels: [Float] = Array(repeating: 0, count: AudioLevelMeter.barCount)

    /// Le fonti consultate durante la sessione, se il modello ha cercato.
    private(set) var sources: [SearchResult] = []

    /// L'ultimo scambio concluso, usato dallo storico.
    private(set) var lastExchange: Exchange?

    /// Il provider e il modello con cui si sta parlando, per il badge nella tendina.
    private(set) var providerName = ""
    private(set) var modelName = ""

    /// Chiamata a ogni cambio di fase: serve al controller dell'overlay, che deve
    /// riposizionare le finestre, cosa che SwiftUI da sola non puo' fare.
    var onPhaseChange: ((SessionPhase) -> Void)?

    /// Chiamata quando uno scambio e' concluso e va nello storico.
    var onExchangeCompleted: ((Exchange) -> Void)?

    /// Se `false`, l'ascolto parte anche senza i permessi di sistema.
    ///
    /// Serve alle sonde da riga di comando, che lavorano su file audio: li' il
    /// microfono non c'entra, e chiedere il permesso non avrebbe senso.
    var requiresSystemPermissions = true


    // MARK: - Dipendenze

    private let settings: AppSettings
    private let permissions: PermissionsService
    private let models: SpeechModelManager
    private let capture: AudioCapturing
    private let transcriber: TranscriptionService
    private let keychain: any SecretStoring

    /// Il lavoro in corso. Ce n'e' sempre al massimo uno: avviarne un altro
    /// annulla il precedente.
    private var pipeline: Task<Void, Never>?
    /// Chi legge la trascrizione mentre arriva.
    private var transcriptionTask: Task<Void, Never>?
    /// Chi aggiorna la waveform e, se serve, conta il silenzio.
    private var monitoringTask: Task<Void, Never>?

    /// Tiene insieme i pezzi della trascrizione.
    private var assembler = TranscriptAssembler()

    /// I turni precedenti della conversazione, per i follow-up.
    ///
    /// Si tiene solo la coda: una conversazione che cresce senza limite
    /// significherebbe pagare sempre di piu' per ogni richiesta, e prima o poi
    /// superare la finestra del modello.
    private var conversation: [ChatMessage] = []
    private static let conversationTurnLimit = 12

    /// Quanti giri di ricerca al massimo prima di accontentarsi.
    ///
    /// Senza un limite, un modello indeciso potrebbe continuare a cercare
    /// all'infinito — e nel notch l'utente resterebbe davanti a un'attesa senza
    /// fine.
    private static let maxSearchRounds = 3

    static let searchToolName = "web_search"
    static let searchQueryParameter = "query"

    private static let searchTool = ToolDefinition(
        name: searchToolName,
        description: """
        Cerca sul web e restituisce i risultati più pertinenti, con titolo,         indirizzo e un estratto del contenuto. Usalo quando la risposta dipende         da fatti recenti, da dati che cambiano nel tempo (prezzi, notizie,         versioni, classifiche) o da qualcosa che non puoi sapere con certezza.         Non usarlo per domande a cui sai già rispondere.
        """,
        parameterName: searchQueryParameter,
        parameterDescription: "Le parole da cercare, nella lingua della domanda"
    )

    /// Identifica la sessione corrente. Ogni risultato che arriva da una sessione
    /// vecchia viene scartato: senza questo, una risposta lenta di due richieste
    /// fa finire la prima nella tendina della seconda.
    private var sessionToken = UUID()

    /// Identifica l'ascolto in corso.
    ///
    /// E' separato da `sessionToken` per una ragione precisa: la trascrizione
    /// definitiva arriva *dopo* che l'utente ha smesso di parlare, cioe' quando
    /// il token della sessione e' gia' cambiato per passare alla generazione.
    /// Legando l'ascolto a quel token, l'ultimo pezzo di trascrizione — quello
    /// che promuove l'ipotesi a testo definitivo — veniva scartato, e Hana
    /// rispondeva "non ho sentito nulla" dopo aver sentito benissimo.
    private var captureToken: UUID?
    /// Il filo della conversazione, per i follow-up.
    private var threadID = UUID()

    init(
        settings: AppSettings,
        permissions: PermissionsService,
        keychain: any SecretStoring = KeychainStore(),
        models: SpeechModelManager = SpeechModelManager(),
        capture: AudioCapturing = AudioCaptureService(),
        transcriber: TranscriptionService = SpeechAnalyzerTranscriber()
    ) {
        self.settings = settings
        self.permissions = permissions
        self.keychain = keychain
        self.models = models
        self.capture = capture
        self.transcriber = transcriber
        refreshProviderLabels()
    }

    // MARK: - Testi derivati

    /// Quello che si vede durante l'ascolto: definitivo piu' provvisorio.
    var liveTranscript: String {
        (transcriptFinalized + transcriptVolatile).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Il testo su cui si sta lavorando: la richiesta inviata, o quella in ascolto.
    var activeTranscript: String {
        submittedTranscript.isEmpty ? liveTranscript : submittedTranscript
    }

    var hasAnswer: Bool { !answer.isEmpty }

    /// `true` quando la tendina mostra qualcosa che vale la pena leggere.
    var hasContent: Bool {
        !activeTranscript.isEmpty || !answer.isEmpty || phase.isBusy
    }

    // MARK: - Comandi

    /// Arriva dalla scorciatoia, gia' interpretata secondo la modalita' scelta.
    func handle(trigger: HotKeyTrigger) {
        switch trigger {
        case .start:
            startListening()
        case .stop:
            finishListening()
        case .cancel:
            cancel()
        }
    }

    /// Inizia una sessione di ascolto.
    func startListening() {
        guard phase.canStartNewRequest else {
            Log.app.debug("Richiesta ignorata: fase \(String(describing: self.phase), privacy: .public)")
            return
        }

        threadID = UUID()
        conversation.removeAll()
        resetContent()
        refreshProviderLabels()
        setPhase(.preparing(.permissions))

        let capture = UUID()
        captureToken = capture
        launch { token in
            await self.runListening(token: token, capture: capture)
        }
    }

    /// Chiude l'ascolto e manda avanti la richiesta.
    func finishListening() {
        guard phase.isCapturingAudio else { return }
        setPhase(.finalizing)
        launch { token in
            await self.runGeneration(token: token)
        }
    }

    /// Annulla tutto senza inviare niente.
    func cancel() {
        captureToken = nil
        teardownAudio()
        pipeline?.cancel()
        pipeline = nil
        sessionToken = UUID()
        resetContent()
        setPhase(.idle)
    }

    /// Scarta la tendina: la sessione e' conclusa, sparisce dalla vista.
    func dismiss() {
        guard !phase.isBusy else { return }
        setPhase(.idle)
    }

    /// Ripete l'ultima richiesta.
    func regenerate() {
        guard !phase.isBusy, !activeTranscript.isEmpty else { return }
        // Lo scambio precedente non vale piu': se restasse nella memoria, il
        // modello vedrebbe la propria risposta come contesto e la ripeterebbe.
        if conversation.last?.role == .assistant { conversation.removeLast() }
        if conversation.last?.role == .user { conversation.removeLast() }

        submittedTranscript = activeTranscript
        answer = ""
        reasoning = ""
        sources = []
        setPhase(.thinking(startedAt: Date()))
        launch { token in
            await self.runGeneration(token: token)
        }
    }

    /// Continua la conversazione con una domanda scritta a mano.
    func submitFollowUp(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !phase.isBusy else { return }
        submittedTranscript = trimmed
        answer = ""
        reasoning = ""
        sources = []
        setPhase(.thinking(startedAt: Date()))
        launch { token in
            await self.runGeneration(token: token)
        }
    }

    /// Riprova dopo un errore, con la stessa richiesta.
    func retry() {
        guard case .failed = phase else { return }
        guard !activeTranscript.isEmpty else {
            startListening()
            return
        }
        answer = ""
        reasoning = ""
        setPhase(.thinking(startedAt: Date()))
        launch { token in
            await self.runGeneration(token: token)
        }
    }

    /// Allinea le etichette al provider attivo. Chiamata anche quando cambiano le
    /// impostazioni, cosi' il badge non mente.
    func refreshProviderLabels() {
        let provider = settings.activeProvider
        providerName = provider.name
        modelName = provider.model
    }

    // MARK: - Fasi

    private func setPhase(_ newPhase: SessionPhase) {
        guard newPhase != phase else { return }
        phase = newPhase
        onPhaseChange?(newPhase)
    }

    private func resetContent() {
        assembler.reset()
        transcriptFinalized = ""
        transcriptVolatile = ""
        submittedTranscript = ""
        answer = ""
        reasoning = ""
        sources = []
        audioLevels = Array(repeating: 0, count: AudioLevelMeter.barCount)
    }

    /// Avvia un pezzo di lavoro, annullando quello precedente.
    ///
    /// Il token cambia *prima* di creare il task, cosi' quello vecchio si accorge
    /// subito di non essere piu' quello giusto e non scrive nulla.
    private func launch(_ work: @escaping (UUID) async -> Void) {
        pipeline?.cancel()
        let token = UUID()
        sessionToken = token
        pipeline = Task { await work(token) }
    }

    private func isCurrent(_ token: UUID) -> Bool {
        token == sessionToken && !Task.isCancelled
    }

    // MARK: - Ascolto

    private func runListening(token: UUID, capture captureToken: UUID) async {
        guard isCurrent(token) else { return }

        // 1. I permessi: senza, non ha senso accendere nulla.
        guard !requiresSystemPermissions || permissions.canListen else {
            setPhase(.failed(.noPermissions()))
            return
        }

        // 2. La lingua e il modello locale che le corrisponde.
        let locale = await resolvedLocale()
        setPhase(.preparing(.warmup))

        do {
            try await models.ensureInstalled(locale: locale) { [weak self] progress in
                guard let self, self.isCurrent(token) else { return }
                // Il messaggio di download si mostra solo se c'e' davvero qualcosa
                // da scaricare: altrimenti si vedrebbe "scarico il modello" per
                // un istante anche quando e' gia' tutto pronto.
                guard progress < 1 else { return }
                self.setPhase(.preparing(.downloadingModel(progress: progress)))
            }
        } catch {
            Log.speech.error("Modello non disponibile: \(error.localizedDescription, privacy: .public)")
            setPhase(.failed(failure(from: error, section: .transcription)))
            return
        }

        guard isCurrent(token) else { return }

        // 3. Il motore di trascrizione, che dice anche in che formato vuole l'audio.
        let format: AVAudioFormat?
        do {
            format = try await transcriber.prepare(locale: locale)
        } catch {
            Log.speech.error("Preparazione fallita: \(error.localizedDescription, privacy: .public)")
            setPhase(.failed(failure(from: error, section: .transcription)))
            return
        }

        guard let format, isCurrent(token) else {
            setPhase(.failed(failure(from: SpeechAnalyzerTranscriber.TranscriptionError.noAudioFormat, section: .transcription)))
            return
        }

        // 4. Il microfono.
        let audio: AsyncStream<AnalyzerInput>
        do {
            audio = try capture.start(targetFormat: format)
        } catch {
            Log.audio.error("Cattura non avviata: \(error.localizedDescription, privacy: .public)")
            setPhase(.failed(failure(from: error, section: nil)))
            return
        }

        guard isCurrent(token) else {
            capture.stop()
            return
        }

        // 5. La trascrizione, consumata mentre arriva. Nota il token: e' quello
        // dell'ascolto, non quello della sessione, perche' deve sopravvivere al
        // passaggio alla generazione.
        consumeTranscription(of: audio, token: captureToken)

        setPhase(.listening(startedAt: Date()))
        await monitorListening(token: token)
    }

    /// Legge gli eventi del trascrittore e li riversa nello stato osservabile.
    ///
    /// `token` e' quello dell'ascolto: questo task deve continuare a lavorare
    /// anche quando la sessione passa alla generazione, altrimenti l'ultima
    /// trascrizione — l'unica definitiva — va persa.
    private func consumeTranscription(of audio: AsyncStream<AnalyzerInput>, token: UUID) {
        transcriptionTask?.cancel()
        transcriptionTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await event in self.transcriber.transcribe(audio) {
                    guard self.captureToken == token else { return }
                    self.assembler.apply(event)

                    if self.settings.transcription.showPartialTranscript || event == .finished {
                        self.transcriptFinalized = self.assembler.confirmedText
                        self.transcriptVolatile = self.assembler.volatile
                    } else {
                        self.transcriptFinalized = self.assembler.confirmedText
                    }

                    if event == .finished { return }
                }
            } catch {
                guard self.captureToken == token else { return }
                Log.speech.error("Trascrizione interrotta: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Aggiorna la waveform e, in modalita' "parla e basta", conta il silenzio.
    private func monitorListening(token: UUID) async {
        var detector = SilenceDetector(
            silenceTimeout: settings.behavior.silenceTimeout,
            sensitivity: settings.behavior.vadSensitivity
        )
        let usesVoiceActivity = settings.behavior.activationMode == .voiceActivity

        while isCurrent(token), phase.isCapturingAudio {
            audioLevels = capture.meter.levels

            if usesVoiceActivity {
                detector.ingest(level: capture.meter.current, duration: 0.05)
                if detector.isFinished {
                    Log.audio.debug("Silenzio rilevato: chiudo l'ascolto")
                    finishListening()
                    return
                }
            }

            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    // MARK: - Risposta

    private func runGeneration(token: UUID) async {
        guard isCurrent(token) else { return }

        if phase == .finalizing {
            await settleTranscript(token: token)
            guard isCurrent(token) else { return }
        }

        guard !submittedTranscript.isEmpty else {
            // Se non e' arrivato nulla, quasi sempre il problema e' il microfono
            // piu' che il modello: dirlo aiuta a cercare nel posto giusto.
            if !capture.didHearAnything {
                setPhase(.failed(SessionFailure(
                    title: "Il microfono non ha sentito niente",
                    message: "La registrazione è finita senza che arrivasse alcun suono.",
                    suggestion: "Controlla che il microfono giusto sia selezionato in Impostazioni di Sistema > Audio, e che non sia muto.",
                    isRetryable: true
                )))
            } else {
                setPhase(.failed(.emptyTranscript()))
            }
            return
        }

        setPhase(.thinking(startedAt: Date()))

        let provider = settings.activeProvider
        guard provider.isConfigured else {
            setPhase(.failed(.notConfigured()))
            return
        }

        let client = makeClient(for: provider)
        var messages = messages(for: submittedTranscript, provider: provider)
        var usage: TokenUsage?
        var searchRounds = 0

        // Il ciclo: il modello pensa, eventualmente chiede di cercare, Hana
        // cerca e gli rimanda i risultati, il modello riprende. Si ferma appena
        // il modello risponde senza chiedere altro.
        while true {
            guard isCurrent(token) else { return }

            answer = ""
            setPhase(.thinking(startedAt: Date()))

            let request = LLMRequest(
                messages: messages,
                model: provider.model,
                temperature: provider.temperature,
                maxTokens: provider.maxTokens,
                extraHeaders: provider.extraHeaders,
                conversationID: threadID,
                tools: tools(for: provider)
            )

            var accumulator = ToolCallAccumulator()
            var hasStartedStreaming = false

            do {
                for try await delta in client.stream(request) {
                    guard isCurrent(token) else { return }

                    if !delta.reasoning.isEmpty {
                        reasoning += delta.reasoning
                    }

                    for piece in delta.toolCalls {
                        accumulator.append(piece)
                    }

                    if !delta.content.isEmpty {
                        if !hasStartedStreaming {
                            hasStartedStreaming = true
                            setPhase(.streaming(startedAt: Date()))
                        }
                        answer += delta.content
                    }

                    if let reported = delta.usage { usage = reported }
                }
            } catch {
                guard isCurrent(token) else { return }
                Log.llm.error("Richiesta fallita: \(error.localizedDescription, privacy: .public)")
                setPhase(.failed(failure(from: error, section: (error as? LLMError)?.settingsSection)))
                return
            }

            let calls = accumulator.calls()
            guard !calls.isEmpty else { break }

            // Il modello ha chiesto degli strumenti. Se non e' il momento di
            // eseguirli — nessuna ricerca attiva, o troppi giri — si chiude con
            // quello che si ha, invece di restare in un ciclo senza uscita.
            guard searchRounds < Self.maxSearchRounds,
                  calls.contains(where: { $0.name == Self.searchToolName }) else {
                if answer.isEmpty {
                    setPhase(.failed(SessionFailure(
                        title: "Il modello ha chiesto qualcosa che non so fare",
                        message: "Ha chiesto di usare «\(calls.first?.name ?? "?")», che Hana non ha a disposizione.",
                        suggestion: "Controlla che la ricerca sia attiva nella scheda Ricerca delle impostazioni.",
                        settingsSection: .search
                    )))
                    return
                }
                break
            }

            searchRounds += 1
            messages.append(.assistant(toolCalls: calls))

            for call in calls {
                guard isCurrent(token) else { return }

                guard call.name == Self.searchToolName else {
                    messages.append(.toolResult("Strumento sconosciuto: \(call.name)", for: call.id))
                    continue
                }

                let query = call.decodedArguments()[Self.searchQueryParameter] ?? ""
                messages.append(.toolResult(await search(query: query, token: token), for: call.id))
                guard isCurrent(token) else { return }
            }
        }

        guard isCurrent(token) else { return }

        guard !answer.isEmpty else {
            setPhase(.failed(failure(from: LLMError.emptyResponse, section: nil)))
            return
        }

        finishExchange(usage: usage)
    }

    /// Esegue una ricerca e restituisce il testo da rimandare al modello.
    ///
    /// Non lancia mai: un guasto della ricerca non deve far fallire la risposta.
    /// Il modello riceve il motivo e può dire che non è riuscito a verificare.
    private func search(query: String, token: UUID) async -> String {
        let searchSettings = settings.search
        guard searchSettings.isConfigured(keychain: keychain) else {
            return "La ricerca non è configurata. Rispondi con quello che sai e dillo."
        }

        setPhase(.searching(startedAt: Date(), query: query))

        do {
            let engine = searchFactory?(searchSettings)
                ?? searchSettings.engine.makeEngine(settings: searchSettings, keychain: keychain)
            let results = try await engine.search(query, limit: searchSettings.maxResults)
            guard isCurrent(token) else { return "" }

            guard !results.isEmpty else {
                return SearchFormatter.text(for: [], query: query)
            }

            // Le fonti si accumulano senza doppioni: lo stesso link puo' uscire
            // da due ricerche nella stessa risposta.
            for result in results where !sources.contains(where: { $0.url == result.url }) {
                sources.append(result)
            }
            return SearchFormatter.text(for: results, query: query)
        } catch {
            Log.llm.error("Ricerca fallita: \(error.localizedDescription, privacy: .public)")
            return "La ricerca per «\(query)» non è riuscita: \(error.localizedDescription)"
        }
    }

    /// Cosa dire al modello della ricerca.
    ///
    /// Scritto per essere letto da un modello piccolo: dice come si chiama lo
    /// strumento, quando usarlo, quando no, e cosa fare se non porta niente. Un
    /// modello che sa di poter cercare inventa molto meno.
    private static let searchGuidance = """
    ## Ricerca sul web

    Hai a disposizione lo strumento `web_search`: cerca sul web e ti restituisce \
    i risultati con titolo, indirizzo e un estratto del contenuto.

    Usalo quando la risposta dipende da qualcosa che non puoi sapere con \
    certezza: notizie, prezzi, classifiche, versioni di software, eventi recenti, \
    dati che cambiano nel tempo. In quei casi non rispondere a memoria: cerca.

    Non usarlo per domande a cui sai gia' rispondere, per opinioni, per calcoli o \
    per riscrivere un testo.

    Dopo aver cercato:
    - rispondi basandoti sui risultati, e cita l'indirizzo della fonte quando \
    affermi un fatto che viene da li';
    - se i risultati non bastano o non sono pertinenti, dillo in una riga invece \
    di riempire il vuoto con quello che ricordi;
    - se la ricerca fallisce, dillo e rispondi con quello che sai, segnalando che \
    non hai potuto verificare.
    """

    /// Gli strumenti da dichiarare al modello, se ha senso dichiararne.
    private func tools(for provider: ProviderConfig) -> [ToolDefinition] {
        guard provider.kind == .openAICompatible,
              settings.search.isConfigured(keychain: keychain) else { return [] }
        return [Self.searchTool]
    }

    /// Il client giusto per il provider scelto.
    ///
    /// Sostituibile: la sonda di rendering ne inietta uno che risponde subito,
    /// senza rete, cosi' le immagini si possono produrre ovunque.
    var clientFactory: ((ProviderConfig) -> LLMClient)?

    /// Il motore di ricerca da usare. Sostituibile per le prove, come il client.
    var searchFactory: ((SearchSettings) -> any SearchEngine)?

    private func makeClient(for provider: ProviderConfig) -> LLMClient {
        if let clientFactory { return clientFactory(provider) }

        return switch provider.kind {
        case .openAICompatible:
            OpenAICompatibleClient(provider: provider, keychain: keychain)
        case .appleOnDevice:
            FoundationModelsClient(
                instructions: provider.systemPromptOverride ?? settings.systemPrompt
            )
        }
    }

    /// Costruisce la conversazione da mandare al modello.
    private func messages(for transcript: String, provider: ProviderConfig) -> [ChatMessage] {
        var result: [ChatMessage] = []

        var system = (provider.systemPromptOverride ?? settings.systemPrompt)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Il modello piccolo, e in particolare quello locale, tende a ignorare
        // uno strumento di cui non si parla nel prompt: dichiararlo fra i
        // `tools` non basta.
        if !tools(for: provider).isEmpty {
            system += system.isEmpty ? Self.searchGuidance : "\n\n" + Self.searchGuidance
        }
        if !system.isEmpty {
            result.append(.system(system))
        }

        result.append(contentsOf: conversation)
        result.append(.user(transcript))
        return result
    }

    /// Ferma l'audio, aspetta la trascrizione definitiva e congela la richiesta.
    private func settleTranscript(token: UUID) async {
        capture.stop()
        await transcriber.finish()

        // La trascrizione definitiva arriva un attimo dopo la fine dell'audio:
        // si aspetta, ma non all'infinito, altrimenti un guasto del motore
        // lascerebbe Hana in elaborazione per sempre.
        let deadline = Date().addingTimeInterval(3)
        while isCurrent(token), !assembler.isFinished, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(40))
        }

        transcriptionTask?.cancel()
        transcriptionTask = nil
        monitoringTask?.cancel()
        monitoringTask = nil
        captureToken = nil

        transcriptFinalized = assembler.confirmedText
        transcriptVolatile = ""
        submittedTranscript = transcriptFinalized
    }

    private func teardownAudio() {
        capture.stop()
        transcriptionTask?.cancel()
        transcriptionTask = nil
        monitoringTask?.cancel()
        monitoringTask = nil
    }

    /// Chiude lo scambio, lo consegna allo storico e passa alla fase finale.
    private func finishExchange(usage: TokenUsage? = nil) {
        // Lo scambio entra nella memoria della conversazione solo se e' andato a
        // buon fine: cosi' un tentativo fallito non sporca il contesto.
        if !submittedTranscript.isEmpty, !answer.isEmpty {
            conversation.append(.user(submittedTranscript))
            conversation.append(.assistant(answer))
            if conversation.count > Self.conversationTurnLimit {
                conversation.removeFirst(conversation.count - Self.conversationTurnLimit)
            }
        }

        let exchange = Exchange(
            threadID: threadID,
            transcript: submittedTranscript,
            answer: answer,
            reasoning: reasoning.isEmpty ? nil : reasoning,
            providerID: settings.activeProvider.id,
            providerName: providerName,
            model: modelName,
            duration: phase.startedAt.map { Date().timeIntervalSince($0) } ?? 0,
            usage: usage?.asExchangeUsage,
            sources: sources
        )
        lastExchange = exchange
        onExchangeCompleted?(exchange)
        setPhase(.answered)
    }

    // MARK: - Utilità

    /// La lingua con cui trascrivere.
    ///
    /// Quella scelta nelle impostazioni vince sempre. In modalita' automatica si
    /// prende la prima lingua preferita dal sistema che il modello conosce —
    /// `Locale.current` da solo non basta, perche' su un Mac configurato in
    /// inglese ma usato da chi parla italiano riporta comunque inglese.
    private func resolvedLocale() async -> Locale {
        if let identifier = settings.transcription.localeIdentifier {
            return Locale(identifier: identifier)
        }
        return await models.bestSupportedLocale(for: Locale.preferredLanguages) ?? Locale.current
    }

    /// Trasforma un errore tecnico in qualcosa che si possa leggere e capire.
    private func failure(from error: Error, section: SettingsSection?) -> SessionFailure {
        let suggestion = (error as? LocalizedError)?.recoverySuggestion
        return SessionFailure(
            title: "Qualcosa non ha funzionato",
            message: error.localizedDescription,
            suggestion: suggestion,
            isRetryable: true,
            settingsSection: section
        )
    }
}
