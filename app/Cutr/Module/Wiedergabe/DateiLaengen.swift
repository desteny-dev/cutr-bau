@preconcurrency import AVFoundation
import Foundation
import DrehKern

/// Auftrag AF: Wie lang die Dateien der Aufnahmen wirklich sind. Der Schnitt rechnet damit (Kern `SchnittLader.stand`), damit kein Stück
/// länger ist als seine Datei: Sonst wäre der gesicherte Film kürzer als angezeigt.
enum DateiLaengen {
    /// Eine fertige Datei ändert sich nicht: Je Datei (Pfad und Größe) wird nur einmal gemessen.
    private final class Gemerkt: @unchecked Sendable {
        private let sperre = NSLock()
        private var laengen: [String: Int] = [:]

        func lesen(_ schluessel: String) -> Int? { sperre.withLock { laengen[schluessel] } }
        func merken(_ schluessel: String, _ ms: Int) { sperre.withLock { laengen[schluessel] = ms } }
    }

    private static let gemerkt = Gemerkt()

    /// Je Dateiname die Länge des Bildes in ms; 0 = die Datei lässt sich nicht lesen oder hat kein Bild (steht im Protokoll).
    static func messen(_ dateien: [URL]) async -> [String: Int] {
        await withTaskGroup(of: (name: String, ms: Int).self) { gruppe in
            for datei in dateien {
                gruppe.addTask { (name: datei.lastPathComponent, ms: await messen(datei)) }
            }
            var aus: [String: Int] = [:]
            for await eine in gruppe { aus[eine.name] = eine.ms }
            return aus
        }
    }

    /// Die Länge des Bildes einer Datei in ms; 0 = nicht lesbar oder ohne Bild.
    static func messen(_ datei: URL) async -> Int {
        let groesse = (try? datei.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let schluessel = datei.path + "|" + String(groesse)
        if let ms = gemerkt.lesen(schluessel) { return ms }
        let asset = AVURLAsset(url: datei)
        do {
            guard let spur = try await asset.loadTracks(withMediaType: .video).first,
                  let ms = spurMs(try await spur.load(.timeRange)) else {
                Protokoll.schreib("film", "Datei ohne Bild: \(datei.lastPathComponent), \(groesse) Bytes")
                return 0
            }
            gemerkt.merken(schluessel, ms)
            return ms
        } catch {
            Protokoll.schreib("film", "Datei nicht lesbar: \(datei.lastPathComponent), \(groesse) Bytes: \(error)")
            return 0
        }
    }

    /// Das Ende einer Spur in ms, abgerundet: nie mehr, als da ist. nil = nichts darin.
    static func spurMs(_ bereich: CMTimeRange) -> Int? {
        let sekunden = bereich.end.seconds
        guard sekunden.isFinite, sekunden > 0 else { return nil }
        return Int((sekunden * 1000).rounded(.down))
    }
}
