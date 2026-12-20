@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
import Foundation

// Auftrag DA16: Die App liefert nur Samples; gemessen und gerechnet wird im Kern (`PegelSammler`, `Pegel.stille`,
// `Einrasten`). Hier: Ton der Aufnahme beim Aufnehmen abgreifen (derselbe Ton wie für den Zuhörer, Weg A) und einen
// fertigen Film nachträglich messen. Gemessen wird mono mit 16 kHz (für die Lautstärke reicht das; die Schritte bleiben 10 ms).

/// Was beim Messen eines Films schiefgehen kann.
enum PegelFehler: Error, Hashable, Sendable {
    case nichtLesbar
}

/// Misst die Lautstärke einer laufenden Aufnahme aus den Tonpuffern der Kamera. Darf von jedem Faden gerufen werden.
final class PegelAbgriff: @unchecked Sendable {
    /// Abtastrate, mit der gemessen wird (Hz).
    static let abtastrate = 16_000.0

    private let sperre = NSLock()
    private var sammler = PegelSammler(abtastrate: PegelAbgriff.abtastrate)
    private var wandler: TonWandler?

    init() {
        wandler = Self.neuerWandler()
    }

    private static func neuerWandler() -> TonWandler? {
        guard let ziel = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: abtastrate, channels: 1,
                                       interleaved: false) else { return nil }
        return TonWandler(ziel: ziel)
    }

    /// Eine neue Aufnahme beginnt: alles Gemessene der vorigen fällt weg.
    func beginnen() {
        sperre.withLock {
            sammler = PegelSammler(abtastrate: Self.abtastrate)
            wandler = Self.neuerWandler()
        }
    }

    /// Ein Tonpuffer der Kamera.
    func einspeisen(_ puffer: CMSampleBuffer) {
        guard let pcm = TonWandler.pcm(aus: puffer) else { return }
        einspeisen(pcm)
    }

    /// Ein Tonpuffer (beliebiges Format; wird mono mit 16 kHz).
    func einspeisen(_ quelle: AVAudioPCMBuffer) {
        sperre.withLock {
            guard let wandler, let mono = wandler.wandeln(quelle), let kanaele = mono.floatChannelData else { return }
            let anzahl = Int(mono.frameLength)
            guard anzahl > 0 else { return }
            sammler.anhaengen(UnsafeBufferPointer(start: kanaele[0], count: anzahl))
        }
    }

    /// Die gemessene Lautstärke der Aufnahme bis jetzt (ein angefangener letzter Schritt zählt mit).
    func fertig() -> Pegel {
        sperre.withLock { sammler.fertig() }
    }

    /// Die Kamera hat nur einen Ton-Empfänger: dieser gibt jeden Puffer an alle weiter (z. B. Zuhörer und Pegel).
    static func verteilen(_ empfaenger: [@Sendable (CMSampleBuffer) -> Void]) -> @Sendable (CMSampleBuffer) -> Void {
        { puffer in
            for e in empfaenger { e(puffer) }
        }
    }

    // MARK: Nachträglich

    /// Misst den Ton eines fertigen Films (z. B. eine Aufnahme von vor DA16). Ein Film ohne Tonspur gibt einen leeren
    /// Pegel (dann gilt alles wie ohne Pegel).
    static func messen(datei: URL) async throws -> Pegel {
        let film = AVURLAsset(url: datei)
        guard let spur = try await film.loadTracks(withMediaType: .audio).first else { return Pegel(werte: []) }
        let leser = try AVAssetReader(asset: film)
        let einstellungen: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: abtastrate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let ausgabe = AVAssetReaderTrackOutput(track: spur, outputSettings: einstellungen)
        ausgabe.alwaysCopiesSampleData = false
        guard leser.canAdd(ausgabe) else { throw PegelFehler.nichtLesbar }
        leser.add(ausgabe)
        guard leser.startReading() else { throw PegelFehler.nichtLesbar }
        var sammler = PegelSammler(abtastrate: abtastrate)
        while let puffer = ausgabe.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(puffer) else { continue }
            let anzahl = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
            guard anzahl > 0 else { continue }
            var samples = [Float](repeating: 0, count: anzahl)
            let status = samples.withUnsafeMutableBytes { ziel -> OSStatus in
                guard let adresse = ziel.baseAddress else { return -1 }
                return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: ziel.count, destination: adresse)
            }
            guard status == noErr else { throw PegelFehler.nichtLesbar }
            sammler.anhaengen(samples)
        }
        if leser.status == .failed { throw PegelFehler.nichtLesbar }
        return sammler.fertig()
    }

    /// Misst einen Film der Ablage nachträglich und legt den Pegel neben die Aufnahme.
    static func messenUndAblegen(datei: URL, dreh: Kennung, ablage: AufnahmeAblage) async throws -> Pegel {
        let pegel = try await messen(datei: datei)
        try ablage.pegelSchreiben(pegel, dreh: dreh, clip: datei.lastPathComponent)
        return pegel
    }
}
