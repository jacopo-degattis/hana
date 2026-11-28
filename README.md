# Hana

<img width="771" height="645" alt="Screenshot 2026-11-29 at 00 35 52" src="https://github.com/user-attachments/assets/978fa859-bb65-475a-a0b3-e31ccc498f3b" />
<img width="771" height="152" alt="Screenshot 2026-11-29 at 00 35 19" src="https://github.com/user-attachments/assets/ec2b9aaf-3a88-40a1-9949-19fff47cea0d" />

Un assistente vocale che vive nel notch del Mac.

Premi una scorciatoia, parla, e la risposta compare in una tendina che scende da
sotto la barra dei menu. La tendina resta lì finché non la scarti o non la apri:
aperta diventa un pannello ampio, scorrevole, con il Markdown reso bene, il
codice copiabile e la possibilità di chiedere un seguito.

Tutto quello che riguarda la voce succede sul Mac. L'unica cosa che esce è il
testo della richiesta, verso il provider che scegli tu.


---

## Cosa serve

- macOS 26 o successivo (per `SpeechAnalyzer`, il modello di dettatura locale di Apple)
- Xcode 27 con gli strumenti a riga di comando
- Un Mac con il notch per l'effetto completo; su altri schermi Hana funziona lo stesso

## Compilare e avviare

```bash
make app       # compila in release e assembla build/Hana.app
make run       # ricostruisce, chiude l'istanza precedente e avvia
make logs      # come sopra, e poi segue i log nel terminale
make test      # esegue i test
make icon      # rigenera l'icona dell'app

make install   # installa in /Applications e la avvia
make uninstall # rimuove da /Applications (i dati restano)
```

Non c'è nessun `.xcodeproj`: il progetto è un pacchetto SwiftPM, e
`Scripts/build_app.sh` assembla il bundle `.app` (Info.plist, icona, firma).
Xcode può comunque aprire `Package.swift` per modificare il codice, ma la build
dell'app passa da `make`.

## Come si avvia

Hana è un'app **agente**: normalmente non compare nel Dock. Quando apri una
finestra come le impostazioni, compare nel Dock e nello switcher delle app finché
non chiudi tutte le finestre. Si
riconosce da un'icona nella barra dei menu — un fiorellino a quattro petali — e
si usa quasi solo con la scorciatoia.

Quattro modi per avviarla:

| Dove | Come |
|---|---|
| **Spotlight** | `⌘Spazio`, scrivi «Hana», `⏎` |
| **Launchpad** | icona Hana nella prima schermata |
| **Terminale** | `open -a Hana` |
| **Finder** | doppio clic su `/Applications/Hana.app` |

Una volta avviata, il punto di accesso è l'icona nella barra dei menu:

- **click sinistro o destro**: apre il menu con nuovo ascolto, tendina, storico, impostazioni, guida ed esci

Per non doverla più avviare a mano, attiva **Apri Hana all'accesso** nella
scheda Generale delle impostazioni. L'elemento di login punta all'app in
`/Applications`: se la sposti o cancelli, smette di funzionare — per questo
`make install` la mette lì e non in `build/`, che `make clean` cancella.

Se la lanci da `make run`, Hana parte dalla copia in `build/`. Va bene per
sviluppare, ma l'elemento di login registrato in quel momento punterebbe alla
cartella di build: meglio installarla per l'uso quotidiano.

## Il primo avvio

Hana chiede due permessi — microfono e dettatura — e poi ti fa scegliere il
provider. La guida introduttiva verifica da sola di essere arrivata in fondo:
alla fine i permessi ci sono, il provider risponde e la scorciatoia è provata.

### Permessi

| Permesso | A cosa serve | Cosa fare se l'hai negato |
|---|---|---|
| Microfono | Ascoltare la richiesta | Impostazioni di Sistema › Privacy e sicurezza › Microfono |
| Dettatura | Trascrivere sul Mac | Impostazioni di Sistema › Privacy e sicurezza › Riconoscimento vocale |

Hana **non** chiede il permesso di Accessibilità: la scorciatoia globale è
registrata a livello di sistema, quindi funziona da qualunque applicazione senza
controllare cosa digiti.

La firma è ad-hoc, e questo ha una conseguenza: **dopo ogni ricostruzione macOS
considera l'app "diversa" e i permessi già concessi non valgono più.** Per
evitarlo una volta sola:

```bash
make cert
```

Crea un certificato di firma locale e lo rende fidato. Da lì in poi `make app`
firma con quello, l'identità resta stabile e i permessi sopravvivono alle
ricostruzioni. Chiede la password del portachiavi una volta — è macOS che la
pretende per modificare le impostazioni di fiducia, e non si può evitare.

Per ripartire puliti dai permessi, in ogni caso:

```bash
make reset-perms
```

## Configurare il provider

Hana parla il dialetto di OpenAI, quindi funziona con chiunque lo parli:

| Provider | Indirizzo | Chiave |
|---|---|---|
| OpenRouter | `https://openrouter.ai/api/v1` | sì |
| OpenCode Go | `https://opencode.ai/inference/go/openai/v1` | sì |
| OpenAI | `https://api.openai.com/v1` | sì |
| Groq | `https://api.groq.com/openai/v1` | sì |
| DeepSeek | `https://api.deepseek.com/v1` | sì |
| Mistral | `https://api.mistral.ai/v1` | sì |
| Ollama | `http://localhost:11434/v1` | no |
| LM Studio | `http://localhost:8080/v1` | no |
| Apple on-device | — | no |
| Personalizzato | qualunque | a scelta |

Nella scheda **Provider** trovi il pulsante **Verifica connessione**: contatta
davvero il provider e dice cosa non va — chiave non valida, host irraggiungibile,
server locale spento, modello inesistente — con un suggerimento su cosa fare.

Per OpenCode Go servono un abbonamento Go e una chiave OpenCode Console.
OpenCode descrive Go come un servizio destinato ad agenti di programmazione:
le richieste di un assistente generico come Hana potrebbero non essere accettate.

La chiave API sta nel Portachiavi di macOS. Non finisce in `UserDefaults`, nei
log o nello storico esportato.

### Il modello di Apple

Il provider **Apple on-device** non usa la rete e non vuole una chiave: risponde
il modello che Apple Intelligence tiene sul Mac. È più lento e meno capace degli
altri, ma funziona anche senza connessione. Richiede Apple Intelligence attiva.

## Ricerca sul web

Hana può far cercare al modello quando una risposta dipende da fatti che non può
conoscere: prezzi, notizie, versioni, classifiche.

Non è Hana a decidere di cercare: è **il modello a chiedere**, quando ritiene di
non sapere abbastanza. Se sa già rispondere, risponde e basta.

Il ciclo è: il modello pensa → chiede di cercare → Hana cerca → il modello legge
i risultati → risponde. Nella tendina vedi la domanda che sta cercando e, nella
risposta aperta, le fonti cliccabili in fondo. Le fonti restano anche nello
storico.

### Configurare un motore

Scheda **Ricerca** delle impostazioni, poi «Permetti al modello di cercare».

| Motore | Cosa serve | Limite | Cosa restituisce |
|---|---|---|---|
| **Brave** | una chiave gratuita da brave.com/search/api | ~2.000 ricerche/mese | titoli, indirizzi, estratti |
| **Tavily** | una chiave gratuita da tavily.com | ~1.000 ricerche/mese | il testo delle pagine, già pulito |
| **SearXNG** | un'istanza tua, anche in locale | quanto vuoi | titoli e frammenti |

**Brave** è il consigliato: non c'è niente da installare, la chiave è gratuita e
non richiede carta di credito. Quando le ricerche del mese finiscono risponde
429, Hana lo dice e ricomincia il mese dopo — non addebita nulla.

Tavily restituisce direttamente il testo leggibile delle pagine, quindi il
modello lavora su contesto migliore, ma il piano gratuito è più stretto.

SearXNG non chiede niente a nessuno, ma va tenuto in esecuzione, e la sua
istanza deve avere `json` fra i `formats` del `settings.yml` — senza, risponde
in HTML e Hana non riesce a leggerla.

Per provare la catena senza chiavi né installazioni:

```bash
python3 Scripts/mock_searxng.py 8899
```

e poi metti `http://127.0.0.1:8899` come indirizzo del motore. Restituisce
risultati fissi: serve a verificare che la catena funzioni, non a cercare davvero.

### Perché una chiave e non lo scraping

Le ricerche "senza chiave" fatte leggendo i risultati dei motori sono state
provate tutte e non reggono: DuckDuckGo risponde con un captcha su ogni via
(pagina HTML, endpoint `lite`, token `vqd`), Mojeek pure, e le istanze pubbliche
di SearXNG hanno il formato JSON disattivato o rispondono 429. Le librerie che
sembrano funzionare — `ddgs` e simili — fanno esattamente questo, e funzionano
solo finché il motore non se ne accorge.

### Quanto costa aspettare

Con un modello locale il ciclo è **due ragionamenti invece di uno**, più la
ricerca. Con un modello da 26 GB possono volerci decine di secondi: la tendina
mostra la domanda cercata e i secondi che passano proprio per questo. Con un
modello cloud la differenza si sente molto meno.

Il modello locale deve supportare i tool call. Ollama lo dichiara per ogni
modello: `ollama show <modello>` elenca le capacità, e `tools` deve comparire.

## Le tre modalità

| Modalità | Come funziona |
|---|---|
| **Ripremi per inviare** | Premi la scorciatoia, parla, ripremi per fermarti e inviare |
| **Tieni premuto** | Tieni premuta la scorciatoia mentre parli, rilascia per inviare |
| **Parla e basta** | Premi e parla: quando taci per un momento, Hana invia da sola |

La soglia di silenzio e la sensibilità del rilevamento si regolano nella scheda
**Scorciatoia**. Hana aspetta di aver sentito almeno mezzo secondo di parlato
prima di contare una pausa: così una riflessione non fa partire la richiesta a metà.

## Cosa si vede

```
        ┌──────────────────────────────────────────┐
        │  barra dei menu                          │
        │   ┌──────────┐                           │
        │ ◀ │  NOTCH   │ ▶   le due ali            │
        │   └──────────┘                           │
        ├──────────────────────────────────────────┤
        │   ┌──────────────────────────────┐       │
        │   │  tendina                     │       │
        │   └──────────────────────────────┘       │
        └──────────────────────────────────────────┘
```

- **Ala sinistra**: la waveform discreta che si muove con la tua voce.
- **Ala destra**: l'anello che gira mentre il modello pensa, i puntini mentre scrive.
- **Tendina**: usa una superficie grafite con materiale macOS, si stringe sulle risposte brevi e si espande per leggere quelle lunghe.
- **Aprendola**: la tendina diventa un pannello di lettura più ampio, mantenendo il notch discreto. Chi preferisce l'effetto continuo può attivare «Unisci la tendina al notch» nelle impostazioni Aspetto.

Le ali non ricevono mai un click: quelli continuano ad arrivare alla barra dei
menu. Solo la tendina, che sta sotto, è interattiva.

## Scorciatoie dentro la tendina

| Tasto | Effetto |
|---|---|
| `Esc` | Riduce la tendina, o la scarta (funziona quando la tendina ha il fuoco) |
| Click fuori | Scarta la tendina, quando la risposta è completa |
| Click sopra | Apre la tendina |
| Click sull'icona nella barra dei menu | Apre il menu di Hana |
| Click destro sull'icona | Menu: nuova richiesta, storico, impostazioni |
| `⌘V` / `⌘C` / `⌘A` | Nei campi delle impostazioni, come in qualunque app |

Le scorciatoie di modifica funzionano perché Hana installa un menu principale
anche se, essendo un'app agente, non lo mostra: su macOS ⌘V non è gestito dai
campi di testo ma è una voce del menu Modifica, e senza quel menu l'evento non
ha nessuno a cui essere consegnato.

## Dove stanno i tuoi dati

```
~/Library/Application Support/Hana/history.json
```

Un file JSON che puoi aprire, esportare, importare e cancellare. Le preferenze
stanno in `UserDefaults`, le chiavi API nel Portachiavi.

## Diagnostica

```bash
log stream --style compact --predicate 'subsystem BEGINSWITH "com.hana.Hana"'
```

Hana include alcune sonde da riga di comando, utili per verificare che tutto
funzioni senza dover guardare lo schermo:

```bash
# Geometria dell'overlay, fasi e pannelli (con un file audio percorre tutto)
.build/debug/Hana --probe-overlay

# Trascrizione su un file audio (senza microfono, senza permessi)
say -o /tmp/prova.aiff "Riassumi in tre punti cosa devo fare domani"
.build/debug/Hana --probe-transcription /tmp/prova.aiff

# Tutta la catena: ascolto, trascrizione, modello, tendina
.build/debug/Hana --probe-session /tmp/prova.aiff

# La stessa cosa, contro un server finto invece che un provider vero
python3 Scripts/mock_openai.py 8787 &
.build/debug/Hana --probe-session /tmp/prova.aiff http://127.0.0.1:8787/v1

# Con la ricerca attiva: file audio, provider, motore di ricerca, modello
python3 Scripts/mock_searxng.py 8899 &
.build/debug/Hana --probe-session /tmp/prova.aiff \
    http://localhost:11434/v1 http://127.0.0.1:8899 gemma4:26b

# Solo la conversazione: verifica, elenco modelli, streaming, errori
.build/debug/Hana --probe-llm http://127.0.0.1:8787/v1 modello-di-prova

# Il Portachiavi, per verificare che le chiavi si salvino davvero
.build/debug/Hana --probe-keychain

# L'ascolto dal microfono vero, con i livelli e la trascrizione
.build/debug/Hana --probe-mic 5

# Le viste disegnate in PNG, per giudicarle senza guardare lo schermo
.build/debug/Hana --render-ui /tmp/hana-ui
```

Le sonde usano preferenze separate: provarle non tocca la configurazione vera.

`--render-ui` disegna le viste vere — non copie — con un microfono, un
trascrittore e un modello finti. Serve a giudicare spaziature, contrasto e
allineamenti in un ambiente senza permesso di registrazione schermo. Ha un
limite che vale la pena conoscere: `ImageRenderer` non sa disegnare `List`,
`ScrollView` e `TextField`, quindi delle impostazioni si vedono i singoli
mattoncini, non le pagine intere.

## Com'è fatta

```
Sources/Hana/
├── App/            ciclo di vita, ambiente, barra dei menu
├── Session/        la macchina a stati: ascolto → trascrizione → risposta
├── HotKey/         scorciatoia globale con Carbon (nessun permesso)
├── Audio/          AVAudioEngine, livello, rilevamento del silenzio
├── Transcription/  SpeechAnalyzer e i modelli locali
├── LLM/            client OpenAI-compatibile, SSE, modello di Apple
├── Settings/       preferenze, Portachiavi, avvio al login
├── History/        lo storico su disco
├── Notch/          geometria del notch, i due pannelli, il controller
└── UI/             Theme, Notch, Markdown, Settings, Onboarding
```

Il principio è che tutta la logica sta in `SessionCoordinator` e nei servizi,
mentre le viste leggono soltanto. Così la macchina a stati si può provare senza
interfaccia, e non ci sono due punti che decidono la stessa cosa.

Due scelte che vale la pena conoscere:

- **I pannelli del notch sono due, non uno.** Quello in alto copre la barra dei
  menu ed è sempre trasparente ai click; quello sotto è la tendina e riceve i
  click. Con una finestra sola, il nero della capsula mangerebbe i click
  destinati alla barra dei menu.
- **La trascrizione non usa `analyzeSequence` per finalizzare.** L'analisi
  finisce quando finisce l'audio: chiamare la finalizzazione esplicita mentre
  l'audio è ancora in corso la lascia appesa per sempre.

## Limiti noti

- L'interfaccia è in italiano.
- Nessuna colorazione sintattica nei blocchi di codice.
- La firma è ad-hoc: va bene per l'uso locale, non per distribuire l'app ad
  altri. Per quello servirebbero un certificato Developer ID, hardened runtime,
  notarizzazione e — a quel punto — gli entitlement per microfono e dettatura.
- `Esc` funziona quando la tendina ha il fuoco della tastiera. Un monitor
  globale dei tasti richiederebbe il permesso di Accessibilità, che Hana non
  chiede apposta.
- Il modello di Apple on-device non accetta un prompt di sistema lungo quanto
  quelli degli altri provider, e non ha una vera memoria della conversazione.

## Licenza

Uso personale.
