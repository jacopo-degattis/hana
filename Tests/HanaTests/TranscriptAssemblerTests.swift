import Foundation
import Testing
@testable import Hana

@Suite("Composizione della trascrizione")
struct TranscriptAssemblerTests {

    @Test("I pezzi definitivi si accodano")
    func finalizedChunksAppend() {
        var assembler = TranscriptAssembler()
        assembler.apply(.finalized("Ciao "))
        assembler.apply(.finalized("come stai"))
        #expect(assembler.text == "Ciao come stai")
        #expect(assembler.confirmedText == "Ciao come stai")
    }

    @Test("Il testo provvisorio viene sostituito, non accodato")
    func volatileReplaces() {
        var assembler = TranscriptAssembler()
        assembler.apply(.volatile("Cia"))
        assembler.apply(.volatile("Ciao"))
        assembler.apply(.volatile("Ciao come"))
        #expect(assembler.text == "Ciao come")
        #expect(assembler.confirmedText.isEmpty)
    }

    @Test("Un pezzo definitivo chiude l'ipotesi che lo precedeva")
    func finalizedClearsVolatile() {
        var assembler = TranscriptAssembler()
        assembler.apply(.volatile("Ciao come"))
        assembler.apply(.finalized("Ciao come stai?"))
        #expect(assembler.text == "Ciao come stai?")
        #expect(assembler.volatile.isEmpty)
    }

    @Test("La chiusura promuove il provvisorio a definitivo")
    func finishedPromotesVolatile() {
        var assembler = TranscriptAssembler()
        assembler.apply(.finalized("Buongiorno. "))
        assembler.apply(.volatile("Come va?"))
        assembler.apply(.finished)

        #expect(assembler.text == "Buongiorno. Come va?")
        #expect(assembler.confirmedText == "Buongiorno. Come va?")
        #expect(assembler.isFinished)
    }

    @Test("Gli spazi in eccesso vengono ridotti")
    func collapsesSpaces() {
        var assembler = TranscriptAssembler()
        assembler.apply(.finalized("Ciao "))
        assembler.apply(.finalized("  mondo"))
        #expect(assembler.text == "Ciao mondo")
    }

    @Test("Il testo viene ripulito agli estremi")
    func trimsEdges() {
        var assembler = TranscriptAssembler()
        assembler.apply(.finalized("  ciao  "))
        #expect(assembler.text == "ciao")
    }

    @Test("Il ripristino azzera tutto")
    func resetClears() {
        var assembler = TranscriptAssembler()
        assembler.apply(.finalized("ciao"))
        assembler.apply(.finished)
        assembler.reset()

        #expect(assembler.text.isEmpty)
        #expect(!assembler.isFinished)
    }

    @Test("Una trascrizione vuota resta vuota")
    func emptyStaysEmpty() {
        var assembler = TranscriptAssembler()
        assembler.apply(.finished)
        #expect(assembler.text.isEmpty)
        #expect(assembler.isFinished)
    }
}

@Suite("Rilevamento del silenzio")
struct SilenceDetectorTests {

    private func run(
        _ levels: [Float],
        step: TimeInterval = 0.05,
        timeout: TimeInterval = 1.5,
        sensitivity: Double = 0.5
    ) -> SilenceDetector {
        var detector = SilenceDetector(silenceTimeout: timeout, sensitivity: sensitivity)
        for level in levels {
            detector.ingest(level: level, duration: step)
        }
        return detector
    }

    @Test("Il solo rumore di fondo non chiude nulla")
    func backgroundNoiseDoesNotFinish() {
        let detector = run(Array(repeating: 0.02, count: 200))
        #expect(!detector.isFinished)
        #expect(!detector.didDetectSpeech)
    }

    @Test("Parlato continuo non chiude nulla")
    func continuousSpeechDoesNotFinish() {
        let detector = run(Array(repeating: 0.8, count: 200))
        #expect(!detector.isFinished)
        #expect(detector.didDetectSpeech)
    }

    @Test("Parlato e poi silenzio lungo chiude")
    func speechThenSilenceFinishes() {
        // Due secondi di parlato, poi tre secondi di silenzio.
        let levels = Array(repeating: Float(0.8), count: 40) + Array(repeating: Float(0.0), count: 60)
        let detector = run(levels)
        #expect(detector.isFinished)
    }

    @Test("Una pausa breve non chiude")
    func shortPauseDoesNotFinish() {
        // Mezzo secondo di pausa, sotto la soglia di 1,5 secondi.
        let levels = Array(repeating: Float(0.8), count: 40) + Array(repeating: Float(0.0), count: 10)
        let detector = run(levels)
        #expect(!detector.isFinished)
    }

    @Test("Il silenzio prima di aver parlato non conta")
    func silenceBeforeSpeechDoesNotCount() {
        let levels = Array(repeating: Float(0.0), count: 100) + Array(repeating: Float(0.8), count: 10)
        let detector = run(levels)
        #expect(!detector.isFinished)
        #expect(detector.didDetectSpeech)
    }

    @Test("Un parlato troppo breve non arma il rilevatore")
    func tooShortSpeechDoesNotArm() {
        // Un decimo di secondo: sotto la durata minima di parlato.
        let levels = Array(repeating: Float(0.8), count: 2) + Array(repeating: Float(0.0), count: 100)
        let detector = run(levels)
        #expect(!detector.isFinished)
    }

    @Test("Piu' sensibilita' significa soglia piu' bassa")
    func sensitivityLowersThreshold() {
        let quiet = Array(repeating: Float(0.06), count: 60)

        var strict = SilenceDetector(sensitivity: 0.0)
        var sensitive = SilenceDetector(sensitivity: 1.0)
        for level in quiet {
            strict.ingest(level: level, duration: 0.05)
            sensitive.ingest(level: level, duration: 0.05)
        }

        #expect(!strict.didDetectSpeech)
        #expect(sensitive.didDetectSpeech)
    }

    @Test("L'avanzamento cresce mentre il silenzio dura")
    func progressGrows() {
        var detector = SilenceDetector(silenceTimeout: 1.0)
        for _ in 0..<20 { detector.ingest(level: 0.8, duration: 0.05) }
        #expect(detector.progress == 0)

        for _ in 0..<10 { detector.ingest(level: 0.0, duration: 0.05) }
        #expect(detector.progress > 0.4 && detector.progress < 0.6)
    }

    @Test("Dopo la chiusura non succede piu' nulla")
    func staysFinished() {
        var detector = SilenceDetector(silenceTimeout: 0.2)
        for _ in 0..<20 { detector.ingest(level: 0.8, duration: 0.05) }
        for _ in 0..<10 { detector.ingest(level: 0.0, duration: 0.05) }
        #expect(detector.isFinished)

        let progress = detector.progress
        detector.ingest(level: 0.8, duration: 0.05)
        #expect(detector.isFinished)
        #expect(detector.progress == progress)
    }
}
