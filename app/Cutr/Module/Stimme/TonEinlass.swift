@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
@preconcurrency import Speech
import Foundation

/// Wandelt Tonpuffer in das Format, das die Spracherkennung will. Nicht für mehrere Fäden gleichzeitig (der Einlass sperrt).
final class TonWandler: @unchecked Sendable {
    let ziel: AVAudioFormat
    private var wandler: AVAudioConverter?
    private var quellFormat: AVAudioFormat?

    init(ziel: AVAudioFormat) { self.ziel = ziel }

    func wandeln(_ quelle: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if quelle.format == ziel { return quelle }
        if quellFormat != quelle.format {
            wandler = AVAudioConverter(from: quelle.format, to: ziel)
            quellFormat = quelle.format
        }
        guard let wandler else { return nil }
        let verhaeltnis = ziel.sampleRate / quelle.format.sampleRate
        let platz = AVAudioFrameCount((Double(quelle.frameLength) * verhaeltnis).rounded(.up)) + 32
        guard let aus = AVAudioPCMBuffer(pcmFormat: ziel, frameCapacity: platz) else { return nil }
        var geliefert = false
        var fehler: NSError?
        let status = wandler.convert(to: aus, error: &fehler) { _, eingabeStatus in
            if geliefert {
                eingabeStatus.pointee = .noDataNow
                return nil
            }
            geliefert = true
            eingabeStatus.pointee = .haveData
            return quelle
        }
        if status == .error || fehler != nil { return nil }
        return aus
    }

    /// Ein `CMSampleBuffer` der Kamera (Ton) als PCM-Puffer; nil, wenn er sich nicht lesen lässt.
    static func pcm(aus puffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let beschreibung = CMSampleBufferGetFormatDescription(puffer) else { return nil }
        let format = AVAudioFormat(cmAudioFormatDescription: beschreibung)
        let anzahl = CMSampleBufferGetNumSamples(puffer)
        guard anzahl > 0, let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(anzahl)) else { return nil }
        pcm.frameLength = AVAudioFrameCount(anzahl)
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            puffer, at: 0, frameCount: Int32(anzahl), into: pcm.mutableAudioBufferList)
        return status == noErr ? pcm : nil
    }
}

/// Die Stelle, an der Ton in den Zuhörer läuft (Weg A: Ton der Aufnahme, Weg B: Ton des eigenen Mikrofons).
/// Darf von jedem Faden gerufen werden; solange nicht geöffnet, geht der Ton ins Leere.
final class TonEinlass: @unchecked Sendable {
    private let sperre = NSLock()
    private var fortsetzung: AsyncStream<AnalyzerInput>.Continuation?
    private var wandler: TonWandler?
    private var gezaehlt = 0
    private var ersterTon: Int?
    private var aufnahmeBeginn: Int?

    /// Wie viele Puffer angekommen sind (zum Anzeigen: kommt überhaupt Ton an?).
    var puffer: Int { sperre.withLock { gezaehlt } }

    /// G1 (A3, Messung): Uhr (ms), zu der nach dem Öffnen der erste Ton in die Erkennung lief.
    var ersterTonUhrMs: Int? { sperre.withLock { ersterTon } }

    /// Uhr (ms), zu der die Aufnahme begann (Kamera). Wörter zählen ab hier, auch wenn die Erkennung erst später dazukam.
    func aufnahmeBeganUm(_ ms: Int) {
        sperre.withLock { aufnahmeBeginn = ms }
    }

    /// Um so viel begann der Ton der Erkennung nach der Aufnahme (ms).
    var versatzMs: Int {
        sperre.withLock {
            guard let beginn = aufnahmeBeginn, let ton = ersterTon, ton > beginn else { return 0 }
            return ton - beginn
        }
    }

    func oeffnen(fortsetzung neu: AsyncStream<AnalyzerInput>.Continuation, zielFormat: AVAudioFormat) {
        sperre.withLock {
            fortsetzung = neu
            wandler = TonWandler(ziel: zielFormat)
            gezaehlt = 0
            ersterTon = nil
        }
    }

    func schliessen() {
        let offen: AsyncStream<AnalyzerInput>.Continuation? = sperre.withLock {
            let f = fortsetzung
            fortsetzung = nil
            wandler = nil
            return f
        }
        offen?.finish()
    }

    func einspeisen(_ quelle: CMSampleBuffer) {
        guard let pcm = TonWandler.pcm(aus: quelle) else { return }
        einspeisen(pcm)
    }

    func einspeisen(_ quelle: AVAudioPCMBuffer) {
        sperre.withLock {
            guard let fortsetzung, let wandler, let umgewandelt = wandler.wandeln(quelle) else { return }
            gezaehlt += 1
            if ersterTon == nil { ersterTon = GeraetWerte.uhrMs() }
            fortsetzung.yield(AnalyzerInput(buffer: umgewandelt))
        }
    }
}
