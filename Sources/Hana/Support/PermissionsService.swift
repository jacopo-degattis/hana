import AVFoundation
import AppKit
import Observation
import Speech

/// Lo stato dei due permessi che servono a Hana: microfono e dettatura.
///
/// La trascrizione usa `SpeechTranscriber`, che gira interamente sul Mac: il
/// permesso di dettatura serve al framework, non a mandare audio da nessuna parte.
@MainActor
@Observable
final class PermissionsService {

    enum Status: Equatable, Sendable {
        case notDetermined
        case granted
        case denied
        case restricted

        var isGranted: Bool { self == .granted }

        var label: String {
            switch self {
            case .notDetermined: "Da concedere"
            case .granted: "Concesso"
            case .denied: "Negato"
            case .restricted: "Non disponibile"
            }
        }
    }

    private(set) var microphone: Status = .notDetermined
    private(set) var speech: Status = .notDetermined

    init() {
        refresh()
    }

    /// `true` quando Hana puo' davvero ascoltare.
    var canListen: Bool { microphone.isGranted && speech.isGranted }

    func refresh() {
        microphone = Self.map(AVCaptureDevice.authorizationStatus(for: .audio))
        speech = Self.map(SFSpeechRecognizer.authorizationStatus())
    }

    // MARK: - Richieste

    /// Mostra il prompt del microfono se non e' ancora stato deciso.
    @discardableResult
    func requestMicrophone() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            refresh()
            return true
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            refresh()
            return granted
        default:
            refresh()
            return false
        }
    }

    /// Mostra il prompt della dettatura se non e' ancora stato deciso.
    @discardableResult
    func requestSpeech() async -> Bool {
        guard SFSpeechRecognizer.authorizationStatus() == .notDetermined else {
            refresh()
            return SFSpeechRecognizer.authorizationStatus() == .authorized
        }

        let status: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            // Il gestore viene chiamato da TCC su una coda di sistema, non sul
            // thread principale. Dichiararlo `@Sendable` lo rende non isolato:
            // senza, il controllo di isolamento fa chiudere l'app nel momento
            // esatto in cui l'utente concede il permesso.
            let handler: @Sendable (SFSpeechRecognizerAuthorizationStatus) -> Void = { status in
                continuation.resume(returning: status)
            }
            SFSpeechRecognizer.requestAuthorization(handler)
        }
        refresh()
        return status == .authorized
    }

    /// Chiede entrambi i permessi, uno dopo l'altro: due prompt insieme sarebbero
    /// confusi.
    @discardableResult
    func requestAll() async -> Bool {
        let mic = await requestMicrophone()
        let speech = await requestSpeech()
        return mic && speech
    }

    // MARK: - Pannelli di Sistema

    func openMicrophoneSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    func openSpeechSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
    }

    private func open(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Conversione

    private static func map(_ status: AVAuthorizationStatus) -> Status {
        switch status {
        case .authorized: .granted
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .notDetermined
        }
    }

    private static func map(_ status: SFSpeechRecognizerAuthorizationStatus) -> Status {
        switch status {
        case .authorized: .granted
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .notDetermined
        }
    }
}
