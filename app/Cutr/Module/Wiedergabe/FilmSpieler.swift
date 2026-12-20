@preconcurrency import AVFoundation
import Foundation
import Observation
import DrehKern

/// Auftrag E06: der Spieler der App. Legt die Stücke eines `Film` (Kern) hintereinander in eine Komposition und spielt sie als
/// EINEN Film ab, nahtlos. Welche Datei, welche Stelle, wo ein Stück beginnt: alles steht im Film. Der Spieler legt nur ab
/// und meldet die Stelle zurück; er entscheidet nichts.
/// Ein Stück ohne Datei bleibt als schwarzes Stück stehen, so lang wie vorgesehen (die Komposition lässt die Stelle leer).
/// Ohne Ordner (Bilder, Katalog) gibt es keinen Spieler: Der Zustand wird nur gezeigt (`still`).
@MainActor
@Observable
final class FilmSpieler {
    /// Der Film, der geladen ist.
    private(set) var film: Film
    /// Wo der Zeiger im Film steht (ms).
    private(set) var positionMs: Int
    private(set) var laeuft = false
    /// Der Film ist abgelegt und kann laufen.
    private(set) var bereit = false
    /// Der Film hat ein Bild, das der AVPlayer zeichnen kann (sonst zeigt die Ansicht die ruhige Fläche).
    private(set) var hatBild = false
    /// Der AVPlayer; nil bei einem Zustand ohne Spieler.
    let player: AVPlayer?

    private var beobachter: Any?

    /// Ein Spieler, der Dateien aus einem Ordner spielt.
    init() {
        film = .leer
        positionMs = 0
        player = AVPlayer()
        player?.actionAtItemEnd = .pause
        let takt = CMTime(value: 1, timescale: 20)
        beobachter = player?.addPeriodicTimeObserver(forInterval: takt, queue: .main) { [weak self] zeit in
            MainActor.assumeIsolated { self?.zeitMelden(zeit) }
        }
    }

    /// Nur ein Zustand zum Zeigen, ohne Spieler (Bilder und Katalog).
    init(still film: Film, positionMs: Int = 0, laeuft: Bool = false) {
        self.film = film
        self.positionMs = film.geklemmt(positionMs)
        self.laeuft = laeuft
        bereit = !film.istLeer
        player = nil
    }

    // MARK: Laden

    /// Legt den Film ab. Wirft nie: Eine Datei, die sich nicht lesen lässt, bleibt als schwarzes Stück.
    func laden(_ quelle: FilmQuelle) async {
        anhalten()
        film = quelle.film
        positionMs = 0
        bereit = false
        hatBild = false
        guard let player, let ordner = quelle.ordner else {
            // Ohne Ordner (Bilder, Katalog) gibt es nichts zu spielen; der Zustand wird nur gezeigt.
            bereit = !film.istLeer
            return
        }
        guard !film.istLeer else { return }
        let komposition = AVMutableComposition()
        let bildSpur = komposition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        let tonSpur = komposition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var drehung: CGAffineTransform?
        for stueck in film.stuecke {
            let an = Self.zeit(stueck.filmVonMs)
            if let bild = stueck.bild, let spur = bildSpur {
                let transform = await Self.einlegen(bild, art: .video, in: spur, an: an, ordner: ordner)
                if drehung == nil { drehung = transform }
            }
            if let ton = stueck.ton, let spur = tonSpur {
                _ = await Self.einlegen(ton, art: .audio, in: spur, an: an, ordner: ordner)
            }
        }
        if let drehung { bildSpur?.preferredTransform = drehung }
        player.replaceCurrentItem(with: AVPlayerItem(asset: komposition))
        hatBild = true
        bereit = true
    }

    private static func zeit(_ ms: Int) -> CMTime {
        CMTime(value: CMTimeValue(ms), timescale: 1000)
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

    // MARK: Bedienen

    func abspielen() {
        guard let player, bereit else { return }
        if positionMs >= film.dauerMs { springen(zuMs: 0) }
        // Mit der Aufnahme-Sitzung (Aufnehmen und Spielen) kommt der Ton schon über den Lautsprecher; sonst auf „Wiedergabe“ stellen,
        // damit er auch bei stumm geschaltetem iPhone zu hören ist. G1: die Ton-Sitzung abseits des Haupt-Fadens, dann spielen.
        laeuft = true
        Task { [weak self] in
            await AudioSitzung.wiedergabeVorbereiten()
            guard let self, self.laeuft else { return }
            player.play()
        }
    }

    func anhalten() {
        player?.pause()
        laeuft = false
    }

    func umschalten() {
        if laeuft { anhalten() } else { abspielen() }
    }

    /// Springt an eine Stelle im Film (der Kern klemmt sie).
    func springen(zuMs ms: Int) {
        let stelle = film.geklemmt(ms)
        positionMs = stelle
        player?.seek(to: Self.zeit(stelle), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func zumNaechstenSchnitt() {
        guard let ziel = film.naechsterSchnitt(nach: positionMs) else { return }
        springen(zuMs: ziel)
    }

    func zumVorherigenSchnitt() {
        springen(zuMs: film.vorherigerSchnitt(vor: positionMs))
    }

    private func zeitMelden(_ zeit: CMTime) {
        guard let player else { return }
        // Während der Nutzer zieht, bestimmt er die Stelle, nicht der Spieler.
        if !ziehen {
            let sekunden = zeit.seconds
            if sekunden.isFinite { positionMs = film.geklemmt(Int((sekunden * 1000).rounded())) }
        }
        let spielt = player.rate != 0
        if laeuft != spielt { laeuft = spielt }
    }

    /// Der Nutzer hält den Regler: Der Film hält an, bis er loslässt; danach läuft er weiter, wenn er lief.
    private(set) var ziehen = false
    private var lief = false

    func ziehenBeginnt() {
        guard !ziehen else { return }
        ziehen = true
        lief = laeuft
        player?.pause()
    }

    func ziehenEndet() {
        guard ziehen else { return }
        ziehen = false
        if lief { abspielen() }
        lief = false
    }
}
