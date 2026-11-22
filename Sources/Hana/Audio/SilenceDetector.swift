import Foundation

/// Capisce quando l'utente ha smesso di parlare.
///
/// Non e' un rilevatore di attivita' vocale vero e proprio: non guarda lo
/// spettro, guarda il livello. Per decidere "ha finito" basta questo, ed e' un
/// comportamento che si puo' provare con una sequenza di numeri invece che con
/// un microfono.
///
/// La regola e' volutamente prudente: prima bisogna aver parlato abbastanza a
/// lungo da convincere Hana che c'e' davvero una richiesta in corso, poi serve
/// un silenzio continuo. Altrimenti una pausa per pensare farebbe partire una
/// richiesta a meta'.
struct SilenceDetector {

    /// Quanto silenzio serve prima di dichiarare finita la richiesta.
    var silenceTimeout: TimeInterval
    /// Quanto bisogna aver parlato prima che il silenzio conti.
    var minimumSpeechDuration: TimeInterval
    /// Livello sotto il quale si e' in silenzio, da 0 a 1.
    var silenceThreshold: Float

    private var speechDuration: TimeInterval = 0
    private var silenceDuration: TimeInterval = 0
    private var hasSpoken = false

    init(
        silenceTimeout: TimeInterval = 1.5,
        minimumSpeechDuration: TimeInterval = 0.4,
        sensitivity: Double = 0.5
    ) {
        self.silenceTimeout = silenceTimeout
        self.minimumSpeechDuration = minimumSpeechDuration
        // Piu' sensibilita' significa soglia piu' bassa: basta meno volume.
        let clamped = min(max(sensitivity, 0), 1)
        self.silenceThreshold = Float(0.16 - clamped * 0.12)
    }

    /// `true` quando e' il momento di chiudere e inviare.
    private(set) var isFinished = false

    /// Avanza di un passo. `level` e' il livello normalizzato, `duration` la
    /// durata del blocco elaborato.
    mutating func ingest(level: Float, duration: TimeInterval) {
        guard !isFinished else { return }

        if level >= silenceThreshold {
            hasSpoken = true
            speechDuration += duration
            silenceDuration = 0
            return
        }

        guard hasSpoken, speechDuration >= minimumSpeechDuration else { return }

        silenceDuration += duration
        if silenceDuration >= silenceTimeout {
            isFinished = true
        }
    }

    /// Quanto manca, da 0 a 1, prima che scatti la chiusura. Serve a disegnare
    /// un conto alla rovescia discreto.
    var progress: Double {
        guard hasSpoken, speechDuration >= minimumSpeechDuration, silenceTimeout > 0 else { return 0 }
        return min(silenceDuration / silenceTimeout, 1)
    }

    /// `true` se e' stato rilevato del parlato: se alla fine e' falso, la
    /// richiesta e' vuota e non ha senso inviarla.
    var didDetectSpeech: Bool { hasSpoken }

    mutating func reset() {
        speechDuration = 0
        silenceDuration = 0
        hasSpoken = false
        isFinished = false
    }
}
