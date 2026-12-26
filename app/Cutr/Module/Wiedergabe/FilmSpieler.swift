@preconcurrency import AVFoundation
import Foundation
import Observation
import DrehKern

/// Auftrag E06: der Spieler der App. Legt die Stücke eines `Film` (Kern) hintereinander in eine Komposition und spielt sie als
/// EINEN Film ab, nahtlos. Welche Datei, welche Stelle, wo ein Stück beginnt: alles steht im Film. Der Spieler legt nur ab
/// und meldet die Stelle zurück; er entscheidet nichts.
/// Ein Stück ohne Datei bleibt als schwarzes Stück stehen, so lang wie vorgesehen (die Komposition lässt die Stelle leer).
/// Ohne Ordner (Bilder, Katalog) gibt es keinen Spieler: Der Zustand wird nur gezeigt (`still`).
///
/// Auftrag UE: Nach der Wahl einer Blende stand der Film mit „läuft“ still. Beim Tausch kamen zwei Sprünge und das Abspielen
/// hintereinander auf einen Film, der noch nicht bereit war, und „läuft“ hieß nur „Abspielen ist gewünscht“. Darum gilt jetzt:
/// - Es ist immer nur EIN Sprung unterwegs, und erst, wenn der Film bereit ist (`suchen`); das neueste Ziel gewinnt.
/// - Abgespielt wird erst nach dem letzten Sprung (`loslegen`), und jeder Schritt davor hat eine Frist.
/// - Eine Wache (Kern `SpielWacht`) sieht, ob sich die Stelle bewegt. Hängt der Spieler, hält er an, und der Grund steht im Protokoll.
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
    /// Stellt den Ton auf Wiedergabe (im Test ersetzt).
    private let tonVorbereiten: @Sendable () async -> Void

    /// Ein Spieler, der Dateien aus einem Ordner spielt.
    init(tonVorbereiten: @escaping @Sendable () async -> Void = { await AudioSitzung.wiedergabeVorbereiten() }) {
        self.tonVorbereiten = tonVorbereiten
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
        tonVorbereiten = {}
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
        sprungVergessen()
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
        // Wurde der Zeiger schon bewegt, während der Film noch gebaut wurde, gilt das auch für den neuen.
        sprungAnmelden(positionMs)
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
        // Der neue Film beginnt angehalten und läuft erst nach seinem Sprung los; `halt` (Ende einer Vorschau) gilt weiter.
        if lief { player.pause() }
        film = quelle.film
        let stelle = film.geklemmt(positionMs)
        player.replaceCurrentItem(with: aufbau.eintrag())
        springen(zuMs: stelle, vomNutzer: false)
        if lief { starten() }
    }

    @ObservationIgnored private var tauschNummer = 0
    /// Bis hierhin spielt eine einzelne Stelle; danach steht der Zeiger bei `danachMs`.
    @ObservationIgnored private var halt: SpielSpanne?
    /// Abspielen ist gewünscht, der Spieler wartet noch auf Ton, Film und Sprung. In dieser Zeit steht er; das darf das Abspielen
    /// nicht abbrechen.
    @ObservationIgnored private var startet = false
    /// Zählt jedes Abspielen und Anhalten: Ein Start, der von einem neueren überholt wurde, tut nichts mehr.
    @ObservationIgnored private var startNummer = 0
    /// Woran der Start gerade arbeitet (für das Protokoll).
    @ObservationIgnored private var stufe = ""
    @ObservationIgnored private var wacht = SpielWacht(uhrMs: 0, positionMs: 0)

    /// Dorthin springt der Spieler gerade oder als Nächstes; nil = kein Sprung offen.
    @ObservationIgnored private var sprungZiel: Int?
    /// Zählt jeden Sprung: Kam während eines Sprungs ein neuer, folgt der gleich danach.
    @ObservationIgnored private var sprungNummer = 0
    @ObservationIgnored private var sucher: Task<Void, Never>?

    /// So lange wartet der Start auf die Ton-Sitzung; danach spielt er ohne sie los.
    private static let tonFristMs = 1_500
    /// So lange darf ein neuer Film brauchen, bis er bereit ist.
    private static let bereitFristMs = 5_000
    /// So lange darf ein Sprung brauchen.
    private static let sprungFristMs = 3_000
    private static let wachtTaktMs = 200

    // MARK: Bedienen

    /// Spielt nur eine Stelle (ein Übergang, der gerade gewählt wurde) und kehrt dann zu `danachMs` zurück.
    func abspielen(_ spanne: SpielSpanne) {
        guard player != nil, bereit else { return }
        anhalten()
        springen(zuMs: spanne.vonMs)
        halt = spanne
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
        guard player != nil else { return }
        // Mit der Aufnahme-Sitzung (Aufnehmen und Spielen) kommt der Ton schon über den Lautsprecher; sonst auf „Wiedergabe“ stellen,
        // damit er auch bei stumm geschaltetem iPhone zu hören ist. G1: die Ton-Sitzung abseits des Haupt-Fadens, dann spielen.
        startNummer += 1
        let nummer = startNummer
        let beginn = GeraetWerte.uhrMs()
        laeuft = true
        startet = true
        stufe = "Ton-Sitzung"
        wacht = SpielWacht(uhrMs: beginn, positionMs: positionMs)
        let ton = tonVorbereiten
        Task { [weak self] in
            let tonDa = await mitFrist(Self.tonFristMs, ton)
            await self?.loslegen(nummer, beginn: beginn, tonDa: tonDa)
        }
        // Die Wache hält den Spieler nur für einen Blick fest: Verschwindet die Seite, geht er mit ihr.
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .milliseconds(Self.wachtTaktMs))
                guard let self, self.wachen(nummer) else { return }
            }
        }
    }

    /// Die Ton-Sitzung ist bereit (oder braucht zu lange): warten, bis der Film bereit ist und an seiner Stelle steht, dann spielen.
    private func loslegen(_ nummer: Int, beginn: Int, tonDa: Bool) async {
        guard nummer == startNummer, let player else { return }
        let tonMs = GeraetWerte.uhrMs() - beginn
        if !tonDa { Protokoll.schreib("film", "Abspielen: Ton-Sitzung nach \(tonMs) ms nicht bereit, es geht ohne sie weiter") }
        stufe = "Film bereitmachen"
        _ = await eintragBereit(player)
        let bereitMs = GeraetWerte.uhrMs() - beginn
        guard nummer == startNummer else { return }
        stufe = "Sprung"
        while let offen = sucher { await offen.value }
        guard nummer == startNummer else { return }
        if player.currentItem?.status == .failed {
            aufgeben(player)
            return
        }
        let gesamtMs = GeraetWerte.uhrMs() - beginn
        if halt != nil || gesamtMs >= 1_000 {
            Protokoll.schreib("film", "Abspielen ab \(positionMs) ms: Ton nach \(tonMs) ms, Film bereit nach \(bereitMs) ms, "
                + "los nach \(gesamtMs) ms")
        }
        stufe = "Abspielen"
        startet = false
        player.play()
    }

    /// Ein Blick der Wache; false = dieses Abspielen ist vorbei.
    private func wachen(_ nummer: Int) -> Bool {
        guard nummer == startNummer, let player else { return false }
        // Fragt selbst nach der Stelle, statt auf die nächste Meldung zu warten.
        zeitMelden(player.currentTime())
        guard nummer == startNummer, laeuft else { return false }
        guard wacht.haengt(uhrMs: GeraetWerte.uhrMs(), positionMs: positionMs) else { return true }
        aufgeben(player)
        return false
    }

    /// Der Spieler kommt nicht voran: Der Grund steht im Protokoll, und die Anzeige sagt „steht“.
    private func aufgeben(_ player: AVPlayer) {
        let grund = player.reasonForWaitingToPlay?.rawValue ?? "keiner"
        let sprung = sprungZiel.map { String($0) + " ms" } ?? "keiner"
        Protokoll.schreib("film", "Abspielen hängt bei „\(stufe)“, Stelle \(positionMs) ms von \(film.dauerMs) ms, "
            + "Spieler \(Self.wort(player.timeControlStatus)), wartet auf: \(grund), offener Sprung: \(sprung), "
            + "Film \(Self.zustand(player.currentItem)); angehalten")
        let danach = halt?.danachMs
        anhalten()
        if let danach { springen(zuMs: danach) }
    }

    private static func wort(_ status: AVPlayer.TimeControlStatus) -> String {
        switch status {
        case .paused: return "steht"
        case .waitingToPlayAtSpecifiedRate: return "wartet"
        case .playing: return "spielt"
        @unknown default: return "unbekannt"
        }
    }

    private static func zustand(_ eintrag: AVPlayerItem?) -> String {
        guard let eintrag else { return "fehlt" }
        switch eintrag.status {
        case .readyToPlay: return "bereit"
        case .failed: return "gescheitert (" + (eintrag.error.map { String(describing: $0) } ?? "ohne Grund") + ")"
        case .unknown: return "noch nicht bereit"
        @unknown default: return "unbekannt"
        }
    }

    func anhalten() {
        halt = nil
        startet = false
        startNummer += 1
        player?.pause()
        if laeuft { laeuft = false }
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
        sprungAnmelden(stelle)
    }

    // MARK: Springen im AVPlayer

    /// Merkt das Ziel; ist schon ein Sprung unterwegs, folgt dieses gleich danach (Ziehen meldet viele hintereinander).
    private func sprungAnmelden(_ ms: Int) {
        guard let player, player.currentItem != nil else { return }
        sprungZiel = ms
        sprungNummer += 1
        guard sucher == nil else { return }
        sucher = Task { [weak self] in
            guard let self else { return }
            await self.suchen(player)
        }
    }

    /// Ein neuer Film wird geladen: Offene Sprünge galten dem alten.
    private func sprungVergessen() {
        sprungZiel = nil
        sprungNummer += 1
    }

    private func suchen(_ player: AVPlayer) async {
        while let ziel = sprungZiel {
            let nummer = sprungNummer
            // Einen Sprung mit Meldung nimmt AVFoundation erst, wenn der Film bereit ist (vorher beendet es die App).
            let kann = await eintragBereit(player)
            guard nummer == sprungNummer else { continue }
            if kann {
                let angekommen = await Self.sprung(player, zuMs: ziel).warten(hoechstensMs: Self.sprungFristMs)
                if angekommen == nil {
                    Protokoll.schreib("film", "Sprung zu \(ziel) ms meldet sich nach \(Self.sprungFristMs) ms nicht")
                }
            } else {
                Self.sprungOhneMeldung(player, zuMs: ziel)
                Protokoll.schreib("film", "Sprung zu \(ziel) ms: Film \(Self.zustand(player.currentItem))")
            }
            if nummer == sprungNummer { sprungZiel = nil }
        }
        sucher = nil
    }

    /// Nicht `async`: In einer `async`-Funktion nähme Swift die wartende Fassung von `seek`, und die hat keine Frist.
    private static func sprung(_ player: AVPlayer, zuMs ms: Int) -> Einmalig<Bool> {
        let fertig = Einmalig<Bool>()
        player.seek(to: FilmKomposition.zeit(ms), toleranceBefore: .zero, toleranceAfter: .zero) { @Sendable angekommen in
            fertig.setzen(angekommen)
        }
        return fertig
    }

    private static func sprungOhneMeldung(_ player: AVPlayer, zuMs ms: Int) {
        player.seek(to: FilmKomposition.zeit(ms), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Wartet, bis der Film im Spieler bereit ist; false = gescheitert oder nach der Frist noch nicht so weit.
    private func eintragBereit(_ player: AVPlayer) async -> Bool {
        let beginn = GeraetWerte.uhrMs()
        while let eintrag = player.currentItem {
            if eintrag.status == .readyToPlay { return true }
            if eintrag.status == .failed || GeraetWerte.uhrMs() - beginn >= Self.bereitFristMs { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    func zumNaechstenSchnitt() {
        guard let ziel = film.naechsterSchnitt(nach: positionMs) else { return }
        springen(zuMs: ziel)
    }

    func zumVorherigenSchnitt() {
        springen(zuMs: film.vorherigerSchnitt(vor: positionMs))
    }

    private func zeitMelden(_ zeit: CMTime) {
        // Beim Laden und bis ein Sprung angekommen ist, meldet der Spieler noch die alte Stelle.
        guard let player, bereit, sprungZiel == nil, !startet else { return }
        // Während der Nutzer zieht, bestimmt er die Stelle, nicht der Spieler.
        if !ziehen {
            let sekunden = zeit.seconds
            if sekunden.isFinite { positionMs = film.geklemmt(Int((sekunden * 1000).rounded())) }
        }
        abgleichen(player)
    }

    /// Gleicht „läuft“ mit dem ab, was der Spieler wirklich tut, und beendet eine Vorschau an ihrem Ende.
    private func abgleichen(_ player: AVPlayer) {
        guard sprungZiel == nil, !startet else { return }
        let spielt = player.rate != 0 || player.timeControlStatus != .paused
        if let spanne = halt, laeuft, !spielt || positionMs >= min(spanne.bisMs, film.dauerMs) {
            Protokoll.schreib("film", "Vorschau fertig bei \(positionMs) ms")
            anhalten()
            springen(zuMs: spanne.danachMs)
            return
        }
        if laeuft, !spielt {
            anhalten()
        } else if !laeuft, spielt {
            laeuft = true
        }
    }

    /// Der Nutzer hält den Regler: Der Film hält an, bis er loslässt; danach läuft er weiter, wenn er lief.
    private(set) var ziehen = false
    @ObservationIgnored private var lief = false

    func ziehenBeginnt() {
        guard !ziehen else { return }
        ziehen = true
        let liefVorher = laeuft
        anhalten()
        lief = liefVorher
    }

    func ziehenEndet() {
        guard ziehen else { return }
        ziehen = false
        if lief { abspielen() }
        lief = false
    }
}
