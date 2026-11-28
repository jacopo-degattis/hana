# Hana

A macOS voice assistant that lives in the menu bar and displays responses beneath the notch. Press a shortcut, speak, and read the streamed response in a compact panel. Expand it to read Markdown, copy code, and ask follow-up questions.

<p align="center">
  <img src="https://github.com/user-attachments/assets/978fa859-bb65-475a-a0b3-e31ccc498f3b" alt="Hana's expanded response panel" width="650" />
</p>

Speech is transcribed on your Mac. The text of your request is sent to the provider you choose.

## Requirements

- macOS 26 or later, with Apple's local SpeechAnalyzer dictation model
- Xcode 27 and its command-line tools
- A Mac with a notch for the full effect; other displays are supported

## Build and run

```bash
make app        # Build a release and assemble build/Hana.app
make run        # Rebuild, stop the previous instance, and launch
make logs       # Rebuild and follow the logs
make test       # Run the tests
make icon       # Regenerate the app icon
make install    # Install to /Applications and launch
make uninstall  # Remove the installed app, keeping its data
```

Hana is a Swift package; `Scripts/build_app.sh` assembles and signs the app bundle. You can open `Package.swift` in Xcode, but use `make app` to create the app bundle.

Hana normally runs as a menu bar app. It appears in the Dock and app switcher while a settings, history, or introduction window is open. Click its menu bar icon to open the menu. Enable **Open Hana at login** in General settings to start it automatically. For everyday use, install it in `/Applications`; a login item registered from a build points to that build's location.

## First launch

The introduction guides you through microphone and speech recognition permissions, provider setup, and testing your shortcut. If permission was denied, open **System Settings → Privacy & Security → Microphone** or **Speech Recognition**. Hana registers its global shortcut with macOS and does not require Accessibility permission.

Without a local signing certificate, the build script signs the app ad hoc and macOS may ask for permissions again after a rebuild. To create a stable local signing identity once, run:

```bash
make cert
```

The system may ask for your Keychain password while setting up trust. To reset permissions, run `make reset-perms`.

## Providers

Hana supports OpenAI-compatible chat endpoints and Apple's on-device model.

| Provider | Base URL | API key |
| --- | --- | --- |
| OpenRouter | `https://openrouter.ai/api/v1` | Yes |
| OpenCode Go | `https://opencode.ai/inference/go/openai/v1` | Yes |
| OpenAI | `https://api.openai.com/v1` | Yes |
| Groq | `https://api.groq.com/openai/v1` | Yes |
| DeepSeek | `https://api.deepseek.com/v1` | Yes |
| Mistral | `https://api.mistral.ai/v1` | Yes |
| Ollama | `http://localhost:11434/v1` | No |
| LM Studio | `http://localhost:8080/v1` | No |
| Apple on-device | — | No |
| Custom | Your endpoint | Optional |

Use **Test connection** in Provider settings to check your configuration. OpenCode Go requires a subscription and a Console API key; OpenCode describes Go as intended for coding agents, so general assistant requests may not be accepted. The Apple on-device provider requires Apple Intelligence to be enabled.

API keys are stored in macOS Keychain, not in preferences, logs, or exported history. Keys already read are cached in memory until Hana quits.

## Using Hana

The default shortcut is **Control–Option–Space**. Choose an activation mode in Shortcut settings:

| Mode | Behavior |
| --- | --- |
| Toggle | Press to start, then press again to stop and send. |
| Push to talk | Hold while speaking and release to send. |
| Voice activity | Press and speak; Hana sends after a pause. |

The compact panel stays visible until dismissed or expanded. Its width, expanded height, display behavior, and optional automatic dismissal can be adjusted in Appearance settings.

<p align="center">
  <img src="https://github.com/user-attachments/assets/ec2b9aaf-3a88-40a1-9949-19fff47cea0d" alt="Hana's compact notch panel" width="650" />
</p>

The left indicator reacts to your voice; the right indicator shows progress. Click the panel to expand it. Press **Escape** while the panel has keyboard focus to collapse or dismiss it. The menu bar icon opens commands for starting a request, showing the panel, history, settings, and quitting.

## Web search

Enable web search in Search settings and configure Brave, Tavily, or a SearXNG instance. The model decides when a search is needed; the query appears in the panel and sources are saved with the response. Local models must support tool calls and may take longer because the model runs again after the search. SearXNG must have JSON enabled in its `settings.yml`.

To test using a local mock search engine:

```bash
python3 Scripts/mock_searxng.py 8899
```

Then enter `http://127.0.0.1:8899` as the engine address.

## Data and diagnostics

History is stored in `~/Library/Application Support/Hana/history.json`. It can be exported, imported, or deleted from History settings. Preferences use `UserDefaults`.

```bash
log stream --style compact --predicate 'subsystem BEGINSWITH "com.hana.Hana"'

# Build a debug executable first with `make build`.
.build/debug/Hana --probe-overlay
.build/debug/Hana --probe-transcription /tmp/sample.aiff
.build/debug/Hana --probe-session /tmp/sample.aiff
.build/debug/Hana --probe-llm http://127.0.0.1:8787/v1 test-model
.build/debug/Hana --probe-keychain
.build/debug/Hana --probe-mic 5
.build/debug/Hana --render-ui /tmp/hana-ui
```

Probes use separate preferences. The UI render probe uses test doubles and has limited support for `List`, `ScrollView`, and `TextField`.

## Project structure

```text
Sources/Hana/
├── App/            Application lifecycle and menu bar
├── Session/        Session state and orchestration
├── HotKey/         Global shortcut registration
├── Audio/          Audio capture and silence detection
├── Transcription/  SpeechAnalyzer and local speech models
├── LLM/            OpenAI-compatible and Apple model clients
├── Settings/       Preferences, Keychain, and login item
├── History/        Conversation persistence
├── Notch/          Panel geometry and presentation
└── UI/             SwiftUI views and theme
```

The notch uses two panels: the upper one passes clicks through to the menu bar, while the lower response panel is interactive.

## Known limitations

- Code blocks do not have syntax highlighting.
- Local signing is intended for local use; distribution requires appropriate Developer ID signing and notarization.
- Escape works when the panel has keyboard focus.
- Apple's on-device model has tighter prompt limits and does not provide the same conversation memory as other providers.

## License

Personal use.
