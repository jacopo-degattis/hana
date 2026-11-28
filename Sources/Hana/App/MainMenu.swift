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

        menu.addItem(withTitle: "About Hana", action: nil, keyEquivalent: "")

        let settings = menu.addItem(
            withTitle: "Settings…",
            action: settingsAction,
            keyEquivalent: ","
        )
        settings.target = nil

        menu.addItem(.separator())

        menu.addItem(
            withTitle: "Hide Hana",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthers = menu.addItem(
            withTitle: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: "Show All",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )

        menu.addItem(.separator())

        menu.addItem(
            withTitle: "Quit Hana",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )

        item.submenu = menu
        return item
    }

    // MARK: - Modifica

    private static func editMenuItem() -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: "Edit")

        menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]

        menu.addItem(.separator())

        menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        item.submenu = menu
        return item
    }

    // MARK: - Finestra

    private static func windowMenuItem() -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: "Window")

        menu.addItem(
            withTitle: "Minimize",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        menu.addItem(
            withTitle: "Close",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )

        item.submenu = menu
        return item
    }
}
