import Testing
@testable import Hana

@Suite("Scorciatoie")
struct KeyComboTests {

    @Test("La scorciatoia predefinita e' Control+Option+Spazio")
    func defaultCombo() {
        #expect(KeyCombo.default.keyCode == 0x31)
        #expect(KeyCombo.default.modifiers == [.control, .option])
    }

    @Test("I simboli dei modificatori seguono l'ordine di macOS")
    func modifierSymbols() {
        let combo = KeyCombo(keyCode: 0x31, modifiers: [.command, .shift, .control, .option])
        #expect(combo.modifiers.displaySymbol == "⌃⌥⇧⌘")
    }

    @Test("Un tasto nudo non e' una scorciatoia valida")
    func bareKeyIsInvalid() {
        let bare = KeyCombo(keyCode: 0x00, modifiers: [])
        #expect(!bare.isValid)
    }

    @Test("Un tasto funzione da solo e' valido")
    func functionKeyAloneIsValid() {
        let f5 = KeyCombo(keyCode: 0x60, modifiers: [])
        #expect(f5.isValid)
    }

    @Test("⌘Spazio e' riservato al sistema")
    func spotlightIsReserved() {
        let spotlight = KeyCombo(keyCode: 0x31, modifiers: [.command])
        #expect(spotlight.isReservedBySystem)
    }

    @Test("⌃⌥Spazio non e' riservato al sistema")
    func defaultIsNotReserved() {
        #expect(!KeyCombo.default.isReservedBySystem)
    }

    @Test("Il nome dei tasti speciali e' leggibile")
    func specialKeyNames() {
        #expect(KeyCodeTranslator.name(for: 0x31) == "Spazio")
        #expect(KeyCodeTranslator.name(for: 0x35) == "⎋")
        #expect(KeyCodeTranslator.longName(for: 0x24) == "Invio")
    }
}
