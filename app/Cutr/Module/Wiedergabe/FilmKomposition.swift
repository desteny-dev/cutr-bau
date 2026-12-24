@preconcurrency import AVFoundation
import CoreImage
import Foundation
import DrehKern

/// Was Spieler und „Film sichern“ abspielen: die Stücke hintereinander und, bei Schnitten „Über Schwarz“, die Blenden für Bild
/// und Ton. Beide nehmen denselben Aufbau: Was man ansieht, wird auch gesichert.
struct FilmAufbau {
    let komposition: AVMutableComposition
    /// Die Blenden des Bildes; nil = kein Schnitt „Über Schwarz“ (dann zeichnet AVFoundation die Spur unverändert).
    let bild: AVVideoComposition?
    /// Die Blenden des Tons; nil = kein Schnitt „Über Schwarz“.
    let ton: AVAudioMix?

    /// Ein neuer Eintrag für den Spieler, mit den Blenden.
    func eintrag() -> AVPlayerItem {
        let eintrag = AVPlayerItem(asset: komposition)
        eintrag.videoComposition = bild
        eintrag.audioMix = ton
        return eintrag
    }
}

/// Legt die Stücke eines Films (Kern) hintereinander in eine Komposition. Spieler und „Film sichern“ nehmen dieselbe:
/// Was man ansieht, wird auch gesichert. Wann und wie stark geblendet wird, rechnet der Kern (`Film.blenden`, `deckkraft`).
@MainActor
enum FilmKomposition {
    static func zeit(_ ms: Int) -> CMTime {
        CMTime(value: CMTimeValue(ms), timescale: 1000)
    }

    /// Wirft nie: Eine Datei, die sich nicht lesen lässt, bleibt als schwarzes Stück, so lang wie vorgesehen.
    static func bauen(film: Film, ordner: URL) async -> FilmAufbau {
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
        let blenden = film.blenden
        guard !blenden.isEmpty else { return FilmAufbau(komposition: komposition, bild: nil, ton: nil) }
        var ton: AVMutableAudioMix?
        if let tonSpur {
            let regler = AVMutableAudioMixInputParameters(track: tonSpur)
            for b in blenden {
                regler.setVolumeRamp(fromStartVolume: Float(b.vonWert), toEndVolume: Float(b.bisWert),
                                     timeRange: CMTimeRange(start: zeit(b.vonMs), duration: zeit(b.bisMs - b.vonMs)))
            }
            let mix = AVMutableAudioMix()
            mix.inputParameters = [regler]
            ton = mix
        }
        // Eine feste Kopie für den Bild-Bau (die Komposition selbst bleibt beim Spieler).
        var bild: AVVideoComposition?
        if let fest = komposition.copy() as? AVComposition { bild = await blendenBild(fest, film: film) }
        Protokoll.schreib("film", "Über Schwarz: \(film.ueberSchwarz.count) Schnitte, Bild \(bild != nil ? "ja" : "nein")")
        return FilmAufbau(komposition: komposition, bild: bild, ton: ton)
    }

    /// Das Bild mit Blenden: jedes Bild wird so dunkel, wie der Kern an dieser Stelle sagt. AVFoundation ruft den Block auf
    /// einem eigenen Faden; darum steht er außerhalb des Haupt-Akteurs und ist `@Sendable`.
    private nonisolated static func blendenBild(_ asset: AVComposition, film: Film) async -> AVVideoComposition? {
        do {
            return try await AVMutableVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: { @Sendable anfrage in
                let quelle = anfrage.sourceImage
                let ms = Int((anfrage.compositionTime.seconds * 1000).rounded())
                let wert = film.deckkraft(beiMs: ms)
                guard wert < 1 else {
                    anfrage.finish(with: quelle, context: nil)
                    return
                }
                let w = CGFloat(max(0, wert))
                let dunkel = quelle.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: w, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: w, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: w, w: 0),
                ])
                anfrage.finish(with: dunkel.cropped(to: quelle.extent), context: nil)
            })
        } catch {
            Protokoll.schreib("film", "Blenden gingen nicht: \(error)")
            return nil
        }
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
