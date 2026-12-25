@preconcurrency import AVFoundation
import Foundation
import DrehKern

/// Was Spieler und „Film sichern“ abspielen: die Stücke hintereinander, dazu die Übergänge und die Lautstärke je Stück. Beide nehmen denselben Aufbau: Was man ansieht, wird auch gesichert.
struct FilmAufbau {
    let komposition: AVMutableComposition
    /// Die Übergänge im Bild; nil = nur harte Schnitte (dann zeichnet AVFoundation die Spur unverändert).
    let bild: AVVideoComposition?
    /// Lautstärke je Stück und Übergänge im Ton; nil = überall voll oder kein Ton.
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
/// Was man ansieht, wird auch gesichert. Wann und wie stark geblendet wird, rechnet der Kern (`Film.blenden`, `blendSpur`, `tonRampen`).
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
        var bildSpur: AVMutableCompositionTrack?
        if hatBild, let spur = komposition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            if let drehung = einlegen(bildPlan, dateien: bildDateien, in: spur) { spur.preferredTransform = drehung }
            bildSpur = spur
        }
        var tonSpur: AVMutableCompositionTrack?
        if hatTon, let spur = komposition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            _ = einlegen(tonPlan, dateien: tonDateien, in: spur)
            tonSpur = spur
        }
        let zeilen = film.stueckZeilen(dateiMs: bildMs)
        var ton: AVMutableAudioMix?
        let rampen = film.tonRampen
        if let tonSpur, !rampen.isEmpty {
            let regler = AVMutableAudioMixInputParameters(track: tonSpur)
            for b in rampen {
                regler.setVolumeRamp(fromStartVolume: Float(b.vonWert), toEndVolume: Float(b.bisWert),
                                     timeRange: CMTimeRange(start: zeit(b.vonMs), duration: zeit(b.bisMs - b.vonMs)))
            }
            let mix = AVMutableAudioMix()
            mix.inputParameters = [regler]
            ton = mix
        }
        var bild: AVVideoComposition?
        if let bildSpur, !film.blenden.isEmpty {
            let untenPlan = film.blendSpur(dateiMs: bildMs)
            var unten: (spur: AVMutableCompositionTrack, plan: [SpurTeil])?
            if !untenPlan.isEmpty,
               let spur = komposition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
                _ = einlegen(untenPlan, dateien: bildDateien, in: spur)
                unten = (spur, untenPlan)
            }
            bild = uebergaenge(film: film, oben: (bildSpur, bildPlan), unten: unten, dateien: bildDateien)
            Protokoll.schreib("film", "Übergänge: \(film.uebergaenge.count), davon Über Schwarz \(film.ueberSchwarz.count), Bild "
                + (bild != nil ? "ja" : "nein"))
        }
        return FilmAufbau(komposition: komposition, bild: bild, ton: ton, hatBild: hatBild, stueckZeilen: zeilen)
    }

    /// Eine gelesene Datei: ihre Spur einer Art, deren Länge (ms, abgerundet: nie mehr, als da ist), Drehung, Größe und Bilder je
    /// Sekunde (Größe und Bilder nur beim Bild).
    /// Sie hält auch die Datei selbst fest: Eine Spur kennt ihre Datei nur schwach. Ohne diesen Halt ist die Datei beim Einlegen schon
    /// weg, jede Stelle bleibt leer und der ganze Film schwarz (so in Build 19).
    private struct Datei {
        let asset: AVURLAsset
        let spur: AVAssetTrack
        let ms: Int
        let drehung: CGAffineTransform?
        let groesse: CGSize
        let bilderJeSekunde: Float

        /// Das aufrechte Bild.
        var aufrecht: CGRect { CGRect(origin: .zero, size: groesse).applying(drehung ?? .identity) }

        /// Aufrecht, ganz zu sehen und in der Mitte eines Bildes der Größe `ziel`.
        func passend(in ziel: CGSize) -> CGAffineTransform {
            let da = aufrecht
            guard da.width > 0, da.height > 0 else { return drehung ?? .identity }
            let mass = min(ziel.width / da.width, ziel.height / da.height)
            return (drehung ?? .identity)
                .concatenating(CGAffineTransform(translationX: -da.minX, y: -da.minY))
                .concatenating(CGAffineTransform(scaleX: mass, y: mass))
                .concatenating(CGAffineTransform(translationX: (ziel.width - da.width * mass) / 2, y: (ziel.height - da.height * mass) / 2))
        }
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
            var groesse = CGSize.zero
            var bilder: Float = 0
            if art == .video {
                drehung = try? await spur.load(.preferredTransform)
                groesse = (try? await spur.load(.naturalSize)) ?? .zero
                bilder = (try? await spur.load(.nominalFrameRate)) ?? 0
            }
            aus[name] = Datei(asset: asset, spur: spur, ms: ms, drehung: drehung, groesse: groesse, bilderJeSekunde: bilder)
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
            if case .standbild(let quelle, _, _) = teil, let datei = dateien[quelle.dateiname],
               standbild(datei, nach: quelle, an: stelle, in: spur) {
                letzte = quelle
                continue
            }
            if nummer == plan.count - 1, spur.mediaType == .video, let letzte, let datei = dateien[letzte.dateiname],
               standbild(datei, nach: letzte, an: stelle, in: spur) {
                Protokoll.schreib("film", "Am Ende fehlt Bild: letztes Bild steht \(teil.dauerMs) ms")
                continue
            }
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
        return true
    }

    /// Das Bild mit Übergängen: oben der Film, der an jedem Übergang so durchsichtig wird, wie der Kern sagt; darunter bei einer
    /// Blende das andere Stück, bei „Über Schwarz“ nichts (der Grund ist schwarz). Mit eigener Bild-Anweisung gilt die Drehung der Spur
    /// nicht mehr: Jede Datei wird hier selbst aufgerichtet und eingepasst.
    private static func uebergaenge(film: Film, oben: (spur: AVMutableCompositionTrack, plan: [SpurTeil]),
                                    unten: (spur: AVMutableCompositionTrack, plan: [SpurTeil])?,
                                    dateien: [String: Datei]) -> AVVideoComposition? {
        func datei(_ teil: SpurTeil) -> Datei? {
            switch teil {
            case .datei(let quelle, _), .standbild(let quelle, _, _): return dateien[quelle.dateiname]
            case .leer: return nil
            }
        }
        guard let erste = oben.plan.lazy.compactMap({ datei($0) }).first else { return nil }
        let ziel = CGSize(width: abs(erste.aufrecht.width).rounded(), height: abs(erste.aufrecht.height).rounded())
        guard ziel.width > 0, ziel.height > 0 else { return nil }
        func ebene(_ lage: (spur: AVMutableCompositionTrack, plan: [SpurTeil])) -> AVMutableVideoCompositionLayerInstruction {
            let e = AVMutableVideoCompositionLayerInstruction(assetTrack: lage.spur)
            for teil in lage.plan {
                if let d = datei(teil) { e.setTransform(d.passend(in: ziel), at: zeit(teil.anMs)) }
            }
            return e
        }
        let filmEbene = ebene(oben)
        for b in film.blenden {
            filmEbene.setOpacityRamp(fromStartOpacity: Float(b.vonWert), toEndOpacity: Float(b.bisWert),
                                 timeRange: CMTimeRange(start: zeit(b.vonMs), duration: zeit(b.bisMs - b.vonMs)))
        }
        let anweisung = AVMutableVideoCompositionInstruction()
        anweisung.timeRange = CMTimeRange(start: .zero, duration: zeit(film.dauerMs))
        // Die erste Ebene liegt oben.
        anweisung.layerInstructions = [filmEbene] + (unten.map { [ebene($0)] } ?? [])
        let bild = AVMutableVideoComposition()
        bild.renderSize = ziel
        let rate = erste.bilderJeSekunde > 1 ? Int32(erste.bilderJeSekunde.rounded()) : 30
        bild.frameDuration = CMTime(value: 1, timescale: rate)
        bild.instructions = [anweisung]
        return bild
    }
}
