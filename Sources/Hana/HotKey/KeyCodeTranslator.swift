import Carbon.HIToolbox
import Foundation

/// Traduce i virtual key code in nomi leggibili, rispettando il layout di
/// tastiera attivo: su una tastiera italiana `0x21` e' `è`, su una americana `[`.
enum KeyCodeTranslator {

    // MARK: - Nomi

    /// Nome breve del tasto, per esempio `Spazio` o `F5`.
    nonisolated static func name(for keyCode: UInt32) -> String {
        if let special = specialNames[Int(keyCode)] { return special }
        if let translated = layoutAwareName(for: keyCode) { return translated.uppercased() }
        return "Tasto \(keyCode)"
    }

    /// Nome lungo, per le descrizioni nelle impostazioni.
    nonisolated static func longName(for keyCode: UInt32) -> String {
        if let special = longNames[Int(keyCode)] { return special }
        return name(for: keyCode)
    }

    /// `true` per `F1`...`F20` e per i tasti che non producono testo.
    nonisolated static func isFunctionKey(_ keyCode: UInt32) -> Bool {
        functionKeyCodes.contains(Int(keyCode)) || specialNames[Int(keyCode)] != nil
    }

    private nonisolated static let functionKeyCodes: Set<Int> = Set([
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ].map { Int($0) })

    private nonisolated static let specialNames: [Int: String] = [
        kVK_Space: "Spazio",
        kVK_Return: "↩",
        kVK_ANSI_KeypadEnter: "⌤",
        kVK_Tab: "⇥",
        kVK_Escape: "⎋",
        kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_UpArrow: "↑",
        kVK_DownArrow: "↓",
        kVK_Home: "↖",
        kVK_End: "↘",
        kVK_PageUp: "⇞",
        kVK_PageDown: "⇟",
        kVK_Help: "?⃝",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
        kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ].reduce(into: [Int: String]()) { $0[Int($1.key)] = $1.value }

    private nonisolated static let longNames: [Int: String] = [
        kVK_Space: "Spazio",
        kVK_Return: "Invio",
        kVK_Tab: "Tabulazione",
        kVK_Escape: "Esc",
        kVK_Delete: "Cancella",
        kVK_ForwardDelete: "Cancella avanti",
        kVK_LeftArrow: "Freccia sinistra",
        kVK_RightArrow: "Freccia destra",
        kVK_UpArrow: "Freccia su",
        kVK_DownArrow: "Freccia giù",
        kVK_Home: "Inizio",
        kVK_End: "Fine",
        kVK_PageUp: "Pagina su",
        kVK_PageDown: "Pagina giù",
    ].reduce(into: [Int: String]()) { $0[Int($1.key)] = $1.value }

    // MARK: - Nome dipendente dal layout

    /// Usa `UCKeyTranslate` sul layout attivo. Restituisce `nil` per i tasti che
    /// non producono un carattere stampabile.
    private nonisolated static func layoutAwareName(for keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }

        let layoutData = Unmanaged<CFData>.fromOpaque(layoutPointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)

        let status = layoutData.withUnsafeBytes { raw -> OSStatus in
            guard let keyboardLayout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else {
                return OSStatus(paramErr)
            }
            return UCKeyTranslate(
                keyboardLayout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                characters.count,
                &length,
                &characters
            )
        }

        guard status == noErr, length > 0 else { return nil }
        let string = String(utf16CodeUnits: characters, count: length)
        return string.isEmpty ? nil : string
    }

    // MARK: - Conflitti con il sistema

    /// Scorciatoie che macOS usa gia': registrarsele non funziona, meglio
    /// avvisare l'utente prima che ci sbatta contro.
    nonisolated static func isReservedBySystem(keyCode: UInt32, modifiers: HotKeyModifiers) -> Bool {
        let code = Int(keyCode)
        // ⌘Q, ⌘W, ⌘H, ⌘M, ⌘Tab, ⌘Spazio (Spotlight), ⌘⇧3/4/5 (schermate)
        if modifiers == [.command], Self.contains([kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_H, kVK_ANSI_M, kVK_Tab, kVK_Space], code) {
            return true
        }
        if modifiers == [.command, .shift], Self.contains([kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5], code) {
            return true
        }
        // ⌃↑/↓ e ⌃←/→ sono Mission Control e Spaces.
        if modifiers == [.control], Self.contains([kVK_UpArrow, kVK_DownArrow, kVK_LeftArrow, kVK_RightArrow], code) {
            return true
        }
        return false
    }

    private nonisolated static func contains(_ keyCodes: [Int], _ code: Int) -> Bool {
        keyCodes.contains(code)
    }
}
