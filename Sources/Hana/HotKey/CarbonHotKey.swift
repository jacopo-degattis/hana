import Carbon.HIToolbox
import Foundation

/// Registro dei gestori attivi, indicizzato dall'id della scorciatoia.
///
/// Carbon consegna gli eventi delle scorciatoie sul thread principale, quindi
/// leggerlo e scriverlo da `MainActor` e' sicuro: `nonisolated(unsafe)` serve
/// solo a convincere il compilatore, che dal callback C non puo' vederlo.
nonisolated(unsafe) private var hotKeyRegistry: [UInt32: CarbonHotKey] = [:]

/// Callback C installato una volta sola per tutti gli eventi di scorciatoia.
private nonisolated func hanaHotKeyEventHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }

    let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
    let delivered = MainActor.assumeIsolated { () -> Bool in
        guard let hotKey = hotKeyRegistry[hotKeyID.id] else { return false }
        hotKey.deliver(isPress ? .pressed : .released)
        return true
    }
    return delivered ? noErr : OSStatus(eventNotHandledErr)
}

/// Una singola scorciatoia globale registrata con Carbon.
///
/// Carbon e' la scelta giusta qui: a differenza di
/// `NSEvent.addGlobalMonitorForEvents` **non richiede il permesso Accessibilita'**
/// e consegna anche l'evento di rilascio, che serve alla modalita' "tieni premuto".
@MainActor
final class CarbonHotKey {

    enum Event: Sendable {
        case pressed
        case released
    }

    enum RegistrationError: LocalizedError {
        case alreadyTakenByAnotherApp
        case failed(OSStatus)

        var errorDescription: String? {
            switch self {
            case .alreadyTakenByAnotherApp:
                "Questa scorciatoia e' gia' usata da un'altra applicazione."
            case .failed(let status):
                "Non riesco a registrare la scorciatoia (codice \(status))."
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .alreadyTakenByAnotherApp:
                "Scegline un'altra: quasi tutte le combinazioni con ⌃ e ⌥ sono libere."
            case .failed:
                "Prova con una combinazione diversa."
            }
        }
    }

    private static var nextID: UInt32 = 1
    private static var sharedHandler: EventHandlerRef?

    private let id: UInt32
    /// `nonisolated(unsafe)` perche' il `deinit` deve poterlo liberare: la
    /// scorciatoia vive sempre sul thread principale, quindi l'accesso e' sicuro.
    nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    private let onEvent: (Event) -> Void

    /// Registra la scorciatoia. Lancia se la combinazione e' gia' occupata.
    init(combo: KeyCombo, onEvent: @escaping (Event) -> Void) throws {
        self.onEvent = onEvent

        let id = Self.nextID
        Self.nextID += 1
        self.id = id

        try Self.installSharedHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: OSType(0x48414E41), id: id) // 'HANA'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers.rawValue,
            hotKeyID,
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive),
            &ref
        )

        guard status == noErr, let ref else {
            if status == OSStatus(eventHotKeyExistsErr) {
                throw RegistrationError.alreadyTakenByAnotherApp
            }
            throw RegistrationError.failed(status)
        }

        self.hotKeyRef = ref
        hotKeyRegistry[id] = self
        Log.hotkey.debug("Scorciatoia registrata: \(combo.displayString, privacy: .public)")
    }

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        hotKeyRegistry[id] = nil
    }

    fileprivate func deliver(_ event: Event) {
        onEvent(event)
    }

    private static func installSharedHandlerIfNeeded() throws {
        guard sharedHandler == nil else { return }

        var specs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]

        var handler: EventHandlerRef?
        let status = specs.withUnsafeMutableBufferPointer { buffer in
            InstallEventHandler(
                GetApplicationEventTarget(),
                hanaHotKeyEventHandler,
                buffer.count,
                buffer.baseAddress,
                nil,
                &handler
            )
        }

        guard status == noErr else { throw RegistrationError.failed(status) }
        sharedHandler = handler
    }
}
