import AppKit
import Testing
@testable import Hana

@Suite("Menu principale")
@MainActor
struct MainMenuTests {

    private func menu() -> NSMenu {
        MainMenu.build(settingsAction: #selector(NSApplication.terminate(_:)))
    }

    private func item(in menu: NSMenu, action: Selector) -> NSMenuItem? {
        for entry in menu.items {
            if let submenu = entry.submenu, let found = item(in: submenu, action: action) {
                return found
            }
            if entry.action == action { return entry }
        }
        return nil
    }

    /// Il test che conta davvero.
    ///
    /// Hana e' un'app agente e non mostra la barra dei menu, ma senza un menu
    /// principale le scorciatoie di modifica non hanno nessuno che le dispatchi:
    /// ⌘V in un campo di testo non farebbe nulla, ed e' esattamente quello che
    /// succedeva incollando una chiave API.
    @Test("Il menu Modifica esiste e ha le scorciatoie di modifica")
    func editMenuHasStandardShortcuts() throws {
        let mainMenu = menu()

        let edit = try #require(mainMenu.items.compactMap(\.submenu).first { $0.title == "Modifica" })

        let expected: [(Selector, String)] = [
            (#selector(NSText.cut(_:)), "x"),
            (#selector(NSText.copy(_:)), "c"),
            (#selector(NSText.paste(_:)), "v"),
            (#selector(NSText.selectAll(_:)), "a"),
        ]

        for (action, key) in expected {
            let entry = try #require(
                item(in: edit, action: action),
                "manca la voce per \(action)"
            )
            #expect(entry.keyEquivalent == key)
            #expect(entry.keyEquivalentModifierMask.contains(.command))
            // Il bersaglio resta vuoto: il comando deve andare al primo
            // risponditore, cioe' al campo di testo che ha il fuoco.
            #expect(entry.target == nil)
        }
    }

    @Test("Annulla e ripeti sono raggiungibili")
    func undoRedoArePresent() {
        let edit = menu().items.compactMap(\.submenu).first { $0.title == "Modifica" }
        #expect(edit?.items.contains { $0.action == Selector(("undo:")) } == true)
        #expect(edit?.items.contains { $0.action == Selector(("redo:")) } == true)
    }

    @Test("Ci sono i comandi per chiudere e ridurre la finestra")
    func windowMenuHasCloseAndMinimize() {
        let window = menu().items.compactMap(\.submenu).first { $0.title == "Finestra" }
        #expect(window?.items.contains { $0.action == #selector(NSWindow.performClose(_:)) } == true)
        #expect(window?.items.contains { $0.action == #selector(NSWindow.performMiniaturize(_:)) } == true)
    }

    @Test("⌘Q chiude Hana e ⌘H la nasconde")
    func applicationMenuItems() {
        let app = menu().items.compactMap(\.submenu).first { $0.title == "Hana" }
        #expect(app?.items.contains { $0.action == #selector(NSApplication.terminate(_:)) } == true)
        #expect(app?.items.contains { $0.action == #selector(NSApplication.hide(_:)) } == true)
    }

    @Test("La voce Incolla risponde a un evento ⌘V")
    func menuClaimsPasteShortcut() throws {
        let mainMenu = menu()
        let application = NSApplication.shared
        application.mainMenu = mainMenu
        defer { application.mainMenu = nil }

        let event = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: .command,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0,
            context: nil,
            characters: "v",
            charactersIgnoringModifiers: "v",
            isARepeat: false,
            keyCode: 9
        ), "non riesco a costruire un evento da tastiera in questo contesto")

        #expect(mainMenu.performKeyEquivalent(with: event) == true)
    }
}
