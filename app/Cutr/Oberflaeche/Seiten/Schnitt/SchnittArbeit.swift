import Foundation
import Observation
import DrehKern

// Auftrag SN: der Zustand der Schnitt-Fläche. Er hält nur, was die Seite zeigt (Auswahl, Maßstab, eine gezogene Kante, die Griffe
// von „Stelle raus“) und reicht jede Änderung weiter: Der Kern rechnet sie (`SchnittBearbeitung`, abseits des Haupt-Fadens),
// gespeichert wird über denselben Weg wie jede Änderung der App (`speichern`), und der Spieler tauscht den Film an derselben Stelle.
// Änderungen laufen nacheinander; der Spieler zeigt immer den neuesten Film, „Film sichern“ sichert genau ihn.

/// Eine Kante, die gerade gezogen wird.
struct KantenZug: Equatable {
    var teil: Kennung
    var seite: RandSeite
    /// Die Verschiebung, wie sie wirkt (Kern `kantenZiel`, positiv = länger).
    var umMs: Int
    /// Der Rastpunkt, an dem sie gerade steht; nil = frei.
    var rast: Int?
    /// Die Rastpunkte dieser Kante (einmal beim Anfassen gerechnet).
    var punkte: [Int]
}

/// Die zwei Griffe von „Stelle raus“ (Film-Zeit).
struct RausGriffe: Equatable {
    var teil: Kennung
    var vonMs: Int
    var bisMs: Int
}

/// Was in der Leiste unter der Timeline gerade aufgeklappt ist (statt der Symbole des Gewählten).
enum SchnittWerkzeug: Equatable {
    case keins
    /// Die Kameras als Buchstaben.
    case kamera
    /// gut · teils gut · schlecht.
    case bewerten
    /// Die zwei Griffe stehen auf der Timeline; Abbrechen oder Raus.
    case raus
}

@MainActor
@Observable
final class SchnittArbeit {
    /// Der Schnitt mit allem, was rückgängig geht; nil, solange er lädt.
    private(set) var bearbeitung: SchnittBearbeitung?
    var auswahl: SchnittAuswahl = .nichts {
        didSet {
            if auswahl != oldValue {
                werkzeug = .keins
                raus = nil
                griffMs = nil
            }
        }
    }
    var massstab = SchnittMassstab()
    /// Die Kante, die gerade gezogen wird; nil = keine.
    private(set) var zug: KantenZug?
    var werkzeug: SchnittWerkzeug = .keins
    var raus: RausGriffe?
    /// Das Blatt mit den Takes des gewählten Stücks.
    var takesOffen = false
    var takeAnsicht: AnsichtArt = .raster
    /// Der Hinweis unten mit „Rückgängig“ (5 s).
    var hinweis: RueckgaengigEintrag?

    let spieler: FilmSpieler
    /// Liest Vorschaubilder; nil = keine Dateien (Bilder, Katalog).
    let bilder: FilmBilder?
    /// „Film sichern“; gehört dem Video (`AppZustand.filmSicherer`), damit es weiterläuft, wenn man die Seite verlässt.
    let sicherer: FilmSicherer
    /// Der Ordner mit den Filmen der Ablage; nil = nichts abzuspielen.
    private let filmOrdner: URL?
    private let speichern: @MainActor ([Schritt], [Ereignis]) async -> Void
    private let uhr: @MainActor () -> Zeitpunkt
    /// Die Änderungen nacheinander: jede wartet auf die vorige.
    private var kette: Task<Void, Never>?

    /// - Parameters:
    ///   - filmOrdner: der Ordner mit den Filmen; nil = ohne Spieler und ohne Bilder (Katalog).
    ///   - speichern: speichert Schritte und Ereignisse einer Änderung (`AppZustand.schnittSpeichern`).
    ///   - uhr: jetzt (der Kern liest nie die Uhr).
    ///   - sicherer: „Film sichern“ des Videos; nil = ein eigener (Katalog).
    init(bearbeitung: SchnittBearbeitung?, spieler: FilmSpieler, filmOrdner: URL?,
         speichern: @escaping @MainActor ([Schritt], [Ereignis]) async -> Void,
         uhr: @escaping @MainActor () -> Zeitpunkt, sicherer: FilmSicherer? = nil) {
        self.bearbeitung = bearbeitung
        self.spieler = spieler
        self.sicherer = sicherer ?? FilmSicherer()
        self.filmOrdner = filmOrdner
        self.bilder = filmOrdner.map { FilmBilder(ordner: $0) }
        self.speichern = speichern
        self.uhr = uhr
    }

    var ansicht: SchnittAnsicht? { bearbeitung?.ansicht }
    var zeigerMs: Int { spieler.positionMs }
    /// Was „Film sichern“ sichert und der Spieler zeigt: derselbe Film.
    var quelle: FilmQuelle { FilmQuelle(film: ansicht?.film ?? .leer, ordner: filmOrdner) }

    /// Was es für das Gewählte gibt (Kern).
    var moeglichkeiten: [SchnittMoeglichkeit] { ansicht?.moeglichkeiten(auswahl, zeigerMs: zeigerMs) ?? [] }

    // MARK: Laden

    /// Der Schnitt ist (neu) geladen. Beim ersten Mal lädt der Spieler; danach nur, wenn sich der Film von außen geändert hat
    /// (zum Beispiel auf „Takes“) und gerade keine eigene Änderung läuft. Dann beginnt auch Rückgängig von vorn.
    func geladen(_ neu: SchnittBearbeitung) async {
        guard let alt = bearbeitung else {
            bearbeitung = neu
            sicherer.setzen(quelle)
            await spieler.laden(quelle)
            return
        }
        guard kette == nil, neu.ansicht.film != alt.ansicht.film else { return }
        bearbeitung = neu
        auswahl = auswahl.angepasst(an: neu.ansicht)
        sicherer.setzen(quelle)
        await spieler.tauschen(quelle)
    }

    // MARK: Ändern

    /// Eine Änderung aus der Ansicht (Kern). nil oder leer ändert nichts.
    func aendern(_ machen: @escaping @Sendable (SchnittAnsicht, Zeitpunkt) -> SchnittWirkung?) {
        let jetzt = uhr()
        einreihen { b in
            var neu = b
            guard let w = machen(neu.ansicht, jetzt), !w.istLeer else { return nil }
            let schritte = neu.ausfuehren(w)
            return (bearbeitung: neu, schritte: schritte, wirkung: w)
        } fertig: { arbeit, w in
            arbeit.hinweis = RueckgaengigEintrag(text: w.text)
        }
    }

    /// Die letzte Änderung zurücknehmen, jederzeit (auch nach den 5 s des Hinweises).
    func rueckgaengig() {
        let jetzt = uhr()
        einreihen { b in
            var neu = b
            guard let r = neu.rueckgaengig(jetzt: jetzt) else { return nil }
            return (bearbeitung: neu, schritte: r.schritte, wirkung: r.wirkung)
        } fertig: { arbeit, _ in
            arbeit.hinweis = nil
        }
    }

    /// Die zuletzt zurückgenommene Änderung noch einmal.
    func wiederholen() {
        let jetzt = uhr()
        einreihen { b in
            var neu = b
            guard let r = neu.wiederholen(jetzt: jetzt) else { return nil }
            return (bearbeitung: neu, schritte: r.schritte, wirkung: r.wirkung)
        } fertig: { arbeit, w in
            arbeit.hinweis = RueckgaengigEintrag(text: w.text)
        }
    }

    private typealias Ergebnis = (bearbeitung: SchnittBearbeitung, schritte: [Schritt], wirkung: SchnittWirkung)

    /// Rechnet abseits des Haupt-Fadens, übernimmt den neuen Stand, tauscht den Film im Spieler und speichert, alles nacheinander.
    private func einreihen(
        _ rechnen: @escaping @Sendable (SchnittBearbeitung) -> Ergebnis?,
        fertig: @escaping @MainActor (SchnittArbeit, SchnittWirkung) -> Void
    ) {
        let vorher = kette
        let lauf = Task { [weak self] in
            await vorher?.value
            guard let self, let b = self.bearbeitung else { return }
            let ergebnis = await Task.detached(priority: .userInitiated) { rechnen(b) }.value
            guard let ergebnis else { return }
            self.bearbeitung = ergebnis.bearbeitung
            self.auswahl = self.auswahl.angepasst(an: ergebnis.bearbeitung.ansicht)
            fertig(self, ergebnis.wirkung)
            let neueQuelle = self.quelle
            self.sicherer.setzen(neueQuelle)
            let spieler = self.spieler
            Task { await spieler.tauschen(neueQuelle) }
            await self.speichern(ergebnis.schritte, ergebnis.wirkung.ereignisse)
        }
        kette = lauf
        Task { [weak self] in
            await lauf.value
            if let self, self.kette == lauf { self.kette = nil }
        }
    }

    // MARK: Zeiger und Wahl (keine Änderung am Film)

    /// `vomNutzer` = false: Die App rückt den Zeiger von selbst (Stelle beim Öffnen); Abspielen beginnt dann noch am Anfang.
    func springen(zuMs ms: Int, vomNutzer: Bool = true) {
        spieler.springen(zuMs: ms, vomNutzer: vomNutzer)
    }

    /// Ein Tipp (Kern `SchnittAuswahl.nachTipp`): wählt `ziel`, auch wenn es schon gewählt ist; nil = ins Leere, hebt die Wahl
    /// auf. Schieben und Zoomen ändern die Wahl nicht.
    func waehle(_ ziel: SchnittAuswahl?) {
        auswahl = auswahl.nachTipp(auf: ziel)
    }

    /// Auftrag SL: der Ausschnitt, in dem das gewählte Stück mit beiden Griffen zu sehen ist (Kern `SchnittAusschnitt.passend`);
    /// nil = es ist schon ganz zu sehen (oder kein Stück gewählt).
    func passenderAusschnitt(breite: Double, rand: Double) -> SchnittAusschnitt? {
        guard case .stueck(let teil) = auswahl, let a = ansicht, let s = a.stueck(teil: teil) else { return nil }
        let jetzt = SchnittAusschnitt(massstab: massstab, zeigerMs: zeigerMs)
        let neu = jetzt.passend(vonMs: s.filmVonMs, bisMs: s.filmBisMs, breite: breite, rand: rand, filmMs: a.film.dauerMs)
        return neu == jetzt ? nil : neu
    }

    /// Zeigt einen Ausschnitt: Maßstab und Zeiger (die Seite ruft es in einer Bewegung, dann rückt die Timeline weich). Die App
    /// rückt dabei von selbst; das zählt nicht als Bewegung für „Abspielen vom Anfang“ (Auftrag SI).
    func zeige(_ ausschnitt: SchnittAusschnitt) {
        massstab = ausschnitt.massstab
        spieler.springen(zuMs: ausschnitt.zeigerMs, vomNutzer: false)
    }

    // MARK: Kante ziehen

    /// Wie weit der Film unter der gezogenen Kante am Bildschirmrand schon weitergelaufen ist (ms, `kanteAmRand`).
    private var geschobenMs = 0

    func kanteBeginnt(teil: Kennung, seite: RandSeite) {
        guard let a = ansicht else { return }
        spieler.ziehenBeginnt()
        geschobenMs = 0
        zug = KantenZug(teil: teil, seite: seite, umMs: 0, rast: 0, punkte: a.rastpunkte(teil: teil, seite: seite))
    }

    /// Die Kante folgt dem Finger (`bewegungMs` auf der Timeline, nach rechts positiv). Gibt true zurück, wenn sie gerade an einem
    /// neuen Rastpunkt einrastet (dann gibt die Seite die Haptik).
    func kanteZieht(bewegungMs: Int) -> Bool {
        guard var z = zug, let a = ansicht else { return false }
        let frei = SchnittAnsicht.kantenUm(seite: z.seite, bewegungMs: bewegungMs + geschobenMs)
        let gerastet = SchnittAnsicht.einrasten(frei, an: z.punkte, fangMs: massstab.fangMs)
        let wirkt = a.kantenZiel(teil: z.teil, seite: z.seite, umMs: gerastet.umMs)?.umMs ?? 0
        let rast = gerastet.rast == wirkt ? gerastet.rast : nil
        let neuEingerastet = rast != nil && rast != z.rast
        z.umMs = wirkt
        z.rast = rast
        zug = z
        return neuEingerastet
    }

    /// Auftrag SL: Der Finger mit der Kante steht am Bildschirmrand. Der Film läuft um `schrittMs` unter ihr weiter (der Zeiger
    /// rückt mit), die Kante mit ihm; `bewegungMs` ist die Bewegung des Fingers wie bei `kanteZieht`. Käme die Kante dabei an ihre
    /// Grenze (Kern `kanteFolgt`), bleibt der Film stehen. Gibt true zurück, wenn sie an einem neuen Rastpunkt einrastet.
    func kanteAmRand(bewegungMs: Int, schrittMs: Int) -> Bool {
        guard let z = zug, let a = ansicht, schrittMs != 0 else { return false }
        let frei = SchnittAnsicht.kantenUm(seite: z.seite, bewegungMs: bewegungMs + geschobenMs + schrittMs)
        guard a.kanteFolgt(teil: z.teil, seite: z.seite, umMs: frei) else { return false }
        geschobenMs += schrittMs
        spieler.springen(zuMs: zeigerMs + schrittMs)
        return kanteZieht(bewegungMs: bewegungMs)
    }

    /// Loslassen: erst jetzt ändert sich der Film (eine Änderung, ein Schritt rückgängig).
    func kanteEndet() {
        guard let z = zug else { return }
        zug = nil
        geschobenMs = 0
        spieler.ziehenEndet()
        guard z.umMs != 0 else { return }
        let teil = z.teil
        let seite = z.seite
        let um = z.umMs
        aendern { a, jetzt in
            var w = a.kante(teil: teil, seite: seite, umMs: um, jetzt: jetzt)
            if w != nil { w?.text = SchnittTexte.kanteGezogen + " (" + SchnittTexte.sekunden(abs(um)) + ")" }
            return w
        }
    }

    /// Das Bild genau an der gezogenen Kante (Kern).
    var kantenBild: SchnittBild? {
        guard let z = zug else { return nil }
        return ansicht?.kantenBild(teil: z.teil, seite: z.seite, umMs: z.umMs)
    }

    /// Nur für Katalog und Bilder: eine Kante, die gerade gezogen wird.
    func zeigeZug(_ z: KantenZug) {
        zug = z
    }

    // MARK: Stelle raus

    func rausBeginnt() {
        guard let teil = auswahl.teil, let r = ansicht?.rausAnfang(teil: teil, zeigerMs: zeigerMs) else { return }
        raus = RausGriffe(teil: teil, vonMs: r.vonMs, bisMs: r.bisMs)
        werkzeug = .raus
    }

    /// Wo der Griff von „Stelle raus“ gerade gezogen wird (Film-Zeit); nil = keiner. Das große Bild zeigt diese Stelle.
    private(set) var griffMs: Int?

    /// Einen Griff ziehen; er bleibt im Stück und die Stelle mindestens so lang, wie der Kern verlangt. Der Zeiger bleibt
    /// stehen, bis man loslässt (sonst liefe die Timeline unter dem Finger weg).
    func rausGriff(anfang: Bool, ms: Int) {
        guard var r = raus, let s = ansicht?.stueck(teil: r.teil) else { return }
        let kurz = SchnittAnsicht.kuerzesteStelleMs
        if anfang {
            r.vonMs = min(max(ms, s.filmVonMs), r.bisMs - kurz)
        } else {
            r.bisMs = max(min(ms, s.filmBisMs), r.vonMs + kurz)
        }
        raus = r
        griffMs = anfang ? r.vonMs : r.bisMs
    }

    /// Den Griff loslassen: Der Zeiger springt an seine Stelle.
    func rausGriffEndet() {
        guard let ms = griffMs else { return }
        griffMs = nil
        spieler.springen(zuMs: ms)
    }

    /// Das Bild, das das große Bild gerade statt des Films zeigt: genau an der gezogenen Kante oder am gezogenen Griff.
    var vorschauBild: SchnittBild? {
        if let b = kantenBild { return b }
        guard let ms = griffMs else { return nil }
        return ansicht?.film.bild(beiMs: ms)
    }

    func rausBestaetigt() {
        guard let r = raus else { return }
        raus = nil
        griffMs = nil
        werkzeug = .keins
        let von = r.vonMs
        let bis = r.bisMs
        aendern { a, jetzt in a.raus(vonMs: von, bisMs: bis, jetzt: jetzt) }
    }

    func rausAbbrechen() {
        raus = nil
        griffMs = nil
        werkzeug = .keins
    }
}
