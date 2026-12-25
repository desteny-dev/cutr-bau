import Foundation
import Testing
@testable import DrehKern

/// Auftrag FP: Drehen auf dem gemeinsamen Film-Bildschirm. Die Regeln der Seite (`FilmSitzung`, `FilmSeite.bauen`), Fehler mit Lösung
/// (`FilmProblem`) und die Brücke Plan ↔ Film (`FilmBruecke`). Der Plan hier ist erfunden: zwei Kapitel mit je vier Szenen = 8 Stücke.
@Suite("FP Film-Seite drehen")
struct FPTests {
    // MARK: Hilfen

    struct Acht {
        var video: Video
        var plan: Plan
        var stuecke: [Kennung] { plan.abschnitte.flatMap { $0.teile.map(\.id) } }
        func stueck(_ nummer: Int) -> Kennung { stuecke[nummer - 1] }
    }

    static func acht() throws -> Acht {
        let video = try FS1Tests.beispiel().video
        func szene(_ name: String) -> Teil {
            Teil(titel: name, art: .sprechen, text: ["Erster Satz von " + name + ".", "Zweiter Satz von " + name + "."])
        }
        let plan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Anfang", farbe: 1, zielDauerMs: 30_000, teile: ["Eins", "Zwei", "Drei", "Vier"].map(szene)),
            Abschnitt(titel: "Ende", farbe: 2, zielDauerMs: 30_000, teile: ["Fünf", "Sechs", "Sieben", "Acht"].map(szene)),
        ])
        return Acht(video: video, plan: plan)
    }

    static func gedreht(_ ids: [Kennung], takes: [Kennung: Int] = [:]) -> FilmTakeStand {
        var hoechster: [Kennung: Int] = [:]
        for id in ids { hoechster[id] = takes[id] ?? 1 }
        return FilmTakeStand(gedreht: Set(ids), hoechsterTake: hoechster)
    }

    static func eingabe(_ a: Acht, _ sitzung: FilmSitzung, stand: FilmTakeStand, phase: SteuerungsPhase? = .bereit,
                        kamera: FilmKameraLage = .bereit, geraete: [AufnahmeGeraet] = [], live: FilmLive? = nil) -> FilmSeitenEingabe {
        FilmSeitenEingabe(plan: a.plan, video: a.video, tempo: nil, stand: stand, sitzung: sitzung, phase: phase, live: live,
                          kamera: kamera, geraete: geraete)
    }

    static func szenenZeile(_ stand: FilmSeitenStand) -> [FilmReiheStueck] {
        stand.reihe.zeilen.first { $0.first?.ebene == .szene } ?? []
    }

    // MARK: Das Beispiel des Auftrags

    /// 1. Video mit 8 Stücken öffnen: der Zeiger steht auf dem ersten ungedrehten. 2. Drei Stücke aufnehmen, Stopp: drei gefüllt, der
    /// Zeiger auf dem 4. 3. Das 2. antippen, abspielen, neu aufnehmen. 4. Zu Schnitt: der Film steht genau an dieser Stelle.
    @Test func beispielDesAuftrags() throws {
        let a = try FPTests.acht()
        let raster = SpannenRaster.bauen(plan: a.plan, tempo: nil)
        func anfang(_ nummer: Int) throws -> Int { try #require(raster.stellen(von: a.stueck(nummer))).lowerBound }
        func ms(_ nummer: Int) throws -> Int { raster.einheiten[try anfang(nummer)].vonMs }

        // 1. Öffnen: Stück 1 ist offen, der Zeiger steht an seinem Anfang.
        var stand = FilmTakeStand()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: stand)
        #expect(sitzung.spanne?.bereiche == [a.stueck(1)])
        #expect(sitzung.zeigerMs == (try ms(1)))
        #expect(sitzung.bereichAmZeiger == a.stueck(1))
        var seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: stand))
        #expect(seite.leiste == FilmLeiste(mitte: [.aufnahme]))
        #expect(seite.bild == .kamera)
        #expect(seite.standWort == "bereit · Stück 1 · Take 1")

        // 2. Aufnahme: sie beginnt am Zeiger und läuft „ab hier“ weiter (die Steuerung stoppt nie von selbst).
        let startWert = sitzung.aufnahmeBeginnt(stand: stand)
        let start = try #require(startWert)
        #expect(start.bereichId == a.stueck(1))
        #expect(sitzung.nachdreh == false)
        seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: stand, phase: .aufnahme))
        #expect(seite.mitte == .stopp)
        #expect(seite.leiste == FilmLeiste(links: .nochmal, mitte: [.stopp], rechts: .weiter))
        #expect(seite.schalterFrei == false)
        // Drei Stücke gedreht, Stopp: drei gefüllt, der Zeiger auf dem 4.
        stand = Self.gedreht([a.stueck(1), a.stueck(2), a.stueck(3)])
        sitzung.nachStopp(stand: stand)
        #expect(sitzung.spanne?.bereiche == [a.stueck(4)])
        #expect(sitzung.zeigerMs == (try ms(4)))
        #expect(sitzung.letzte?.bereiche == [a.stueck(1)])
        seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: stand, phase: .pause))
        #expect(Self.szenenZeile(seite).map(\.gedreht) == [true, true, true, false, false, false, false, false])
        #expect(Self.szenenZeile(seite).map(\.gewaehlt) == [false, false, false, true, false, false, false, false])
        // Nach Stopp: Abspielen · Aufnahme.
        #expect(seite.leiste == FilmLeiste(links: .abspielen, mitte: [.aufnahme]))
        #expect(seite.bild == .kamera)

        // 3. Das 2. Stück antippen: die nächste Aufnahme dreht es, der Zeiger steht an seinem Anfang.
        sitzung.antippen(a.stueck(2))
        #expect(sitzung.spanne?.bereiche == [a.stueck(2)])
        #expect(sitzung.zeigerMs == (try ms(2)))
        #expect(sitzung.letzte == nil)
        seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: stand, phase: .pause))
        #expect(seite.leiste == FilmLeiste(links: .abspielen, mitte: [.aufnahme]))
        // Abspielen: das Bild zeigt den Film des 2. Stücks.
        sitzung.abspielen(filmAmZeiger: true)
        seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: stand, phase: .pause))
        #expect(seite.bild == .film)
        #expect(seite.info.take.imBild == true)
        // Neu aufnehmen: ein Nachdreh; nach Stopp bleibt alles beim 2. Stück (Take 2).
        let nochmalWert = sitzung.aufnahmeBeginnt(stand: stand)
        let nochmal = try #require(nochmalWert)
        #expect(nochmal.bereichId == a.stueck(2))
        #expect(sitzung.nachdreh)
        stand = Self.gedreht([a.stueck(1), a.stueck(2), a.stueck(3)], takes: [a.stueck(2): 2])
        sitzung.nachStopp(stand: stand)
        #expect(sitzung.spanne?.bereiche == [a.stueck(2)])
        let zeiger = sitzung.zeigerMs
        #expect(zeiger == (try ms(2)))

        // 4. Zu Schnitt: Zeiger und Spanne bleiben; das Bild zeigt den Film an dieser Stelle.
        sitzung.modusWechseln(.schnitt)
        #expect(sitzung.zeigerMs == zeiger)
        seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: stand, phase: .pause))
        #expect(seite.modus == .schnitt)
        #expect(seite.bild == .film)
        #expect(seite.text == nil)
        #expect(seite.info.form == .zeile)
        // Im Rohschnitt liegen die Stücke 1–3 hintereinander; der Zeiger zeigt im Film auf den Anfang des 2.
        let film = Self.film(a, gedreht: [1, 2, 3])
        let imFilm = try #require(FilmBruecke.filmMs(planMs: zeiger, plan: a.plan, tempo: nil, film: film))
        #expect(imFilm == film.stuecke[1].filmVonMs)
        #expect(FilmBruecke.planMs(filmMs: imFilm, plan: a.plan, tempo: nil, film: film) == zeiger)
    }

    /// Ein Rohschnitt mit diesen Stücken (Nummern ab 1), je 4 s, hintereinander.
    static func film(_ a: Acht, gedreht nummern: [Int]) -> Film {
        let laenge = 4_000
        let stuecke = nummern.enumerated().map { stelle, nummer in
            FilmStueck(teilId: a.stueck(nummer), abschnittId: a.plan.abschnitte[(nummer - 1) / 4].id, kamera: .a,
                       filmVonMs: stelle * laenge, filmBisMs: (stelle + 1) * laenge, bild: nil, ton: nil)
        }
        return Film(dauerMs: nummern.count * laenge, stuecke: stuecke)
    }

    // MARK: Sitzung

    @Test func nochmalNimmtDasZuletztGedrehteWiederAuf() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let ohneLetzte = sitzung.nochmal(stand: FilmTakeStand())
        #expect(ohneLetzte == nil)
        sitzung.aufnahmeBeginnt(stand: FilmTakeStand())
        let stand = Self.gedreht([a.stueck(1)])
        sitzung.nachStopp(stand: stand)
        #expect(sitzung.spanne?.bereiche == [a.stueck(2)])
        let startWert = sitzung.nochmal(stand: stand)
        let start = try #require(startWert)
        #expect(start.bereichId == a.stueck(1))
        #expect(sitzung.spanne?.bereiche == [a.stueck(1)])
        #expect(sitzung.nachdreh)
        // Nach dem Nachdreh bleibt die Spanne bei Stück 1.
        sitzung.nachStopp(stand: Self.gedreht([a.stueck(1)], takes: [a.stueck(1): 2]))
        #expect(sitzung.spanne?.bereiche == [a.stueck(1)])
    }

    @Test func weitereTippsLassenDieSpanneWachsen() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        sitzung.antippen(a.stueck(2))
        sitzung.antippen(a.stueck(4))
        #expect(sitzung.spanne?.bereiche == [a.stueck(2), a.stueck(3), a.stueck(4)])
        let startWert = sitzung.aufnahmeBeginnt(stand: FilmTakeStand())
        let start = try #require(startWert)
        #expect(start.bereichId == a.stueck(2))
        #expect(start.bisBereichId == a.stueck(4))
        #expect(sitzung.zeigerMs == sitzung.spanne?.vonMs)
    }

    @Test func strichZiehenSetztDenZeigerAnDenAnfang() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let raster = try #require(sitzung.spanne?.raster)
        let ziel = try #require(raster.stellen(von: a.stueck(3)))
        sitzung.strichZiehen(.bis, zuMs: raster.einheiten[ziel.upperBound].bisMs)
        #expect(sitzung.spanne?.bereiche == [a.stueck(1), a.stueck(2), a.stueck(3)])
        sitzung.zeigerZiehen(zuMs: raster.einheiten[ziel.lowerBound].vonMs)
        #expect(sitzung.siehtFilm)
        sitzung.strichZiehen(.von, zuMs: raster.einheiten[ziel.lowerBound].vonMs)
        #expect(sitzung.spanne?.bereiche == [a.stueck(3)])
        #expect(sitzung.siehtFilm == false)
        #expect(sitzung.zeigerMs == sitzung.spanne?.vonMs)
    }

    @Test func zeigerZiehenHeisstAnsehenUndBleibtImVideo() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let ende = try #require(sitzung.spanne?.raster.einheiten.last?.bisMs)
        sitzung.zeigerZiehen(zuMs: ende + 50_000)
        #expect(sitzung.zeigerMs == ende)
        sitzung.zeigerZiehen(zuMs: -5)
        #expect(sitzung.zeigerMs == 0)
        #expect(sitzung.siehtFilm)
        // Ohne Take am Zeiger: die Titelkarte.
        let seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(seite.bild == .titelkarte)
        #expect(seite.titelkarte?.titel == "Eins")
        sitzung.zurKamera()
        #expect(sitzung.siehtFilm == false)
        #expect(FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand())).bild == .kamera)
    }

    @Test func abspielenNachStoppSpringtZumEbenGedrehten() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let anfang = sitzung.zeigerMs
        sitzung.aufnahmeBeginnt(stand: FilmTakeStand())
        sitzung.nachStopp(stand: Self.gedreht([a.stueck(1)]))
        #expect(sitzung.zeigerMs != anfang)
        sitzung.abspielen(filmAmZeiger: false)
        #expect(sitzung.zeigerMs == anfang)
        #expect(sitzung.siehtFilm)
    }

    @Test func modusWechselnLaesstZeigerUndSpanne() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        sitzung.antippen(a.stueck(5))
        let vorher = sitzung
        sitzung.modusWechseln(.schnitt)
        sitzung.modusWechseln(.dreh)
        #expect(sitzung == vorher)
    }

    // MARK: Was die Seite zeigt

    @Test func derGrosseKnopfIstNieTot() {
        for phase in FS1Tests.allePhasen {
            for kamera in FilmKameraLage.allCases {
                for vorgemerkt in [false, true] {
                    let mitte = FilmSeite.mitte(phase: phase, kamera: kamera, vorgemerkt: vorgemerkt)
                    if FilmLeiste.laeuft(phase) {
                        #expect(mitte == .stopp)
                    } else if kamera == .startet {
                        #expect(mitte == (vorgemerkt ? .vorgemerkt : .kameraStartet))
                    } else {
                        #expect(mitte == .aufnahme)
                    }
                }
            }
        }
        #expect(FilmSeite.mitteTippen(.aufnahme) == .befehl(.aufnahme))
        #expect(FilmSeite.mitteTippen(.stopp) == .befehl(.stopp))
        #expect(FilmSeite.mitteTippen(.kameraStartet) == .vormerken)
        #expect(FilmSeite.mitteTippen(.vorgemerkt) == .vormerkungAufheben)
    }

    @Test func vormerkenWaehrendDieKameraStartet() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        var seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand(), phase: nil, kamera: .startet))
        #expect(seite.mitte == .kameraStartet)
        sitzung.vormerken()
        seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand(), phase: nil, kamera: .startet))
        #expect(seite.mitte == .vorgemerkt)
        sitzung.aufnahmeBeginnt(stand: FilmTakeStand())
        #expect(sitzung.vorgemerkt == false)
        sitzung.vormerken()
        sitzung.vormerkungAufheben()
        #expect(sitzung.vorgemerkt == false)
    }

    @Test func kameraWahlNurBeiMehrerenKameras() {
        let a = AufnahmeGeraet(buchstabe: .a, name: "iPhone", istRegie: true, stand: .bereit, zustand: nil, bildGewaehlt: true)
        let b = AufnahmeGeraet(buchstabe: .b, name: "Zweites", istRegie: false, stand: .verbindet, zustand: nil, bildGewaehlt: false)
        #expect(FilmSeite.kameraWahl([a], bild: .a).isEmpty)
        let wahl = FilmSeite.kameraWahl([a, b], bild: .b)
        #expect(wahl.map(\.text) == ["A", "B"])
        #expect(wahl.map(\.stand) == [.bereit, .verbindet])
        #expect(wahl.map(\.gewaehlt) == [false, true])
    }

    @Test func zweiIPhones() throws {
        let a = try FPTests.acht()
        let regie = AufnahmeGeraet(buchstabe: .a, name: "iPhone", istRegie: true, stand: .bereit, zustand: nil, bildGewaehlt: true)
        let zweites = AufnahmeGeraet(buchstabe: .b, name: "Zweites", istRegie: false, stand: .weg, zustand: nil, bildGewaehlt: false)
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand(), geraete: [regie, zweites]))
        #expect(seite.kameraWahl.count == 2)
        // Warnungen nur, wenn es welche gibt: Das zweite iPhone ist weg.
        #expect(seite.warnungen.map(\.art) == [.verbindung])
        let alleda = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand(), geraete: [regie]))
        #expect(alleda.warnungen.isEmpty)
        #expect(alleda.kameraWahl.isEmpty)
    }

    @Test func textMitRoterLinieAmEndeDerSpanne() throws {
        let a = try FPTests.acht()
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand()))
        let text = try #require(seite.text)
        let szene = a.plan.abschnitte[0].teile[0]
        #expect(text.szeneId == szene.id)
        #expect(text.zeilen == szene.text)
        #expect(text.stichworte == false)
        #expect(text.aktiv == 0)
        #expect(text.linieNach == szene.text.count - 1)
    }

    @Test func textFolgtDerStimme() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        sitzung.aufnahmeBeginnt(stand: FilmTakeStand())
        let live = FilmLive(bereichId: a.stueck(1), satz: 1, gelaufenMs: 2_500)
        let seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand(), phase: .aufnahme, live: live))
        #expect(seite.text?.aktiv == 1)
        #expect(seite.aufnahmeLaeuft)
        #expect(seite.info.dauer?.hasPrefix(DauerText.uhr(ms: 2_500)) == true)
        // Die geplante Dauer steht für sich: Die laufende Zeit daneben zählt die Seite selbst.
        let geplant = try #require(seite.info.geplant)
        #expect(seite.info.dauer?.hasSuffix(geplant) == true)
        #expect(seite.info.take.aufnahme)
    }

    @Test func textImFreienModusSindStichworte() throws {
        var a = try Self.acht()
        a.plan.abschnitte[0].teile[0].stichworte = ["Hallo", "Thema"]
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        var e = Self.eingabe(a, sitzung, stand: FilmTakeStand())
        e.textModus = .frei
        let text = try #require(FilmSeite.bauen(e).text)
        #expect(text.stichworte)
        #expect(text.zeilen == ["Hallo", "Thema"])
        #expect(text.linieNach == nil)
    }

    @Test func infoVorDemErstenTake() throws {
        let a = try FPTests.acht()
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand()))
        // Nachtrag FP2: Noch kein Take – dasselbe Wort wie auf der Titelkarte.
        #expect(seite.info.take.stand == Titelkarte.nochNichtGedreht)
        #expect(seite.info.take.text == "Take 1")
        #expect(seite.info.name == "Eins")
        #expect(seite.info.artSymbol != nil)
        #expect(seite.info.geplant == seite.info.dauer)
    }

    @Test func reiheHatKapitelUndSzenen() throws {
        let a = try FPTests.acht()
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let seite = FilmSeite.bauen(Self.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(seite.reihe.zeilen.count == 2)
        #expect(seite.reihe.zeilen[0].map(\.kurz) == ["1", "2"])
        #expect(seite.reihe.zeilen[1].map(\.kurz) == ["1.1", "1.2", "1.3", "1.4", "2.1", "2.2", "2.3", "2.4"])
        #expect(seite.reihe.zeilen[1].map(\.farbe) == [1, 1, 1, 1, 2, 2, 2, 2])
        #expect(seite.reihe.spanneVonMs == sitzung.spanne?.vonMs)
        #expect(seite.reihe.spanneBisMs == sitzung.spanne?.bisMs)
        #expect(seite.reihe.zeilen[0].last?.bisMs == seite.reihe.gesamtMs)
    }

    @Test func reiheMitAbschnitten() throws {
        let b = try FS1Tests.beispiel()
        // Auftrag DR: Abschnitte stehen bei jeder Szene, auch ohne sie anzutippen.
        let sitzung = FilmSitzung(plan: b.plan, tempo: nil, stand: FilmTakeStand())
        let e = FilmSeitenEingabe(plan: b.plan, video: b.video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung)
        let seite = FilmSeite.bauen(e)
        try #require(seite.reihe.zeilen.count == 3)
        let ids = [b.abschnittA.id, b.abschnittB.id, b.abschnittC.id]
        let abschnitte = seite.reihe.zeilen[2].filter { ids.contains($0.id) }
        #expect(abschnitte.map(\.kurz) == ["a", "b", "c"])
        #expect(abschnitte.map(\.id) == ids)
    }

    // MARK: Ohne Plan

    @Test func ohnePlanKeineLeerenZonen() throws {
        let a = try FPTests.acht()
        let sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        #expect(sitzung.spanne == nil)
        #expect(sitzung.bereichAmZeiger == nil)
        let leer = FilmSeitenEingabe(plan: nil, video: a.video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung)
        var seite = FilmSeite.bauen(leer)
        // Auftrag DR: Statt einer Info-Zone zum Plan der Name des Videos und das nächste Stück.
        #expect(seite.info.ebene == .video)
        #expect(seite.info.name == InfoZone.eineZeile(a.video.titel))
        #expect(seite.info.ueber == InfoZone.nochNichtsGedreht)
        #expect(seite.info.take.text == "Stück 1")
        #expect(seite.neu.isEmpty)
        #expect(seite.text == nil)
        #expect(seite.reihe.istLeer)
        #expect(seite.leiste == FilmLeiste(mitte: [.aufnahme]))
        // Stücke gibt es: Abspielen · Aufnahme; die Reihe zeigt sie mit Namen, oben steht, wie viel schon da ist.
        var e = leer
        e.freiStuecke = [FilmFreiStueck(id: Kennung(), dauerMs: 3_000), FilmFreiStueck(id: Kennung(), dauerMs: 2_000)]
        seite = FilmSeite.bauen(e)
        #expect(seite.leiste == FilmLeiste(links: .abspielen, mitte: [.aufnahme]))
        #expect(seite.info.ueber == "2 Stücke · 0:05")
        #expect(seite.info.take.text == "Stück 3")
        #expect(seite.reihe.zeilen.first?.map(\.name) == ["Stück 1", "Stück 2"])
        // Das eine Stück; das zweite entsteht gerade (es liegt schon im Plan, hat aber noch keine Länge).
        var laeuft = leer
        let neues = Kennung()
        laeuft.freiStuecke = [FilmFreiStueck(id: Kennung(), dauerMs: 3_000), FilmFreiStueck(id: neues, dauerMs: 0)]
        laeuft.phase = .aufnahme
        laeuft.live = FilmLive(bereichId: neues, satz: nil, gelaufenMs: 1_000)
        let imLauf = FilmSeite.bauen(laeuft)
        #expect(imLauf.info.ueber == "1 Stück · 0:03")
        #expect(imLauf.info.take.text == "Stück 2")
        #expect(imLauf.info.take.aufnahme)
        #expect(seite.reihe.zeilen.first?.last?.bisMs == seite.reihe.gesamtMs)
        // Stichworte mit dem Stift: dann erscheint die Text-Zone.
        e.freiStichworte = ["Begrüßung", " "]
        #expect(FilmSeite.bauen(e).text?.zeilen == ["Begrüßung"])
    }

    /// Auftrag DN: Vor der ersten Aufnahme hat der Ersatz-Plan schon eine leere Szene. Sie ist kein Stück.
    @Test func losfilmenBeginntMitStueckEins() throws {
        let a = try FPTests.acht()
        let plan = OhnePlanDrehen.planFuerDreh(gespeichert: nil, video: a.video)
        let stuecke = FilmSeite.losStuecke(plan: plan, takes: [])
        #expect(stuecke.count == 1)
        let sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        var e = FilmSeitenEingabe(plan: nil, video: a.video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung, freiStuecke: stuecke)
        let vorher = FilmSeite.bauen(e)
        #expect(vorher.info.take.text == "Stück 1")
        #expect(vorher.info.ueber == InfoZone.nochNichtsGedreht)
        #expect(vorher.standWort == "bereit · Stück 1")
        #expect(vorher.leiste == FilmLeiste(mitte: [.aufnahme]))
        #expect(vorher.reihe.istLeer)
        #expect(vorher.reihe.stueckWort == "Stücke 0 · gewählt keins · gedreht 0")
        #expect(FilmSeite.spielStelle(sitzung, takes: [], stuecke: stuecke) == nil)
        // Die Aufnahme füllt genau diese Szene: Sie ist Stück 1.
        e.phase = .aufnahme
        e.live = FilmLive(bereichId: stuecke[0].id, satz: nil, gelaufenMs: 0)
        let imLauf = FilmSeite.bauen(e)
        #expect(imLauf.info.take.text == "Stück 1")
        #expect(imLauf.reihe.zeilen.first?.count == 1)
        // Danach kommt Stück 2, und es gibt etwas abzuspielen.
        e.phase = .pause
        e.live = nil
        e.freiStuecke[0].dauerMs = 3_000
        let danach = FilmSeite.bauen(e)
        #expect(danach.info.take.text == "Stück 2")
        #expect(danach.leiste == FilmLeiste(links: .abspielen, mitte: [.aufnahme]))
    }

    @Test func ohnePlanStueckAntippenHeisstAnsehen() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        let stueck = FilmFreiStueck(id: Kennung(), dauerMs: 3_000)
        sitzung.stueckAntippen(stueck.id, stuecke: [stueck])
        let e = FilmSeitenEingabe(plan: nil, video: a.video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung, phase: .pause,
                                  freiStuecke: [stueck])
        let seite = FilmSeite.bauen(e)
        #expect(seite.bild == .film)
        #expect(seite.reihe.zeilen.first?.first?.gewaehlt == true)
        // Aufnahme: das nächste Stück; das Bild zeigt wieder die Kamera.
        let ohnePlanStart = sitzung.aufnahmeBeginnt(stand: FilmTakeStand())
        #expect(ohnePlanStart == nil)
        #expect(sitzung.stueck == nil)
        #expect(sitzung.siehtFilm == false)
    }

    // MARK: Leiste nach Stopp

    @Test func leisteNachStopp() {
        #expect(FilmLeiste.fuer(modus: .dreh, phase: .pause, filmAmZeiger: true, spielt: false)
            == FilmLeiste(links: .abspielen, mitte: [.aufnahme]))
        // Auftrag DR: Nochmal steht nur während der Aufnahme da (die laufende Aufnahme neu beginnen).
        #expect(FilmLeiste.fuer(modus: .dreh, phase: .aufnahme, filmAmZeiger: true, spielt: false)
            == FilmLeiste(links: .nochmal, mitte: [.stopp], rechts: .weiter))
        #expect(FilmLeiste.befehl(.nochmal, phase: .pause) == .nochmalLetzte)
        #expect(FilmLeiste.befehl(.nochmal, phase: nil) == .nochmalLetzte)
        #expect(FilmLeiste.befehl(.nochmal, phase: .aufnahme) == .steuerung(.nochmal))
    }

    @Test func jederKnopfWirkt() {
        for modus in FilmModus.allCases {
            for phase in FS1Tests.allePhasen {
                for film in [false, true] {
                    let leiste = FilmLeiste.fuer(modus: modus, phase: phase, filmAmZeiger: film, spielt: false)
                    for knopf in leiste.knoepfe {
                        let befehl = FilmLeiste.befehl(knopf, phase: phase)
                        #expect(befehl != .keiner && befehl != .steuerung(.keiner), "\(modus) \(String(describing: phase)) \(knopf)")
                    }
                }
            }
        }
    }

    // MARK: Fehler mit Lösung

    @Test func fehlerMitLoesung() {
        #expect(FilmProblem.aus(KameraFehlerMeldung.keineKamera)?.loesung == .einstellungen)
        #expect(FilmProblem.aus(ZuhoererFehler.keineErlaubnis)?.loesung == .einstellungen)
        #expect(FilmProblem.aus(ZuhoererFehler.spracheFehlt("de-DE"))?.loesung == .verstanden)
        #expect(FilmProblem.aus(KameraFehlerMeldung.sonstiges("Kaputt."))
            == FilmProblem(satz: "Kaputt.", loesung: .nochmalVersuchen))
        #expect(FilmProblem.aus(DrehFehler.keineTeile) == nil)
        #expect(FilmProblem.aus(SteuerungsFehler.beschaeftigt) == nil)
        // Nach einem Absturz: ein Satz, der nur bestätigt wird (nichts zu beheben).
        #expect(FilmProblem.wiederaufgenommen.loesung == .verstanden)
        #expect(FilmProblem.filmNichtDa.loesung == .verstanden)
        #expect(FilmLoesung.allCases.allSatisfy { !$0.wort.isEmpty })
        #expect(FilmProblem.satz(ZuhoererFehler.keineErlaubnis) == "Mikrofon oder Spracherkennung sind nicht erlaubt.")
    }

    @Test func fehlerAufDerSeite() throws {
        let a = try FPTests.acht()
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        var e = Self.eingabe(a, sitzung, stand: FilmTakeStand(), phase: nil, kamera: .fehlt)
        e.problem = FilmProblem.kameraKommtNicht
        let seite = FilmSeite.bauen(e)
        #expect(seite.problem?.loesung == .nochmalVersuchen)
        #expect(seite.mitte == .aufnahme)
    }

    // MARK: Brücke Plan ↔ Film

    @Test func brueckeRechnetInnerhalbDerSzeneGleichmaessig() throws {
        let a = try FPTests.acht()
        let film = Self.film(a, gedreht: [1, 2, 3])
        let g = PlanGliederung.bauen(plan: a.plan, tempo: nil)
        let zwei = try #require(g.szene(a.stueck(2)))
        let mitte = zwei.vonMs + zwei.dauerMs / 2
        let imFilm = try #require(FilmBruecke.filmMs(planMs: mitte, plan: a.plan, tempo: nil, film: film))
        let stueck = film.stuecke[1]
        #expect(imFilm > stueck.filmVonMs)
        #expect(imFilm < stueck.filmBisMs)
        let zurueck = try #require(FilmBruecke.planMs(filmMs: imFilm, plan: a.plan, tempo: nil, film: film))
        #expect(abs(zurueck - mitte) <= 1)
    }

    @Test func brueckeOhneSzeneImFilm() throws {
        let a = try FPTests.acht()
        let film = Self.film(a, gedreht: [1, 3])
        let g = PlanGliederung.bauen(plan: a.plan, tempo: nil)
        let zwei = try #require(g.szene(a.stueck(2)))
        #expect(FilmBruecke.filmMs(planMs: zwei.vonMs, plan: a.plan, tempo: nil, film: film) == nil)
        #expect(FilmBruecke.planMs(filmMs: 0, plan: a.plan, tempo: nil, film: Film(dauerMs: 0, stuecke: [])) == nil)
    }
}

@Suite("FP Zonen der Film-Seite")
struct FPZonenTests {
    @Test func ohnePlanJedesStueckMitSeinemLetztenTake() throws {
        let video = try FS1Tests.beispiel().video
        let plan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Frei", farbe: 1, zielDauerMs: 0, teile: ["Stück 1", "Stück 2", "Stück 3"].map {
                Teil(titel: $0, art: .sprechen)
            }),
        ])
        let teile = plan.alleTeile.map(\.id)
        let dreh = Kennung()
        func take(_ teil: Kennung, bis: Int, nummer: Int) -> Take {
            Take(teilId: teil, drehId: dreh, clip: nummer, clipStartMs: 0, vonMs: 0, bisMs: bis, urteil: nil, sicher: true,
                 nummer: nummer)
        }
        // Stück 1 zweimal (Nochmal), Stück 3 einmal, Stück 2 wird gerade aufgenommen.
        let takes = [take(teile[0], bis: 3000, nummer: 1), take(teile[2], bis: 4000, nummer: 1), take(teile[0], bis: 5000, nummer: 2)]
        let stuecke = FilmSeite.losStuecke(plan: plan, takes: takes)
        let ids = stuecke.map { $0.id }
        let dauern = stuecke.map { $0.dauerMs }
        #expect(ids == teile)
        #expect(dauern == [5000, 0, 4000])
        #expect(FilmSeite.stueckTake(teile[0], takes: takes)?.nummer == 2)
        #expect(FilmSeite.stueckTake(teile[1], takes: takes) == nil)
        #expect(FilmSeite.takeStand(plan: nil, tempo: nil, drehs: []) == FilmTakeStand())
    }

    @Test func takesBlattZeigtDenBereichAmZeiger() throws {
        let a = try FPTests.acht()
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let dreh = Kennung()
        func take(_ teil: Kennung, nummer: Int) -> Take {
            Take(teilId: teil, drehId: dreh, clip: nummer, clipStartMs: 0, vonMs: 0, bisMs: 12_000, urteil: .gut, sicher: true,
                 nummer: nummer)
        }
        let takes = [take(a.stueck(1), nummer: 1), take(a.stueck(2), nummer: 1), take(a.stueck(1), nummer: 2)]
        let blatt = FilmSeite.takesAmZeiger(sitzung, takes: takes)
        let nummern = blatt.map { $0.nummer }
        #expect(nummern == [1, 2])
        #expect(blatt.allSatisfy { $0.teilId == a.stueck(1) })
        let erster = try #require(blatt.first)
        #expect(FilmSeite.takeTitel(erster) == "Take 1")
        #expect(FilmSeite.takeDauer(erster) == DauerText.uhr(ms: 12_000))
        // Abspielen zeigt den letzten guten Take am Zeiger; ist keiner gut, den letzten.
        #expect(FilmSeite.spielTake(sitzung, takes: takes)?.nummer == 2)
        var schlecht = take(a.stueck(1), nummer: 3)
        schlecht.urteil = .abgebrochen
        let mitSchlechtem = takes + [schlecht]
        #expect(FilmSeite.spielTake(sitzung, takes: mitSchlechtem)?.nummer == 2)
        schlecht.urteil = nil
        let nurOffen = [schlecht]
        #expect(FilmSeite.spielTake(sitzung, takes: nurOffen)?.nummer == 3)
        #expect(FilmSeite.spielTake(sitzung, takes: []) == nil)
    }

    @Test func merkerUeberlebtNeustart() throws {
        let merker = FilmMerker(textFaktor: 1.4, kameraSeite: .hinten, griffe: DrehGriffe(bild: 0.5, timeline: 120),
                                bildHilfen: [.gitter])
        let wieder = FilmMerker.lesen(merker.daten)
        #expect(wieder == merker)
        // Nichts gespeichert oder kaputt: Standard.
        #expect(FilmMerker.lesen(nil) == FilmMerker())
        #expect(FilmMerker.lesen(Data("kaputt".utf8)) == FilmMerker())
        // Gespeichert vor Auftrag DR (drei Stufen, drei Zonen) und eine unbekannte Bildhilfe: Was passt, bleibt.
        let alt = Data(#"{"schriftStufe":0,"kameraSeite":"hinten","bildHilfen":["gitter","neu"],"zonen":{"bild":400,"text":1,"timeline":9}}"#.utf8)
        let gelesen = FilmMerker.lesen(alt)
        #expect(gelesen.textFaktor < 1)
        #expect(gelesen.kameraSeite == .hinten)
        #expect(gelesen.bildHilfen == [.gitter])
        #expect(gelesen.griffe == DrehGriffe())
    }

    @Test("Zwei Finger am Text: größer und kleiner, aber nur in den Grenzen")
    func textGroesseHatGrenzen() {
        #expect(FilmMerker.textGezogen(1, um: 1.5) == 1.5)
        #expect(FilmMerker.textGezogen(2, um: 10) == FilmMerker.textGroesst)
        #expect(FilmMerker.textGezogen(1, um: 0.01) == FilmMerker.textKleinst)
        #expect(FilmMerker.textGezogen(1, um: .nan) == 1)
        #expect(FilmMerker(textFaktor: 99).textFaktor == FilmMerker.textGroesst)
    }

    @Test func standIstLesbar() {
        #expect(FilmSeite.standWort(phase: nil, gestoppt: false, stueck: 1, take: 1) == "bereit · Stück 1 · Take 1")
        #expect(FilmSeite.standWort(phase: .aufnahme, gestoppt: false, stueck: 2, take: nil) == "läuft · Stück 2")
        #expect(FilmSeite.standWort(phase: .countdown, gestoppt: true, stueck: nil, take: nil) == "läuft")
        #expect(FilmSeite.standWort(phase: .pause, gestoppt: false, stueck: 4, take: 1) == "gestoppt · Stück 4 · Take 1")
        #expect(FilmSeite.standWort(phase: .bereit, gestoppt: true, stueck: nil, take: 2) == "gestoppt · Take 2")
    }

    @Test func schubMitVierZonen() {
        let neu = ZonenSchub.gezogen(hoehen: [100, 100, 100, 100], mindest: [10, 10, 10, 10], griff: 2, um: -10_000)
        #expect(neu == [10, 10, 10, 370])
    }
}
