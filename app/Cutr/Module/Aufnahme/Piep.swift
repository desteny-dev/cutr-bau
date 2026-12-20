import AVFoundation
import Foundation

/// Die Ton-Marke (Auftrag VG1): ein Piep, 1 kHz, 0,2 s. Er wird bei Start und Stopp über den Lautsprecher gespielt
/// und steht dadurch im Ton der Aufnahme; am PC sucht `pc/t1_auswerten.mjs` ihn dort.
enum PiepTon {
    static let frequenzHz = 1000.0
    static let dauerS = 0.2
    static let abtastrate = 48000
    /// Lautstärke des Tons, 0 bis 1.
    static let pegel = 0.5

    /// Der Piep als WAV-Datei im Arbeitsspeicher (16 Bit, mono).
    static func wav() -> Data {
        let anzahl = Int(Double(abtastrate) * dauerS)
        var werte = [Int16]()
        werte.reserveCapacity(anzahl)
        for i in 0..<anzahl {
            let t = Double(i) / Double(abtastrate)
            let probe = pegel * sin(2.0 * Double.pi * frequenzHz * t)
            werte.append(Int16((probe * 32767.0).rounded()))
        }
        let tonBytes = anzahl * 2
        var daten = Data()
        func text(_ s: String) { daten.append(contentsOf: Array(s.utf8)) }
        func zahl32(_ w: Int) { withUnsafeBytes(of: UInt32(w).littleEndian) { daten.append(contentsOf: $0) } }
        func zahl16(_ w: Int) { withUnsafeBytes(of: UInt16(w).littleEndian) { daten.append(contentsOf: $0) } }
        text("RIFF")
        zahl32(36 + tonBytes)
        text("WAVE")
        text("fmt ")
        zahl32(16)
        zahl16(1)
        zahl16(1)
        zahl32(abtastrate)
        zahl32(abtastrate * 2)
        zahl16(2)
        zahl16(16)
        text("data")
        zahl32(tonBytes)
        for w in werte {
            withUnsafeBytes(of: w.littleEndian) { daten.append(contentsOf: $0) }
        }
        return daten
    }
}

/// Spielt den Piep. `spielen()` darf von überall gerufen werden.
final class PiepSpieler: @unchecked Sendable {
    private let spieler: AVAudioPlayer?
    private let sperre = NSLock()

    init() {
        let neu = try? AVAudioPlayer(data: PiepTon.wav())
        neu?.volume = 1.0
        neu?.prepareToPlay()
        spieler = neu
    }

    var bereit: Bool { spieler != nil }

    func spielen() {
        sperre.withLock {
            spieler?.currentTime = 0
            spieler?.play()
        }
    }
}

/// Die gemeinsame Einstellung des Tons für Aufnahme, Piep und Zuhören (Auftrag VG1).
enum AudioSitzung {
    /// Aufnehmen und zugleich über den Lautsprecher spielen (der Piep soll im Ton der Aufnahme stehen).
    static func vorbereiten() throws {
        let sitzung = AVAudioSession.sharedInstance()
        try sitzung.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
        try sitzung.setActive(true)
    }

    /// G1 (A1): dasselbe abseits des Haupt-Fadens (die Ton-Sitzung kann eine Weile blockieren).
    static func vorbereitenAbseits() async throws {
        try await Task.detached(priority: .userInitiated) { try vorbereiten() }.value
    }

    /// Für die Wiedergabe: Ist nicht schon „Aufnehmen und Spielen“ eingestellt, auf „Wiedergabe“ stellen, damit der Ton auch bei
    /// stumm geschaltetem iPhone zu hören ist. Abseits des Haupt-Fadens (G1).
    static func wiedergabeVorbereiten() async {
        await Task.detached(priority: .userInitiated) {
            let sitzung = AVAudioSession.sharedInstance()
            if sitzung.category != .playAndRecord {
                try? sitzung.setCategory(.playback)
                try? sitzung.setActive(true)
            }
        }.value
    }
}
