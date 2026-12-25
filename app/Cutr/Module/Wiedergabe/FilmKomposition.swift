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
    /// Die Blenden des Tons; nil = kein Schnitt „Über Schwarz“ oder kein Ton.
    let ton: AVAudioMix?
    /// Auftrag SI: Mindestens ein Stück hat ein Bild aus einer Datei (sonst gibt es nichts zu sichern).
    let hatBild: Bool
    /// Auftrag SI: je Stück Datei, gewünschte Stelle und Länge der Datei (Kern `Film.stueckZeilen`), für das Protokoll.
    let stueckZeilen: [String]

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
/// Auftrag SI: Was in welche Spur kommt, rechnet der Kern (`Film.spurPlan`): Kein Stück verlangt mehr, als seine Datei hat, und
/// jede Lücke ist eine leere Stelle, so lang wie vorgesehen. Eine Spur ohne eine einzige Datei (Ton im Simulator) kommt gar
/// nicht erst in die Komposition: Eine leere Spur lässt den Bau mit „Operation Stopped“ scheitern.
@MainActor
enum FilmKomposition {
    static func zeit(_ ms: Int) -> CMTime {
        CMTime(value: CMTimeValue(ms), timescale: 1000)
    }

    /// Wirft nie: Eine Datei, die sich nicht lesen lässt, bleibt als schwarzes Stück, so lang wie vorgesehen.
    static func bauen(film: Film, ordner: URL) async -> FilmAufbau {
        let komposition = AVMutableComposition()
        // Erst lesen, was jede Datei hat (Spur und Länge je Art), dann rechnet der Kern, was wohin kommt.
        let bildDateien = await dateien(Set(film.stuecke.compactMap { $0.bild?.dateiname }), art: .video, ordner: ordner)
        let tonDateien = await dateien(Set(film.stuecke.compactMap { $0.ton?.dateiname }), art: .audio, ordner: ordner)
        let bildMs = bildDateien.mapValues(\.ms)
        let bildPlan = film.spurPlan(.bild, dateiMs: bildMs)
        let tonPlan = film.spurPlan(.ton, dateiMs: tonDateien.mapValues(\.ms))
        let hatBild = bildPlan.contains { $0.istDatei }
        let hatTon = tonPlan.contains { $0.istDatei }
        if hatBild, let spur = komposition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            if let drehung = einlegen(bildPlan, dateien: bildDateien, in: spur) { spur.preferredTransform = drehung }
        }
        var tonSpur: AVMutableCompositionTrack?
        if hatTon, let spur = komposition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            _ = einlegen(tonPlan, dateien: tonDateien, in: spur)
            tonSpur = spur
        }
        let zeilen = film.stueckZeilen(dateiMs: bildMs)
        let blenden = film.blenden
        guard !blenden.isEmpty else {
            return FilmAufbau(komposition: komposition, bild: nil, ton: nil, hatBild: hatBild, stueckZeilen: zeilen)
        }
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
        if hatBild, let fest = komposition.copy() as? AVComposition { bild = await blendenBild(fest, film: film) }
        Protokoll.schreib("film", "Über Schwarz: \(film.ueberSchwarz.count) Schnitte, Bild \(bild != nil ? "ja" : "nein")")
        return FilmAufbau(komposition: komposition, bild: bild, ton: ton, hatBild: hatBild, stueckZeilen: zeilen)
    }

    /// Eine gelesene Datei: ihre Spur einer Art, deren Länge (ms, abgerundet: nie mehr, als da ist) und die Drehung.
    /// Sie hält auch die Datei selbst fest: Eine Spur kennt ihre Datei nur schwach. Ohne diesen Halt ist die Datei beim Einlegen schon
    /// weg, jede Stelle bleibt leer und der ganze Film schwarz (so in Build 19).
    private struct Datei {
        let asset: AVURLAsset
        let spur: AVAssetTrack
        let ms: Int
        let drehung: CGAffineTransform?
    }

    /// Liest je Datei die Spur einer Art und ihre Länge. Eine Datei, die fehlt, nicht lesbar ist oder diese Art nicht hat, fehlt
    /// im Ergebnis (der Kern lässt die Stelle dann leer).
    private static func dateien(_ namen: Set<String>, art: AVMediaType, ordner: URL) async -> [String: Datei] {
        var aus: [String: Datei] = [:]
        for name in namen.sorted() {
            let asset = AVURLAsset(url: ordner.appendingPathComponent(name))
            guard let spur = try? await asset.loadTracks(withMediaType: art).first,
                  let bereich = try? await spur.load(.timeRange) else { continue }
            guard let ms = DateiLaengen.spurMs(bereich) else { continue }
            var drehung: CGAffineTransform?
            if art == .video { drehung = try? await spur.load(.preferredTransform) }
            aus[name] = Datei(asset: asset, spur: spur, ms: ms, drehung: drehung)
        }
        return aus
    }

    /// Legt den Plan des Kerns in die Spur, Teil für Teil hintereinander. Geht eine Stelle nicht hinein, bleibt sie leer (so lang
    /// wie vorgesehen), damit alles danach an seiner Stelle bleibt. Gibt die Drehung der ersten Datei mit Bild zurück.
    /// Auftrag AF: Eine leere Stelle ganz am Ende nimmt AVFoundation nicht an (der Film wäre kürzer als angezeigt). In der Bild-Spur
    /// steht dort das letzte Bild still, so lang wie vorgesehen.
    private static func einlegen(_ plan: [SpurTeil], dateien: [String: Datei], in spur: AVMutableCompositionTrack) -> CGAffineTransform? {
        var drehung: CGAffineTransform?
        var letzte: DateiStelle?
        for (nummer, teil) in plan.enumerated() {
            let stelle = CMTimeRange(start: zeit(teil.anMs), duration: zeit(teil.dauerMs))
            if case .datei(let quelle, let anMs) = teil, let datei = dateien[quelle.dateiname] {
                let bereich = CMTimeRange(start: zeit(quelle.vonMs), duration: zeit(quelle.dauerMs))
                if (try? spur.insertTimeRange(bereich, of: datei.spur, at: zeit(anMs))) != nil {
                    if drehung == nil { drehung = datei.drehung }
                    letzte = quelle
                    continue
                }
                Protokoll.schreib("film", "Stelle ging nicht in die Spur: \(quelle.dateiname) ab \(quelle.vonMs) ms, \(quelle.dauerMs) ms")
            }
            if nummer == plan.count - 1, spur.mediaType == .video, let letzte, let datei = dateien[letzte.dateiname],
               standbild(datei, nach: letzte, an: stelle, in: spur) { continue }
            spur.insertEmptyTimeRange(stelle)
        }
        return drehung
    }

    /// Das letzte Bild einer Stelle, gedehnt auf die Länge von `an`. false = ging nicht.
    private static func standbild(_ datei: Datei, nach letzte: DateiStelle, an: CMTimeRange, in spur: AVMutableCompositionTrack) -> Bool {
        let bildMs = min(40, letzte.dauerMs)
        let bereich = CMTimeRange(start: zeit(letzte.bisMs - bildMs), duration: zeit(bildMs))
        guard bildMs > 0, (try? spur.insertTimeRange(bereich, of: datei.spur, at: an.start)) != nil else { return false }
        spur.scaleTimeRange(CMTimeRange(start: an.start, duration: zeit(bildMs)), toDuration: an.duration)
        Protokoll.schreib("film", "Am Ende fehlt Bild: letztes Bild steht \(Int((an.duration.seconds * 1000).rounded())) ms")
        return true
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
}
