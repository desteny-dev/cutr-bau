import Foundation
import Testing
@testable import DrehKern

/// Auftrag SL: Dreh-Tab zeigt Videos ohne Termin, Schnitt rückt das gewählte Stück ins Bild und behält die Wahl, Losfilmen hat
/// jede Möglichkeit genau einmal, die Dreh-Timeline zeigt zu Beginn möglichst viel vom Film.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert (keine im Kopf gerechneten Zahlen).
@Suite("SL: Ohne Termin, Ausschnitt, Wahl, Losfilmen")
struct SLTests {
    static let heute = K.tag("2026-12-20")

    static func video(_ titel: String, angelegtMs: Int = 0, termin: String? = nil, posts: [Post] = []) -> Video {
        var video = K.video(titel, termin: termin, posts: posts)
        video.angelegtAm = Zeitpunkt(millisekunden: angelegtMs)
        return video
    }

    static func dreh(_ video: Video, startMs: Int, endeMs: Int? = nil) -> Dreh {
        Dreh(
            videoId: video.id, nummer: 1, art: .inEinemDurch, teilIds: [], start: Zeitpunkt(millisekunden: startMs),
            ende: endeMs.map { Zeitpunkt(millisekunden: $0) })
    }

    // MARK: Dreh-Tab: ohne Termin

    @Test("Ohne Termin: nur offene Videos ohne Termin und ohne Post, nicht im Papierkorb")
    func ohneTerminAuswahl() {
        let offen = Self.video("Offen")
        let mitTermin = Self.video("Termin", termin: "2026-12-21")
        let online = Self.video("Online", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        var korb = Self.video("Korb")
        korb.geloeschtAm = Zeitpunkt(millisekunden: 5)
        let liste = DrehUebersicht.ohneTermin(
            videos: [offen, mitTermin, online, korb], staende: [:], formate: [], drehs: [], heute: Self.heute)
        #expect(liste.map { $0.video.id } == [offen.id])
        #expect(liste.first?.zeichen.istOffen == true)
    }

    @Test("Ohne Termin: das zuletzt benutzte zuerst – ein Dreh zählt mehr als ein jüngeres Anlegen")
    func ohneTerminReihenfolge() {
        let alt = Self.video("Alt", angelegtMs: 1_000)
        let neu = Self.video("Neu", angelegtMs: 2_000)
        let gedreht = Self.video("Gedreht", angelegtMs: 500)
        let drehs = [Self.dreh(gedreht, startMs: 3_000, endeMs: 4_000)]
        let liste = DrehUebersicht.ohneTermin(
            videos: [alt, neu, gedreht], staende: [:], formate: [], drehs: drehs, heute: Self.heute)
        #expect(liste.map { $0.video.titel } == ["Gedreht", "Neu", "Alt"])
    }

    @Test("Zuletzt benutzt: das Späteste aus Anlegen, Übergabe und Drehs; fremde Drehs zählen nicht")
    func zuletztBenutzt() {
        var video = Self.video("V", angelegtMs: 1_000)
        let fremd = Self.video("F")
        #expect(DrehUebersicht.zuletztBenutzt(video: video, drehs: []) == video.angelegtAm)
        let drehs = [Self.dreh(video, startMs: 2_000, endeMs: 2_500), Self.dreh(fremd, startMs: 9_000)]
        #expect(DrehUebersicht.zuletztBenutzt(video: video, drehs: drehs) == Zeitpunkt(millisekunden: 2_500))
        video.zumSchnittUebergebenAm = Zeitpunkt(millisekunden: 3_000)
        #expect(DrehUebersicht.zuletztBenutzt(video: video, drehs: drehs) == video.zumSchnittUebergebenAm)
    }

    @Test("Gleich alt: nach Titel")
    func ohneTerminGleichstand() {
        let b = Self.video("B")
        let a = Self.video("A")
        let liste = DrehUebersicht.ohneTermin(videos: [b, a], staende: [:], formate: [], drehs: [], heute: Self.heute)
        #expect(liste.map { $0.video.titel } == ["A", "B"])
    }

    @Test("Ein Video ohne Termin steht weiter an keinem Tag im Kalender")
    func kalenderBleibt() {
        let offen = Self.video("Offen")
        let tage = DrehUebersicht.eintraege(videos: [offen], staende: [:], formate: [], heute: Self.heute)
        #expect(tage.isEmpty)
    }

    // MARK: Dreh-Tab: Platz

    @Test("Platz: passt alles, steht alles; der Kopf steht nur mit Videos ohne Termin")
    func teilungAlles() {
        let h = DrehFlaeche.zeilenHoehe
        let kopf = 30.0
        let alles = DrehFlaeche.teilung(frei: h * 4 + kopf, tag: 2, ohneTermin: 2, vorne: 0, kopf: kopf)
        #expect(alles == DrehFlaeche.TagesTeilung(tag: 2, ohneTermin: 2, weitere: 0))
        #expect(alles.kopf)
        let nurTag = DrehFlaeche.teilung(frei: h * 4, tag: 2, ohneTermin: 0, vorne: 0, kopf: kopf)
        #expect(!nurTag.kopf)
        #expect(nurTag.tag == 2)
    }

    @Test("Platz: zu wenig – „+ n weitere“ im Kopf „Ohne Termin“, das jüngste ohne Termin bleibt sichtbar")
    func teilungKnapp() {
        let h = DrehFlaeche.zeilenHoehe
        let kopf = 30.0
        // Auftrag WG: drei Plätze, alle für Videos (vorher ging einer an die Zeile „+ n weitere“).
        let knapp = DrehFlaeche.teilung(frei: h * 3 + kopf, tag: 5, ohneTermin: 3, vorne: 0, kopf: kopf)
        #expect(knapp.ohneTermin == 1)
        #expect(knapp.tag == 2)
        #expect(knapp.weitere == 5)
        #expect(knapp.weitereImKopf)
        #expect(!knapp.weitereZeile)
        // Wenig auf dem Tag: der Platz geht an die übrigen ohne Termin.
        let wenigTag = DrehFlaeche.teilung(frei: h * 4 + kopf, tag: 1, ohneTermin: 5, vorne: 0, kopf: kopf)
        #expect(wenigTag.tag == 1)
        #expect(wenigTag.ohneTermin == 3)
        #expect(wenigTag.weitere == 2)
    }

    @Test("WG: Platz wie im Katalog dreh_ohne_termin – ein Video am Tag, fünf ohne Termin, gut drei Zeilen frei: zwei ohne Termin")
    func teilungWieImKatalog() {
        let h = DrehFlaeche.zeilenHoehe
        let kopf = 32.0
        let teilung = DrehFlaeche.teilung(frei: h * 3 + kopf + 34, tag: 1, ohneTermin: 5, vorne: 0, kopf: kopf)
        #expect(teilung == DrehFlaeche.TagesTeilung(tag: 1, ohneTermin: 2, weitere: 3, weitereImKopf: true))
    }

    @Test("WG: Ohne Videos ohne Termin gibt es keinen Kopf; „+ n weitere“ ist dann die letzte Zeile")
    func teilungOhneKopf() {
        let h = DrehFlaeche.zeilenHoehe
        let teilung = DrehFlaeche.teilung(frei: h * 3, tag: 5, ohneTermin: 0, vorne: 0, kopf: 30)
        #expect(teilung == DrehFlaeche.TagesTeilung(tag: 2, ohneTermin: 0, weitere: 3))
        #expect(teilung.weitereZeile)
        #expect(!teilung.kopf)
    }

    @Test("Platz: Ein leerer Tag kostet die Zeile davor (Eingang), die Videos ohne Termin stehen darunter")
    func teilungLeererTag() {
        let h = DrehFlaeche.zeilenHoehe
        let kopf = 30.0
        let vorne = 72.0
        let leer = DrehFlaeche.teilung(frei: vorne + kopf + h * 2, tag: 0, ohneTermin: 2, vorne: vorne, kopf: kopf)
        #expect(leer == DrehFlaeche.TagesTeilung(tag: 0, ohneTermin: 2, weitere: 0))
        let zuKlein = DrehFlaeche.teilung(frei: vorne + kopf + h * 2, tag: 0, ohneTermin: 4, vorne: vorne, kopf: kopf)
        #expect(zuKlein.ohneTermin == 2)
        #expect(zuKlein.weitere == 2)
        #expect(zuKlein.weitereImKopf)
    }
}

/// Auftrag SL: Schnitt – die Wahl bleibt, der Ausschnitt rückt das gewählte Stück ins Bild, am Rand läuft der Film weiter.
@Suite("SL: Schnitt-Ausschnitt und Wahl")
struct SLSchnittTests {
    /// So breit wie das Bild des Rundgangs (iPhone 17 Pro Max, Bild 013).
    static let breite = 440.0
    /// Griff (14) und weicher Rand (28) der Schnitt-Timeline.
    static let rand = 42.0

    static func imBild(_ a: SchnittAusschnitt, von: Int, bis: Int) -> Bool {
        let links = a.x(von, breite: breite)
        let rechts = a.x(bis, breite: breite)
        return links >= rand - 1 && rechts <= breite - rand + 1
    }

    @Test("Wahl: nochmal aufs Gewählte tippen behält es, ins Leere tippen hebt es auf, anderes wählt das andere")
    func wahlNachTipp() {
        let stueck = SchnittAuswahl.stueck(Kennung())
        let anderes = SchnittAuswahl.stueck(Kennung())
        #expect(stueck.nachTipp(auf: stueck) == stueck)
        #expect(stueck.nachTipp(auf: nil) == .nichts)
        #expect(stueck.nachTipp(auf: anderes) == anderes)
        #expect(SchnittAuswahl.nichts.nachTipp(auf: stueck) == stueck)
    }

    @Test("Ausschnitt: steht das Stück schon ganz im Bild, bleibt alles, wie es ist")
    func ausschnittBleibt() {
        let jetzt = SchnittAusschnitt(massstab: SchnittMassstab(), zeigerMs: 2_000)
        let neu = jetzt.passend(vonMs: 1_000, bisMs: 3_000, breite: Self.breite, rand: Self.rand, filmMs: 60_000)
        #expect(neu == jetzt)
    }

    @Test("Ausschnitt wie Bild 013: das Ende lag außerhalb, danach sind beide Kanten zu sehen, der Maßstab bleibt")
    func ausschnittRueckt() {
        let jetzt = SchnittAusschnitt(massstab: SchnittMassstab(), zeigerMs: 0)
        let von = 1_300
        let bis = 6_500
        #expect(jetzt.x(bis, breite: Self.breite) > Self.breite)
        let neu = jetzt.passend(vonMs: von, bisMs: bis, breite: Self.breite, rand: Self.rand, filmMs: 60_000)
        #expect(Self.imBild(neu, von: von, bis: bis))
        #expect(neu.massstab == jetzt.massstab)
        // Nur so weit wie nötig: das Ende steht am rechten Rand.
        #expect(abs(neu.x(bis, breite: Self.breite) - (Self.breite - Self.rand)) <= 1)
    }

    @Test("Ausschnitt: ein Stück links außerhalb rückt herein, sein Anfang an den linken Rand")
    func ausschnittLinks() {
        let jetzt = SchnittAusschnitt(massstab: SchnittMassstab(), zeigerMs: 20_000)
        let neu = jetzt.passend(vonMs: 10_000, bisMs: 12_000, breite: Self.breite, rand: Self.rand, filmMs: 60_000)
        #expect(Self.imBild(neu, von: 10_000, bis: 12_000))
        #expect(abs(neu.x(10_000, breite: Self.breite) - Self.rand) <= 1)
    }

    @Test("Ausschnitt: das 40 Sekunden lange Stück rückt zusammen – herausgezoomt, Anfang und Ende zu sehen")
    func ausschnittLang() {
        let jetzt = SchnittAusschnitt(massstab: SchnittMassstab(), zeigerMs: 0)
        let neu = jetzt.passend(vonMs: 0, bisMs: 40_000, breite: Self.breite, rand: Self.rand, filmMs: 40_000)
        #expect(neu.massstab.punkteJeSekunde < jetzt.massstab.punkteJeSekunde)
        #expect(Self.imBild(neu, von: 0, bis: 40_000))
    }

    @Test("Ausschnitt: zu lang selbst für den kleinsten Maßstab – kleinster Maßstab, Zeiger in der Mitte des Stücks")
    func ausschnittZuLang() {
        let jetzt = SchnittAusschnitt(massstab: SchnittMassstab(), zeigerMs: 0)
        let neu = jetzt.passend(vonMs: 0, bisMs: 600_000, breite: Self.breite, rand: Self.rand, filmMs: 600_000)
        #expect(neu.massstab.punkteJeSekunde == SchnittMassstab.kleinst)
        #expect(neu.zeigerMs == 300_000)
    }

    @Test("Rand: in der Mitte steht der Film, am Rand läuft er weiter – je näher am Rand, desto schneller")
    func randSchub() {
        let mitte = SchnittAusschnitt.randSchub(fingerX: Self.breite / 2, breite: Self.breite, rand: Self.rand)
        #expect(mitte == 0)
        let rechtsNah = SchnittAusschnitt.randSchub(fingerX: Self.breite - 10, breite: Self.breite, rand: Self.rand)
        let rechtsFern = SchnittAusschnitt.randSchub(fingerX: Self.breite - 30, breite: Self.breite, rand: Self.rand)
        #expect(rechtsNah > rechtsFern)
        #expect(rechtsFern > 0)
        let links = SchnittAusschnitt.randSchub(fingerX: 5, breite: Self.breite, rand: Self.rand)
        #expect(links < 0)
        let draussen = SchnittAusschnitt.randSchub(fingerX: Self.breite + 50, breite: Self.breite, rand: Self.rand)
        #expect(draussen == SchnittAusschnitt.randSchubGroesst)
    }
}

@Suite("SL: Kante am Rand")
struct SLKanteTests {
    @Test("Kante folgt: ohne Verschiebung ja; weit über den Anfang des Films hinaus nein (dort hört der Film am Rand auf)")
    func kanteFolgt() throws {
        let b = SchnittBeispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        let teil = b.teile[1]
        let s = try #require(a.stueck(teil: teil))
        #expect(a.kanteFolgt(teil: teil, seite: .anfang, umMs: 0))
        #expect(!a.kanteFolgt(teil: teil, seite: .anfang, umMs: s.filmBisMs + 600_000))
        #expect(!a.kanteFolgt(teil: Kennung(), seite: .ende, umMs: 0))
    }
}

@Suite("SL: Losfilmen – jede Möglichkeit einmal, „Neu“ am Ende der Reihe")
struct SLLosfilmenTests {
    static func stuecke(_ dauern: [Int]) -> [FilmFreiStueck] {
        dauern.map { FilmFreiStueck(id: Kennung(), dauerMs: $0) }
    }

    static func stand(_ sitzung: FilmSitzung, _ s: [FilmFreiStueck], phase: SteuerungsPhase? = .pause) -> FilmSeitenStand {
        FilmSeite.bauen(FilmSeitenEingabe(plan: nil, video: OPHilfe.video(), tempo: nil, stand: FilmTakeStand(), sitzung: sitzung,
                                          phase: phase, freiStuecke: s))
    }

    @Test("Am Stück nur Umbenennen und Löschen; Abspielen und Nochmal stehen allein in der Leiste")
    func jedeMoeglichkeitEinmal() {
        let s = Self.stuecke([4_000, 6_000])
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        sitzung.stueckAntippen(s[1].id, stuecke: s)
        let stand = Self.stand(sitzung, s)
        #expect(stand.stueckKnoepfe == [.umbenennen, .loeschen])
        #expect(stand.leiste.knoepfe.contains(.abspielen))
        #expect(stand.leiste.knoepfe.contains(.nochmal))
        let woerter = stand.stueckKnoepfe.map { $0.wort }
        #expect(!woerter.contains("Abspielen"))
        #expect(!woerter.contains("Nochmal"))
        // Abspielen der Leiste beginnt am Anfang des angetippten Stücks (Antippen setzt den Zeiger dorthin).
        #expect(stand.reihe.zeigerMs == FilmLosReihe(s).lagen[1].vonMs)
    }

    @Test("„Neu“ steht am Ende der Reihe; gewählt, solange die nächste Aufnahme ans Ende kommt")
    func neuAmEnde() {
        let s = Self.stuecke([4_000, 6_000])
        let gesamt = FilmLosReihe(s).gesamtMs
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        let anfang = Self.stand(sitzung, s).reihe
        #expect(anfang.neu)
        #expect(anfang.neuGewaehlt)
        #expect(anfang.zeigerMs == gesamt)

        sitzung.stueckAntippen(s[0].id, stuecke: s)
        #expect(!Self.stand(sitzung, s).reihe.neuGewaehlt)

        // „Neu“ getippt: kein Stück gewählt, zurück zur Kamera – der Zeiger steht am Ende, bei „Neu“.
        sitzung.stueckWaehlen(nil)
        sitzung.zurKamera()
        let danach = Self.stand(sitzung, s).reihe
        #expect(danach.neuGewaehlt)
        #expect(danach.zeigerMs == gesamt)

        // Ohne Stücke steht „Neu“ allein da; während der Aufnahme nicht.
        let leer = Self.stand(FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand()), [])
        #expect(leer.reihe.neu)
        #expect(!Self.stand(sitzung, s, phase: .aufnahme).reihe.neu)
    }
}

@Suite("SL: Dreh-Timeline – Start-Maßstab")
struct SLStartMassstabTests {
    static let breite = 400.0
    static let rand = 28.0
    static var halb: Double { breite / 2 - rand }

    static func start(filmMs: Int, zeigerMs: Int, gemerkt: SchnittMassstab = SchnittMassstab()) -> SchnittMassstab {
        SchnittMassstab.start(gemerkt: gemerkt, filmMs: filmMs, zeigerMs: zeigerMs, breite: breite, rand: rand)
    }

    @Test("Zu Beginn passt der ganze Film neben den Zeiger: herausgezoomt, gerade so weit wie nötig")
    func filmPasst() {
        let film = 20_000
        let m = Self.start(filmMs: film, zeigerMs: 0)
        #expect(m.punkteJeSekunde < SchnittMassstab.anfang)
        #expect(m.punkte(ms: film) <= Self.halb + 0.001)
        #expect(m.punkte(ms: film) >= Self.halb - 0.001)
    }

    @Test("Kurzer Film: Der gemerkte Maßstab bleibt (näher heran wird nie gezoomt)")
    func kurzBleibt() {
        let gemerkt = SchnittMassstab(punkteJeSekunde: 30)
        #expect(Self.start(filmMs: 2_000, zeigerMs: 0, gemerkt: gemerkt) == gemerkt)
        #expect(Self.start(filmMs: 0, zeigerMs: 0, gemerkt: gemerkt) == gemerkt)
    }

    @Test("Steht der Zeiger mitten im Film, muss nur der längere Teil in die halbe Breite passen")
    func zeigerInDerMitte() {
        let film = 20_000
        let vorn = Self.start(filmMs: film, zeigerMs: 0)
        let mitte = Self.start(filmMs: film, zeigerMs: film / 2)
        #expect(mitte.punkteJeSekunde > vorn.punkteJeSekunde)
        #expect(mitte.punkte(ms: film / 2) <= Self.halb + 0.001)
    }

    @Test("Sehr langer Film: höchstens bis zum kleinsten Maßstab")
    func langerFilm() {
        #expect(Self.start(filmMs: 600_000, zeigerMs: 0).punkteJeSekunde == SchnittMassstab.kleinst)
    }
}

@Suite("SL: Take im Dreh und im Schnitt")
struct SLTakeWortTests {
    @Test("Bereit nennt den Take der nächsten Aufnahme ausdrücklich als nächsten; im Bild und bei der Aufnahme nur den Take")
    func naechsterTake() {
        let bereit = InfoTake(nummer: 3, vorhandene: 2, aufnahme: false, imBild: false)
        #expect(bereit.stand == "Als Nächstes Take 3")
        #expect(!bereit.stand.contains(":"))
        let imBild = InfoTake(nummer: 2, vorhandene: 2, aufnahme: false, imBild: true)
        #expect(imBild.stand == "Take 2")
        let aufnahme = InfoTake(nummer: 3, vorhandene: 2, aufnahme: true, imBild: false)
        #expect(aufnahme.stand == "Take 3")
        let leer = InfoTake(nummer: 1, vorhandene: 0, aufnahme: false, imBild: false)
        #expect(leer.stand == Titelkarte.nochNichtGedreht)
    }
}
