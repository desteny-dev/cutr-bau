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
    /// Auftrag SI: Seit dem Laden wurde der Zeiger bewegt (vom Nutzer oder durch Abspielen). Solange nicht, spielt „Abspielen“
    /// vom Anfang (Kern `Film.abspielStart`), auch wenn der Zeiger beim Öffnen in der Mitte steht.
    private(set) var bewegt = false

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
        bewegt = false
        bereit = false
        hatBild = false
        guard let player, let ordner = quelle.ordner else {
            // Ohne Ordner (Bilder, Katalog) gibt es nichts zu spielen; der Zustand wird nur gezeigt.
            bereit = !film.istLeer
            return
        }
        guard !film.istLeer else { return }
        let aufbau = await FilmKomposition.bauen(film: film, ordner: ordner)
        player.replaceCurrentItem(with: aufbau.eintrag())
        hatBild = aufbau.hatBild
        bereit = true
    }

    /// Der Film hat sich geändert (Schneiden): den neuen ablegen, ohne an den Anfang zu springen. Der Zeiger bleibt, wo er
    /// gerade steht (geklemmt auf die neue Länge), und ein laufender Film läuft weiter. Kommt ein neuerer Tausch, solange
    /// dieser noch baut, gilt nur der neuere.
    func tauschen(_ quelle: FilmQuelle) async {
        guard let player, let ordner = quelle.ordner, hatBild, !quelle.film.istLeer else {
            let stelle = positionMs
            let warBewegt = bewegt
            await laden(quelle)
            if stelle > 0 { springen(zuMs: stelle, vomNutzer: false) }
            bewegt = warBewegt
            return
        }
        tauschNummer += 1
        let nummer = tauschNummer
        let aufbau = await FilmKomposition.bauen(film: quelle.film, ordner: ordner)
        guard nummer == tauschNummer else { return }
        let lief = laeuft
        film = quelle.film
        let stelle = film.geklemmt(positionMs)
        player.replaceCurrentItem(with: aufbau.eintrag())
        // Über `springen`: In einer `async`-Funktion nähme Swift sonst die wartende Fassung von `seek`.
        springen(zuMs: stelle, vomNutzer: false)
        if lief { player.play() }
    }

    private var tauschNummer = 0
    /// Bis hierhin spielt eine einzelne Stelle; danach steht der Zeiger bei `danachMs`.
    private var halt: (bisMs: Int, danachMs: Int)?
    /// Abspielen ist gewünscht, der Spieler wartet noch auf die Ton-Sitzung. Der Sprung davor meldet sich in dieser Zeit mit „steht“;
    /// das darf das Abspielen nicht abbrechen.
    private var startet = false

    // MARK: Bedienen

    /// Spielt nur eine Stelle (ein Übergang, der gerade gewählt wurde) und kehrt dann zu `danachMs` zurück.
    func abspielen(vonMs: Int, bisMs: Int, danachMs: Int) {
        guard player != nil, bereit else { return }
        springen(zuMs: vonMs)
        halt = (bisMs: min(bisMs, film.dauerMs), danachMs: danachMs)
        starten()
    }

    func abspielen() {
        halt = nil
        guard player != nil, bereit else { return }
        // Auftrag SI: Nach dem Öffnen vom Anfang, danach ab dem Zeiger, am Ende wieder vom Anfang (Kern).
        let start = film.abspielStart(zeigerMs: positionMs, bewegt: bewegt)
        if start != positionMs { springen(zuMs: start, vomNutzer: false) }
        bewegt = true
        starten()
    }

    private func starten() {
        guard let player else { return }
        // Mit der Aufnahme-Sitzung (Aufnehmen und Spielen) kommt der Ton schon über den Lautsprecher; sonst auf „Wiedergabe“ stellen,
        // damit er auch bei stumm geschaltetem iPhone zu hören ist. G1: die Ton-Sitzung abseits des Haupt-Fadens, dann spielen.
        laeuft = true
        startet = true
        Task { [weak self] in
            await AudioSitzung.wiedergabeVorbereiten()
            guard let self, self.laeuft else { return }
            self.startet = false
            player.play()
        }
    }

    func anhalten() {
        halt = nil
        startet = false
        player?.pause()
        laeuft = false
    }

    func umschalten() {
        if laeuft { anhalten() } else { abspielen() }
    }

    /// Springt an eine Stelle im Film (der Kern klemmt sie). `vomNutzer` = false: Die App rückt den Zeiger von selbst (Stelle
    /// beim Öffnen, Ausschnitt, Tausch); das zählt nicht als Bewegung für „Abspielen vom Anfang“.
    func springen(zuMs ms: Int, vomNutzer: Bool = true) {
        if vomNutzer {
            bewegt = true
            halt = nil
        }
        let stelle = film.geklemmt(ms)
        positionMs = stelle
        player?.seek(to: FilmKomposition.zeit(stelle), toleranceBefore: .zero, toleranceAfter: .zero)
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
        if startet { return }
        if let ende = halt, laeuft, positionMs >= ende.bisMs {
            anhalten()
            springen(zuMs: ende.danachMs)
            return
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
