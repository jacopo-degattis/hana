import AppKit

/// Il menu principale di Hana.
///
/// Hana e' un'app agente: non ha una barra dei menu da mostrare. Eppure il menu
/// principale **deve esistere lo stesso**, perche' su macOS le scorciatoie di
/// modifica — ⌘C, ⌘V, ⌘X, ⌘A, ⌘Z — non sono gestite dai campi di testo: sono
/// voci del menu Modifica, e senza quel menu l'evento da tastiera non ha nessuno
/// a cui essere consegnato. E' il motivo per cui, senza questo file, incollare
/// una chiave API non faceva nulla.
@MainActor
enum MainMenu {

    static func build(settingsAction: Selector) -> NSMenu {
        let mainMenu = NSMenu()

        mainMenu.addItem(applicationMenuItem(settingsAction: settingsAction))
        mainMenu.addItem(editMenuItem())
        mainMenu.addItem(windowMenuItem())

        return mainMenu
    }

    // MARK: - Applicazione

    private static func applicationMenuItem(settingsAction: Selector) -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: "Hana")

        menu.addItem(withTitle: "Informazioni su Hana", action: nil, keyEquivalent: "")

        let settings = menu.addItem(
            withTitle: "Impostazioni…",
            action: settingsAction,
            keyEquivalent: ","
        )
        settings.target = nil

        menu.addItem(.separator())

        menu.addItem(
            withTitle: "Nascondi Hana",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthers = menu.addItem(
            withTitle: "Nascondi gli altri",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: "Mostra tutto",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )

        menu.addItem(.separator())

        menu.addItem(
            withTitle: "Esci da Hana",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )

        item.submenu = menu
        return item
    }

    // MARK: - Modifica

    private static func editMenuItem() -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: "Modifica")

        menu.addItem(withTitle: "Annulla", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = menu.addItem(withTitle: "Ripeti", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]

        menu.addItem(.separator())

        menu.addItem(withTitle: "Taglia", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copia", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Incolla", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Seleziona tutto", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        item.submenu = menu
        return item
    }

    // MARK: - Finestra

    private static func windowMenuItem() -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: "Finestra")

        menu.addItem(
            withTitle: "Riduci a icona",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        menu.addItem(
            withTitle: "Chiudi",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )

        item.submenu = menu
        return item
    }
}
