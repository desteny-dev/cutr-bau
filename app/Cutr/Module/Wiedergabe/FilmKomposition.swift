@preconcurrency import AVFoundation
import Foundation
import DrehKern

/// Legt die Stücke eines Films (Kern) hintereinander in eine Komposition. Spieler und „Film sichern“ nehmen dieselbe:
/// Was man ansieht, wird auch gesichert.
@MainActor
enum FilmKomposition {
    static func zeit(_ ms: Int) -> CMTime {
        CMTime(value: CMTimeValue(ms), timescale: 1000)
    }

    /// Wirft nie: Eine Datei, die sich nicht lesen lässt, bleibt als schwarzes Stück, so lang wie vorgesehen.
    static func bauen(film: Film, ordner: URL) async -> AVMutableComposition {
        let komposition = AVMutableComposition()
        let bildSpur = komposition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        let tonSpur = komposition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var drehung: CGAffineTransform?
        for stueck in film.stuecke {
            let an = zeit(stueck.filmVonMs)
            if let bild = stueck.bild, let spur = bildSpur {
                let transform = await einlegen(bild, art: .video, in: spur, an: an, ordner: ordner)
                if drehung == nil { drehung = transform }
            }
            if let ton = stueck.ton, let spur = tonSpur {
                _ = await einlegen(ton, art: .audio, in: spur, an: an, ordner: ordner)
            }
        }
        if let drehung { bildSpur?.preferredTransform = drehung }
        return komposition
    }

    /// Legt eine Stelle einer Datei an `an` in die Spur. Gibt bei Bild die Drehung der Datei zurück.
    private static func einlegen(
        _ stelle: DateiStelle, art: AVMediaType, in spur: AVMutableCompositionTrack, an: CMTime, ordner: URL
    ) async -> CGAffineTransform? {
        let asset = AVURLAsset(url: ordner.appendingPathComponent(stelle.dateiname))
        guard let quelle = try? await asset.loadTracks(withMediaType: art).first else { return nil }
        let bereich = CMTimeRange(start: zeit(stelle.vonMs), duration: zeit(stelle.dauerMs))
        guard (try? spur.insertTimeRange(bereich, of: quelle, at: an)) != nil else { return nil }
        guard art == .video else { return nil }
        return try? await quelle.load(.preferredTransform)
    }
}
