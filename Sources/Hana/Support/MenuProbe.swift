import AppKit

/// Verifica che le scorciatoie di modifica arrivino ai campi di testo.
///
/// Si avvia con `Hana --probe-menu`. Controlla i tre anelli della catena che
/// rende funzionante ⌘V in un campo di testo:
///
/// 1. il menu principale esiste e ha una voce «Incolla» con l'azione `paste:`
///    e la scorciatoia ⌘V;
/// 2. la barra dei menu riconosce l'evento ⌘V come proprio;
/// 3. un risponditore che implementa `paste:` viene raggiunto dal comando.
///
/// E' il punto in cui Hana falliva: senza il menu principale il primo anello non
/// esisteva, quindi l'evento non aveva nessuno a cui essere consegnato e
/// incollare non faceva nulla.
///
/// L'ultimo passaggio — la barra dei menu che sceglie la finestra attiva — non
/// si puo' verificare da qui: richiede che l'app sia in primo piano, e un
/// processo lanciato da terminale non puo' diventarlo.
@MainActor
enum MenuProbe {

    static var isRequested: Bool {
        CommandLine.arguments.contains("--probe-menu")
    }

    /// Un risponditore che registra se gli e' stato chiesto di incollare.
    /// Simula il campo di testo: se il comando arriva qui, arriva anche a uno vero.
    private final class PasteCatcher: NSResponder {
        var askedToPaste = false
        var askedToCopy = false

        override var acceptsFirstResponder: Bool { true }

        @objc func paste(_ sender: Any?) { askedToPaste = true }
        @objc func copy(_ sender: Any?) { askedToCopy = true }
    }

    static func run() {
        print("── Sonda del menu ──────────────────────────────────────")

        guard let mainMenu = NSApp.mainMenu else {
            print("NESSUN menu principale: ⌘C e ⌘V non possono funzionare.")
            terminate()
            return
        }

        printMenu(mainMenu)

        // 1. La voce giusta, con l'azione e la scorciatoia giuste.
        let pasteItem = findItem(in: mainMenu, action: #selector(NSText.paste(_:)))
        let copyItem = findItem(in: mainMenu, action: #selector(NSText.copy(_:)))

        print()
        print("voce «Incolla» presente: \(pasteItem == nil ? "NO" : "sì")")
        print("  scorciatoia: \(pasteItem.map { describe($0) } ?? "—")")
        print("voce «Copia» presente: \(copyItem == nil ? "NO" : "sì")")

        // 2. La barra dei menu riconosce l'evento.
        let claimsPaste = sendKey("v", to: nil, frontWindow: nil)
        print()
        print("la barra dei menu riconosce ⌘V: \(claimsPaste ? "sì" : "NO")")

        // 3. Un risponditore che sa incollare viene raggiunto dal comando.
        //
        // Il bersaglio si passa esplicitamente: la ricerca automatica vorrebbe
        // una finestra key, e un processo lanciato da terminale non puo' averla.
        let catcher = PasteCatcher()
        let reachedPaste = NSApp.sendAction(#selector(NSText.paste(_:)), to: catcher, from: nil)
        let reachedCopy = NSApp.sendAction(#selector(NSText.copy(_:)), to: catcher, from: nil)

        print("il comando «incolla» raggiunge chi lo implementa: \(reachedPaste && catcher.askedToPaste ? "sì" : "NO")")
        print("il comando «copia» raggiunge chi lo implementa:   \(reachedCopy && catcher.askedToCopy ? "sì" : "NO")")

        let ok = pasteItem != nil && copyItem != nil && claimsPaste
            && reachedPaste && reachedCopy && catcher.askedToPaste && catcher.askedToCopy

        print()
        print(ok
            ? "Esito: la catena è completa. ⌘V arriva al campo di testo."
            : "Esito: QUALCOSA NON FUNZIONA — incollare non arriverebbe al campo.")
        print("────────────────────────────────────────────────────────")

        terminate()
    }

    // MARK: - Verifiche

    private static func findItem(in menu: NSMenu, action: Selector) -> NSMenuItem? {
        for item in menu.items {
            if let submenu = item.submenu, let found = findItem(in: submenu, action: action) {
                return found
            }
            if item.action == action { return item }
        }
        return nil
    }

    private static func describe(_ item: NSMenuItem) -> String {
        guard !item.keyEquivalent.isEmpty else { return "nessuna" }
        var symbols = ""
        if item.keyEquivalentModifierMask.contains(.control) { symbols += "⌃" }
        if item.keyEquivalentModifierMask.contains(.option) { symbols += "⌥" }
        if item.keyEquivalentModifierMask.contains(.shift) { symbols += "⇧" }
        if item.keyEquivalentModifierMask.contains(.command) { symbols += "⌘" }
        return symbols + item.keyEquivalent
    }

    private static func printMenu(_ menu: NSMenu) {
        print("voci del menu principale:")
        for item in menu.items {
            print("  • \(item.submenu?.title ?? item.title)")
            for entry in item.submenu?.items ?? [] where !entry.isSeparatorItem {
                let key = entry.keyEquivalent.isEmpty ? "" : "  [\(describe(entry))]"
                print("      \(entry.title)\(key)")
            }
        }
    }

    private static func sendKey(_ key: String, to target: Any?, frontWindow: NSWindow?) -> Bool {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: .command,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: frontWindow?.windowNumber ?? 0,
            context: nil,
            characters: key,
            charactersIgnoringModifiers: key,
            isARepeat: false,
            keyCode: 0
        ) else { return false }

        return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
    }

    private static func terminate() {
        // Un istante di respiro: l'uscita immediata dentro il ciclo di avvio
        // lascia l'icona nella barra dei menu appesa.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            NSApp.terminate(nil)
        }
    }
}
