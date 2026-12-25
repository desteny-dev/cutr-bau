import Foundation
import Testing
@testable import DrehKern

/// Auftrag FP: der eine Film-Bildschirm mit dem Schalter Dreh | Schnitt. Jeder Zustand der Seite (vor dem Dreh, Aufnahme, danach,
/// Ansehen, Fehler, ohne Plan, zwei iPhones): welche Knöpfe da sind, wo der Zeiger nach dem Stopp steht, was die nächste Aufnahme umfasst.
/// Grundlage ist das Beispiel aus FS1 (Day 13, erfunden).
@Suite("FP Film-Seite")
struct FilmSeiteTests {
    // MARK: Hilfen

    static func beispiel() throws -> FS1Tests.Beispiel { try FS1Tests.beispiel() }

    static func alle(_ b: FS1Tests.Beispiel) -> [Kennung] { FS1Tests.raster(b).bereiche }

    static func eingabe(_ b: FS1Tests.Beispiel, _ sitzung: FilmSitzung, stand: FilmTakeStand, phase: SteuerungsPhase? = nil,
                        kamera: FilmKameraLage = .bereit, geraete: [AufnahmeGeraet] = [], live: FilmLive? = nil,
                        problem: FilmProblem? = nil, spielt: Bool = false) -> FilmSeitenEingabe {
        FilmSeitenEingabe(plan: b.plan, video: b.video, tempo: nil, stand: stand, sitzung: sitzung, phase: phase, live: live,
                          kamera: kamera, problem: problem, geraete: geraete, spielt: spielt, orte: b.orte)
    }

    static func ohnePlan(_ b: FS1Tests.Beispiel, stuecke: [FilmFreiStueck], sitzung: FilmSitzung? = nil,
                         phase: SteuerungsPhase? = nil, stichworte: [String] = []) -> FilmSeitenEingabe {
        let s = sitzung ?? FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        return FilmSeitenEingabe(plan: nil, video: b.video, tempo: nil, stand: FilmTakeStand(), sitzung: s, phase: phase,
                                 freiStuecke: stuecke, freiStichworte: stichworte)
    }

    /// Ein Take für jeden dieser Bereiche (Take-Nummer eins höher als vorher).
    static func gedreht(_ stand: FilmTakeStand, _ bereiche: [Kennung]) -> FilmTakeStand {
        var neu = stand
        for id in bereiche {
            neu.gedreht.insert(id)
            neu.hoechsterTake[id] = stand.naechsterTake(id)
        }
        return neu
    }

    static func geraet(_ b: KameraBuchstabe, _ stand: AufnahmeKameraStand = .bereit) -> AufnahmeGeraet {
        AufnahmeGeraet(buchstabe: b, name: b.rawValue, istRegie: b == .a, stand: stand, zustand: nil)
    }

    // MARK: Das Beispiel des Auftrags

    /// 8 Stücke, der Zeiger steht auf dem ersten ungedrehten. Aufnahme, drei Stücke durchreden, Stopp: drei Stücke gefüllt, der Zeiger
    /// steht auf dem vierten.
    @Test func dreiStueckeDurchredenZeigerAufDemVierten() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        try #require(alle.count >= 8)
        var stand = FilmTakeStand()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: stand)
        let raster = FS1Tests.raster(b)
        let erstes = try #require(raster.stellen(von: alle[0]))
        #expect(s.bereichAmZeiger == alle[0])
        #expect(s.zeigerMs == raster.einheiten[erstes.lowerBound].vonMs)

        let startWert = s.aufnahmeBeginnt(stand: stand)
        let start = try #require(startWert)
        #expect(start.bereichId == alle[0])
        #expect(s.nachdreh == false)
        stand = Self.gedreht(stand, Array(alle[0..<3]))
        s.nachStopp(stand: stand)

        #expect(s.spanne?.bereiche == [alle[3]])
        #expect(s.bereichAmZeiger == alle[3])
        let viertes = try #require(raster.stellen(von: alle[3]))
        #expect(s.zeigerMs == raster.einheiten[viertes.lowerBound].vonMs)
        #expect(s.letzte?.bereiche == [alle[0]])
        // Die Seite danach: Abspielen · Aufnahme · Nochmal, das Bild ist die Kamera.
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: stand, phase: .pause))
        #expect(seite.leiste == FilmLeiste(links: .abspielen, mitte: [.aufnahme], rechts: .nochmal))
        #expect(seite.bild == .kamera)
        #expect(seite.mitte == .aufnahme)
    }

    /// Das zweite antippen, abspielen, neu aufnehmen, auf Schnitt schalten: Der Film steht genau an dieser Stelle mit der neuen Aufnahme.
    @Test func zweitesNeuAufnehmenUndImSchnittFinden() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        try #require(alle.count >= 8)
        var stand = Self.gedreht(FilmTakeStand(), Array(alle[0..<3]))
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: stand)
        #expect(s.bereichAmZeiger == alle[3])

        s.antippen(alle[1])
        #expect(s.spanne?.bereiche == [alle[1]])
        let anfang = try #require(s.spanne?.vonMs)
        #expect(s.zeigerMs == anfang)
        // Abspielen: Film am Zeiger, er läuft bis ans Ende des Gewählten und springt dann zurück zur Kamera.
        s.abspielen(filmAmZeiger: true)
        #expect(s.siehtFilm)
        let ende = try #require(s.spielBisMs)
        #expect(ende == s.spanne?.bisMs)
        #expect(FilmSeite.bauen(Self.eingabe(b, s, stand: stand, spielt: true)).bild == .film)
        s.abspielenEndet(beiMs: ende)
        #expect(s.siehtFilm == false)
        #expect(s.zeigerMs == anfang)

        // Neu aufnehmen: genau das zweite, als Nachdreh.
        let startWert = s.aufnahmeBeginnt(stand: stand)
        let start = try #require(startWert)
        #expect(start.bereichId == alle[1])
        #expect(start.bisBereichId == nil)
        #expect(s.nachdreh)
        stand = Self.gedreht(stand, [alle[1]])
        s.nachStopp(stand: stand)
        #expect(s.spanne?.bereiche == [alle[1]])
        #expect(s.zeigerMs == anfang)

        // Auf Schnitt: Zeiger und Spanne bleiben; der Film steht an der Stelle des zweiten.
        s.modusWechseln(.schnitt)
        #expect(s.zeigerMs == anfang)
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: stand))
        #expect(seite.modus == .schnitt)
        #expect(seite.bild == .film)
        #expect(seite.text == nil)
        #expect(seite.leiste.mitte == [.take, .uebergang, .bRoll, .tempo])
    }

    // MARK: Brücke Plan ↔ Film

    @Test func brueckeFindetDieSzeneImFilmUndZurueck() throws {
        let b = try Self.beispiel()
        let zeiten = FilmBruecke.szenenZeiten(plan: b.plan, tempo: nil)
        try #require(zeiten.count >= 2)
        let erste = zeiten[0]
        let zweite = zeiten[1]
        // Im Film: die zweite Szene zuerst (umgestellt), die erste danach, verschieden lang.
        let stueckZwei = FilmStueck(teilId: zweite.id, abschnittId: Kennung(), kamera: .a, filmVonMs: 0, filmBisMs: 4_000,
                                    bild: nil, ton: nil)
        let stueckEins = FilmStueck(teilId: erste.id, abschnittId: Kennung(), kamera: .a, filmVonMs: 4_000, filmBisMs: 10_000,
                                    bild: nil, ton: nil)
        let film = Film(dauerMs: 10_000, stuecke: [stueckZwei, stueckEins])
        // Anfang der ersten Szene im Plan → Anfang ihres Stücks im Film.
        #expect(FilmBruecke.filmMs(planMs: erste.vonMs, plan: b.plan, tempo: nil, film: film) == stueckEins.filmVonMs)
        #expect(FilmBruecke.filmMs(planMs: zweite.vonMs, plan: b.plan, tempo: nil, film: film) == stueckZwei.filmVonMs)
        // Zurück: der Anfang des Stücks ist der Anfang der Szene.
        #expect(FilmBruecke.planMs(filmMs: stueckEins.filmVonMs, plan: b.plan, tempo: nil, film: film) == erste.vonMs)
        // Hin und zurück bleibt die Stelle (bis auf Rundung) gleich.
        let mitte = (zweite.vonMs + zweite.bisMs) / 2
        let imFilm = try #require(FilmBruecke.filmMs(planMs: mitte, plan: b.plan, tempo: nil, film: film))
        let zurueck = try #require(FilmBruecke.planMs(filmMs: imFilm, plan: b.plan, tempo: nil, film: film))
        #expect(abs(zurueck - mitte) <= 2)
        // Eine Szene, die im Film fehlt: keine Stelle.
        if zeiten.count >= 3 {
            #expect(FilmBruecke.filmMs(planMs: zeiten[2].vonMs, plan: b.plan, tempo: nil, film: film) == nil)
        }
        #expect(FilmBruecke.planMs(filmMs: 0, plan: b.plan, tempo: nil, film: .leer) == nil)
    }

    // MARK: Die nächste Aufnahme beginnt am Zeiger

    @Test func aufnahmeBeginntAmZeigerInDerSpanne() throws {
        let b = try Self.beispiel()
        let raster = FS1Tests.raster(b)
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        s.antippen(b.szene21.id)
        // Der Zeiger wird in Satz 4 gezogen (Abschnitt b): Die Aufnahme beginnt dort und geht bis zum Ende der Szene.
        let satz4 = try FS1Tests.einheit(raster, szene: b.szene21, satz: 4)
        s.zeigerZiehen(zuMs: satz4.vonMs + 1)
        let startWert = s.aufnahmeBeginnt(stand: FilmTakeStand())
        let start = try #require(startWert)
        #expect(start.bereichId == b.abschnittB.id)
        #expect(start.vonSatz == 4)
        #expect(start.bisBereichId == b.abschnittC.id)
        #expect(s.zeigerMs == satz4.vonMs)
        #expect(s.siehtFilm == false)
    }

    @Test func aufnahmeAusserhalbDerSpanneNimmtDenBereichAmZeiger() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        let raster = FS1Tests.raster(b)
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        #expect(s.spanne?.bereiche == [alle[0]])
        let stellen = try #require(raster.stellen(von: alle[2]))
        s.zeigerZiehen(zuMs: raster.einheiten[stellen.lowerBound].vonMs)
        let startWert = s.aufnahmeBeginnt(stand: FilmTakeStand())
        let start = try #require(startWert)
        #expect(start.bereichId == alle[2])
        #expect(s.spanne?.bereiche == [alle[2]])
    }

    @Test func zeigerHinterDemEndeAendertDieSpanneNicht() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand()))
        let vorher = spanne
        let ende = try #require(spanne.raster.einheiten.last?.bisMs)
        spanne.abZeiger(ende + 1_000)
        #expect(spanne == vorher)
    }

    @Test func angehaltenBleibtDerZeigerWoDasBildSteht() throws {
        let b = try Self.beispiel()
        let raster = FS1Tests.raster(b)
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        s.antippen(b.szene21.id)
        s.abspielen(filmAmZeiger: true)
        let satz5 = try FS1Tests.einheit(raster, szene: b.szene21, satz: 5)
        s.abspielenEndet(beiMs: satz5.vonMs)
        #expect(s.siehtFilm)
        #expect(s.zeigerMs == satz5.vonMs)
    }

    // MARK: Nochmal

    @Test func nochmalNimmtDasEbenGedrehteNeuAuf() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        var stand = FilmTakeStand()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: stand)
        let ohneLetzte = s.nochmal(stand: stand)
        #expect(ohneLetzte == nil)
        _ = s.aufnahmeBeginnt(stand: stand)
        stand = Self.gedreht(stand, [alle[0]])
        s.nachStopp(stand: stand)
        #expect(s.spanne?.bereiche == [alle[1]])
        let startWert = s.nochmal(stand: stand)
        let start = try #require(startWert)
        #expect(start.bereichId == alle[0])
        #expect(s.nachdreh)
        stand = Self.gedreht(stand, [alle[0]])
        s.nachStopp(stand: stand)
        // Nachdreh: Die Spanne bleibt beim eben Gedrehten.
        #expect(s.spanne?.bereiche == [alle[0]])
        #expect(stand.hoechsterTake[alle[0]] == 2)
    }

    @Test func nochmalImBefehlNachDemStopp() {
        #expect(FilmLeiste.befehl(.nochmal, phase: .pause) == .nochmalLetzte)
        #expect(FilmLeiste.befehl(.nochmal, phase: nil) == .nochmalLetzte)
        #expect(FilmLeiste.befehl(.nochmal, phase: .aufnahme) == .steuerung(.nochmal))
    }

    @Test func abspielenNachStoppZeigtDasEbenGedrehte() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        var stand = FilmTakeStand()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: stand)
        _ = s.aufnahmeBeginnt(stand: stand)
        stand = Self.gedreht(stand, [alle[0]])
        s.nachStopp(stand: stand)
        let letzte = try #require(s.letzte)
        // Am Zeiger (dem nächsten offenen) liegt kein Film: Abspielen springt an den Anfang des eben Gedrehten und läuft bis zu dessen Ende.
        s.abspielen(filmAmZeiger: false)
        #expect(s.zeigerMs == letzte.vonMs)
        #expect(s.spielBisMs == letzte.bisMs)
        s.abspielenEndet(beiMs: letzte.bisMs)
        #expect(s.siehtFilm == false)
        #expect(s.bereichAmZeiger == alle[1])
    }

    // MARK: Zustände der Seite

    @Test func vorDemDreh() throws {
        let b = try Self.beispiel()
        let s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand()))
        #expect(seite.modus == .dreh)
        #expect(seite.info != nil)
        #expect(seite.infoOffen == false)
        #expect(seite.bild == .kamera)
        #expect(seite.leiste == FilmLeiste(mitte: [.aufnahme]))
        #expect(seite.mitte == .aufnahme)
        #expect(seite.schalterFrei)
        #expect(seite.aufnahmeLaeuft == false)
        #expect(seite.kameraWahl.isEmpty)
        #expect(seite.warnungen.isEmpty)
        #expect(seite.problem == nil)
        #expect(seite.reihe.istLeer == false)
        #expect(seite.reihe.spanneVonMs == s.spanne?.vonMs)
        #expect(seite.reihe.zeigerMs == s.zeigerMs)
    }

    @Test func kameraStartetKnopfIstNieTot() throws {
        let b = try Self.beispiel()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let startet = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), kamera: .startet))
        #expect(startet.mitte == .kameraStartet)
        #expect(FilmSeite.mitteTippen(startet.mitte) == .vormerken)
        s.vormerken()
        let vorgemerkt = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), kamera: .startet))
        #expect(vorgemerkt.mitte == .vorgemerkt)
        #expect(FilmSeite.mitteTippen(vorgemerkt.mitte) == .vormerkungAufheben)
        // Die Kamera ist da: Der Knopf ist wieder die Aufnahme, die Vormerkung startet sie (das macht die Seite).
        #expect(FilmSeite.mitte(phase: nil, kamera: .bereit, vorgemerkt: true) == .aufnahme)
        #expect(FilmSeite.mitteTippen(.aufnahme) == .befehl(.aufnahme))
        _ = s.aufnahmeBeginnt(stand: FilmTakeStand())
        #expect(s.vorgemerkt == false)
    }

    @Test func waehrendDerAufnahme() throws {
        let b = try Self.beispiel()
        let raster = FS1Tests.raster(b)
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        s.antippen(b.szene21.id)
        _ = s.aufnahmeBeginnt(stand: FilmTakeStand())
        // Die Stimme ist bei Satz 4 (Abschnitt b): Der Zeiger folgt ihr, der Text hebt den Satz hervor.
        let live = FilmLive(bereichId: b.abschnittB.id, satz: 4, gelaufenMs: 12_000)
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), phase: .aufnahme, live: live))
        #expect(seite.leiste == FilmLeiste(links: .nochmal, mitte: [.stopp], rechts: .weiter))
        #expect(seite.mitte == .stopp)
        #expect(seite.aufnahmeLaeuft)
        #expect(seite.schalterFrei == false)
        #expect(seite.bild == .kamera)
        let satz4 = try FS1Tests.einheit(raster, szene: b.szene21, satz: 4)
        #expect(seite.reihe.zeigerMs == satz4.vonMs)
        let text = try #require(seite.text)
        #expect(text.szeneId == b.szene21.id)
        #expect(text.aktiv == 4)
        #expect(text.stichworte == false)
        // Die rote Linie steht hinter dem letzten Satz der Spanne (Satz 8), ohne Wort.
        #expect(text.linieNach == s.spanne?.bisHier?.nachSatz)
        #expect(text.linieNach == 8)
        #expect(seite.info?.take.aufnahme == true)
    }

    @Test func countdownZeigtNurStopp() throws {
        let b = try Self.beispiel()
        let s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), phase: .countdown))
        #expect(seite.leiste == FilmLeiste(mitte: [.stopp]))
        #expect(seite.mitte == .stopp)
        #expect(seite.schalterFrei == false)
    }

    @Test func ansehenOhneAufnahmeZeigtDieTitelkarte() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        let raster = FS1Tests.raster(b)
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let stellen = try #require(raster.stellen(von: alle[1]))
        s.zeigerZiehen(zuMs: raster.einheiten[stellen.lowerBound].vonMs)
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand()))
        #expect(seite.bild == .titelkarte)
        #expect(seite.titelkarte != nil)
        // Ohne Film nirgends: kein Abspielen.
        #expect(seite.leiste == FilmLeiste(mitte: [.aufnahme]))
    }

    @Test func ansehenMitAufnahmeZeigtDenFilm() throws {
        let b = try Self.beispiel()
        let alle = Self.alle(b)
        let raster = FS1Tests.raster(b)
        let stand = Self.gedreht(FilmTakeStand(), [alle[0], alle[1]])
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: stand)
        let stellen = try #require(raster.stellen(von: alle[1]))
        s.zeigerZiehen(zuMs: raster.einheiten[stellen.lowerBound].vonMs)
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: stand))
        #expect(seite.bild == .film)
        #expect(seite.titelkarte == nil)
        #expect(seite.leiste.links == .abspielen)
        let spielt = FilmSeite.bauen(Self.eingabe(b, s, stand: stand, spielt: true))
        #expect(spielt.leiste.links == .anhalten)
    }

    @Test func fehlerHatEinenSatzUndEinenKnopf() throws {
        let b = try Self.beispiel()
        let s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let problem = try #require(FilmProblem.aus(KameraFehlerMeldung.keineKamera))
        #expect(problem.loesung == .einstellungen)
        #expect(problem.satz.isEmpty == false)
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), kamera: .fehlt, problem: problem))
        #expect(seite.problem == problem)
        // Die Seite bleibt bedienbar: Aufnahme ist da (ein Tipp zeigt den Satz), Schalter und Timeline auch.
        #expect(seite.mitte == .aufnahme)
        #expect(seite.schalterFrei)
        #expect(seite.reihe.istLeer == false)
    }

    @Test func fehlerArtenUndIhreLoesung() {
        #expect(FilmProblem.aus(ZuhoererFehler.keineErlaubnis)?.loesung == .einstellungen)
        #expect(FilmProblem.aus(ZuhoererFehler.spracheFehlt("de-DE"))?.loesung == .verstanden)
        #expect(FilmProblem.aus(KameraFehlerMeldung.sonstiges("Kaputt"))?.satz == "Kaputt")
        #expect(FilmProblem.aus(KameraFehlerMeldung.sonstiges("Kaputt"))?.loesung == .nochmalVersuchen)
        #expect(FilmProblem.kameraKommtNicht.loesung == .nochmalVersuchen)
        for loesung in FilmLoesung.allCases {
            #expect(loesung.wort.isEmpty == false)
        }
    }

    @Test func zweiIPhonesZeigenDieKameraWahl() throws {
        let b = try Self.beispiel()
        let s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let geraete = [Self.geraet(.a), Self.geraet(.b, .nimmtAuf)]
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), geraete: geraete))
        #expect(seite.kameraWahl.map { $0.text } == ["A", "B"])
        #expect(seite.kameraWahl.map { $0.gewaehlt } == [true, false])
        #expect(seite.kameraWahl.map { $0.stand } == [.bereit, .nimmtAuf])
        // Ein iPhone allein: keine Wahl.
        let allein = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), geraete: [Self.geraet(.a)]))
        #expect(allein.kameraWahl.isEmpty)
    }

    @Test func warnungenNurWennEsWelcheGibt() throws {
        let b = try Self.beispiel()
        let s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let weg = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), geraete: [Self.geraet(.a), Self.geraet(.b, .weg)]))
        #expect(weg.warnungen.map { $0.art } == [.verbindung])
        let gut = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand(), geraete: [Self.geraet(.a), Self.geraet(.b)]))
        #expect(gut.warnungen.isEmpty)
    }

    // MARK: Ohne Plan

    @Test func ohnePlanKeineLeerenZonen() throws {
        let b = try Self.beispiel()
        let seite = FilmSeite.bauen(Self.ohnePlan(b, stuecke: []))
        #expect(seite.info == nil)
        #expect(seite.text == nil)
        #expect(seite.reihe.istLeer)
        #expect(seite.bild == .kamera)
        // Abspielen und Nochmal erst, wenn es ein Stück gibt.
        #expect(seite.leiste == FilmLeiste(mitte: [.aufnahme]))
    }

    @Test func ohnePlanWaechstDieReihe() throws {
        let b = try Self.beispiel()
        let eins = FilmFreiStueck(id: Kennung(), dauerMs: 3_000)
        let zwei = FilmFreiStueck(id: Kennung(), dauerMs: 5_000)
        let seite = FilmSeite.bauen(Self.ohnePlan(b, stuecke: [eins, zwei], phase: .pause))
        let zeile = try #require(seite.reihe.zeilen.first)
        #expect(zeile.map { $0.id } == [eins.id, zwei.id])
        #expect(zeile.map { $0.kurz } == ["1", "2"])
        #expect(zeile[1].vonMs == zeile[0].bisMs)
        #expect(seite.reihe.gesamtMs == zeile[1].bisMs)
        #expect(seite.leiste == FilmLeiste(links: .abspielen, mitte: [.aufnahme], rechts: .nochmal))
        #expect(seite.info == nil)
        #expect(seite.text == nil)
    }

    @Test func ohnePlanStueckAntippenHeisstAnsehen() throws {
        let b = try Self.beispiel()
        let eins = FilmFreiStueck(id: Kennung(), dauerMs: 3_000)
        var s = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        #expect(s.spanne == nil)
        let ohnePlanStart = s.aufnahmeBeginnt(stand: FilmTakeStand())
        #expect(ohnePlanStart == nil)
        s.stueckAntippen(eins.id, stuecke: [eins])
        let seite = FilmSeite.bauen(Self.ohnePlan(b, stuecke: [eins], sitzung: s))
        #expect(seite.bild == .film)
        #expect(seite.reihe.zeilen.first?.first?.gewaehlt == true)
        #expect(seite.info == nil)
    }

    @Test func ohnePlanStichworteLassenDenTextErscheinen() throws {
        let b = try Self.beispiel()
        let seite = FilmSeite.bauen(Self.ohnePlan(b, stuecke: [], stichworte: ["Begrüßung", "  "]))
        let text = try #require(seite.text)
        #expect(text.zeilen == ["Begrüßung"])
        #expect(text.stichworte)
        #expect(text.linieNach == nil)
        #expect(FilmSeite.bauen(Self.ohnePlan(b, stuecke: [], stichworte: [" "])).text == nil)
    }

    // MARK: Dreh | Schnitt

    @Test func umschaltenLaesstZeigerUndSpanne() throws {
        let b = try Self.beispiel()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        s.antippen(b.szene21.id)
        let vorher = s
        s.modusWechseln(.schnitt)
        #expect(s.zeigerMs == vorher.zeigerMs)
        #expect(s.spanne == vorher.spanne)
        s.modusWechseln(.dreh)
        #expect(s == vorher)
    }

    @Test func infoZoneKlapptAuf() throws {
        let b = try Self.beispiel()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let zu = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand()))
        #expect(zu.infoOffen == false)
        #expect(zu.infoKurz != nil)
        s.infoUmschalten()
        #expect(FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand())).infoOffen)
    }

    @Test func antippenWaehltUndErweitert() throws {
        let b = try Self.beispiel()
        var s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        s.antippen(b.abschnittB.id)
        #expect(s.spanne?.bereiche == [b.abschnittB.id])
        s.antippen(b.abschnittC.id)
        #expect(s.spanne?.bereiche == [b.abschnittB.id, b.abschnittC.id])
        #expect(s.zeigerMs == s.spanne?.vonMs)
        let seite = FilmSeite.bauen(Self.eingabe(b, s, stand: FilmTakeStand()))
        let gewaehlt = seite.reihe.zeilen.flatMap { $0 }.filter { $0.gewaehlt }.map { $0.id }
        #expect(gewaehlt.contains(b.abschnittB.id))
        #expect(gewaehlt.contains(b.abschnittC.id))
        #expect(gewaehlt.contains(b.abschnittA.id) == false)
    }

    @Test func jederKnopfAufDerSeiteWirkt() throws {
        let b = try Self.beispiel()
        let s = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        for phase in FS1Tests.allePhasen {
            for modus in FilmModus.allCases {
                var sitzung = s
                sitzung.modusWechseln(modus)
                let seite = FilmSeite.bauen(Self.eingabe(b, sitzung, stand: FilmTakeStand(), phase: phase))
                for knopf in seite.leiste.knoepfe {
                    let befehl = FilmLeiste.befehl(knopf, phase: phase)
                    #expect(befehl != .keiner && befehl != .steuerung(.keiner), "\(modus) \(String(describing: phase)) \(knopf)")
                }
            }
        }
    }
}
