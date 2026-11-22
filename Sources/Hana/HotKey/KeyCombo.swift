import Carbon.HIToolbox
import Foundation

/// I modificatori di una scorciatoia.
///
/// I valori grezzi sono **esattamente** quelli che si passano a
/// `RegisterEventHotKey` (`controlKey`, `optionKey`, ...), quindi non serve
/// alcuna conversione quando si registra la scorciatoia.
nonisolated struct HotKeyModifiers: OptionSet, Codable, Hashable, Sendable {
    let rawValue: UInt32

    init(rawValue: UInt32) { self.rawValue = rawValue }

    static let command = HotKeyModifiers(rawValue: UInt32(cmdKey))
    static let shift = HotKeyModifiers(rawValue: UInt32(shiftKey))
    static let option = HotKeyModifiers(rawValue: UInt32(optionKey))
    static let control = HotKeyModifiers(rawValue: UInt32(controlKey))

    /// Ordine canonico in cui i modificatori vengono mostrati: ⌃⌥⇧⌘, come su macOS.
    static let displayOrder: [(HotKeyModifiers, String)] = [
        (.control, "⌃"),
        (.option, "⌥"),
        (.shift, "⇧"),
        (.command, "⌘"),
    ]

    var displaySymbol: String {
        Self.displayOrder
            .filter { contains($0.0) }
            .map(\.1)
            .joined()
    }

    var isEmpty: Bool { rawValue == 0 }
}

/// Una scorciatoia da tastiera globale.
nonisolated struct KeyCombo: Codable, Hashable, Sendable {
    /// Virtual key code in stile Carbon (`kVK_*`).
    var keyCode: UInt32
    var modifiers: HotKeyModifiers

    init(keyCode: UInt32, modifiers: HotKeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// `⌃⌥Spazio`, la scorciatoia predefinita.
    static let `default` = KeyCombo(keyCode: UInt32(kVK_Space), modifiers: [.control, .option])

    /// Una scorciatoia e' valida se ha almeno un modificatore, oppure se il tasto
    /// e' un tasto funzione: `F5` da solo va bene, `A` da solo no (renderebbe il
    /// Mac inutilizzabile).
    var isValid: Bool {
        if !modifiers.isEmpty { return true }
        return KeyCodeTranslator.isFunctionKey(keyCode)
    }

    /// Descrizione leggibile, per esempio `⌃⌥Spazio`.
    var displayString: String {
        modifiers.displaySymbol + KeyCodeTranslator.name(for: keyCode)
    }

    /// Le combinazioni che vale la pena rifiutare perche' sono gia' di sistema.
    var isReservedBySystem: Bool {
        KeyCodeTranslator.isReservedBySystem(keyCode: keyCode, modifiers: modifiers)
    }
}
