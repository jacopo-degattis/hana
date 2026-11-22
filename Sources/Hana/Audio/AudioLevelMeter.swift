import AVFoundation
import Foundation
import Observation

/// Trasforma l'ampiezza dell'audio in altezze di barre.
///
/// E' logica pura: entra un valore di ampiezza, escono i livelli da disegnare.
/// Cosi' si puo' provare con sequenze inventate, senza microfono.
///
/// Due scelte che contano per come si sente l'animazione:
///
/// - l'ampiezza si converte in decibel, perche' l'orecchio e' logaritmico e con
///   l'ampiezza lineare la waveform sembrerebbe sempre piatta o sempre a fondo scala;
/// - il rumore di fondo si stima da solo, cosi' in una stanza silenziosa le barre
///   restano ferme invece di tremolare.
@MainActor
@Observable
final class AudioLevelMeter {

    static let barCount = 5

    /// Sotto questo livello, in decibel, la barra e' a zero.
    private static let floorDB: Float = -55
    /// Sopra questo livello la barra e' al massimo.
    private static let ceilingDB: Float = -8

    /// Il livello attuale, gia' normalizzato. Serve al rilevatore di silenzio.
    private(set) var current: Float = 0
    /// La storia recente, dalla piu' vecchia alla piu' nuova: sono le barre.
    private(set) var levels: [Float] = Array(repeating: 0, count: barCount)

    /// Il rumore di fondo stimato, in decibel. Si adegua lentamente verso il basso.
    private var noiseFloorDB: Float = -70

    /// Smorzamento: le barre salgono in fretta e scendono piano, come un vu-meter.
    private let attack: Float = 0.65
    private let release: Float = 0.22

    private var history: [Float] = Array(repeating: 0, count: barCount)

    /// Elabora un blocco di audio.
    func ingest(rms: Float) {
        let db = Self.decibels(fromRMS: rms)
        updateNoiseFloor(with: db)

        // Il rumore di fondo viene tolto: cosi' il silenzio e' davvero zero.
        let aboveFloor = max(db - (noiseFloorDB + 6), 0)
        let span = Self.ceilingDB - Self.floorDB
        let normalized = min(max(aboveFloor / span, 0), 1)

        let previous = history.last ?? 0
        let coefficient = normalized > previous ? attack : release
        let smoothed = previous + (normalized - previous) * coefficient

        current = smoothed

        history.removeFirst()
        history.append(smoothed)
        levels = history
    }

    func reset() {
        current = 0
        history = Array(repeating: 0, count: Self.barCount)
        levels = history
        noiseFloorDB = -70
    }

    /// `true` quando non arriva nulla di significativo: serve a distinguere "il
    /// microfono e' muto" da "l'utente sta pensando".
    var isEffectivelySilent: Bool { current < 0.04 }

    // MARK: - Rumore di fondo

    /// La stima scende in fretta verso i minimi e sale molto lentamente: cosi'
    /// una voce non alza la soglia, ma un ventilatore che parte si' .
    private func updateNoiseFloor(with db: Float) {
        if db < noiseFloorDB {
            noiseFloorDB += (db - noiseFloorDB) * 0.25
        } else {
            noiseFloorDB += (db - noiseFloorDB) * 0.0015
        }
        noiseFloorDB = min(max(noiseFloorDB, -80), -20)
    }

    static func decibels(fromRMS rms: Float) -> Float {
        let clamped = max(rms, 1e-7)
        return 20 * log10(clamped)
    }

    /// Il valore efficace di un blocco audio.
    ///
    /// Si guardano entrambi i formati possibili: il microfono consegna sempre
    /// `Float32`, ma l'audio convertito per il trascrittore puo' essere a 16 bit,
    /// e in quel caso `floatChannelData` e' vuoto.
    nonisolated static func rms(of buffer: AVAudioPCMBuffer) -> Float {
        guard buffer.frameLength > 0 else { return 0 }

        let frameCount = Int(buffer.frameLength)
        let channelCount = max(Int(buffer.format.channelCount), 1)

        if let channels = buffer.floatChannelData {
            var sum: Float = 0
            for channel in 0..<channelCount {
                let samples = channels[channel]
                for frame in 0..<frameCount {
                    let sample = samples[frame]
                    sum += sample * sample
                }
            }
            return (sum / Float(frameCount * channelCount)).squareRoot()
        }

        if let channels = buffer.int16ChannelData {
            var sum: Float = 0
            for channel in 0..<channelCount {
                let samples = channels[channel]
                for frame in 0..<frameCount {
                    let sample = Float(samples[frame]) / 32_768
                    sum += sample * sample
                }
            }
            return (sum / Float(frameCount * channelCount)).squareRoot()
        }

        return 0
    }
}
