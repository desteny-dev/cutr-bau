import Foundation
import Testing
@testable import DrehKern

// Rohschnitt (Auftrag S23). Kleine erfundene Drehs aus `RohschnittHilfen.swift`.
// Ein Take von 10 s bis 20 s ergibt mit Zugabe 9,7 s bis 20,3 s im Dreh = 10,6 s im Film.

@Suite("Rohschnitt: Takes und Zugabe")
struct RohschnittTakeTests {
    typealias Bau = RohBau

    @Test("Reihenfolge wie im Plan, auch wenn anders gedreht")
    func reihenfolgeWieImPlan() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1), Bau.teil(2)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(2, 1_000, 11_000, .gut),
                                                  .take(1, 12_000, 22_000, .gut), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.b, Bau.c, Bau.d]))
        #expect(r.stuecke.map(\.teilId) == [Bau.teilId(1), Bau.teilId(2)])
        #expect(r.stuecke.map(\.drehVonMs) == [11_700, 700])
        #expect(r.stuecke.map(\.filmVonMs) == [0, 10_600])
        #expect(r.dauerMs == 21_200)
    }

    @Test("Bester Take: der letzte gute")
    func besterTakeLetzterGuter() throws {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 5_000, .nochmal),
                                                  .take(1, 5_000, 15_000, .gut), .take(1, 15_000, 20_000, .abgebrochen),
                                                  .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.b, Bau.c, Bau.d]))
        let s = try #require(r.stuecke.first)
        #expect(s.take == RohschnittTake(drehId: Bau.dreh1, nummer: 2, vonMs: 5_000, bisMs: 15_000))
        #expect(r.unsicher.isEmpty)
    }

    @Test("Hand-Wahl ★ geht vor den letzten guten Take")
    func handWahl() throws {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 5_000, .gut),
                                                  .take(1, 5_000, 9_000, .gut), .bester(1, Bau.dreh1, 1_000, 9_500),
                                                  .aufnahmeEnde(10_000)])],
                            Bau.ganz([Bau.b, Bau.c, Bau.d]))
        let s = try #require(r.stuecke.first)
        #expect(s.take.nummer == 1)
        #expect(s.take.vonMs == 1_000)
        #expect(s.drehVonMs == 700)
        #expect(s.drehBisMs == 5_300)
    }

    @Test("Nachdreh ersetzt den Take aus dem ersten Dreh")
    func nachdrehErsetzt() throws {
        let erster = Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut),
                                          .zeichen(1, .nachdrehen, 21_000), .aufnahmeEnde(30_000)])
        let zweiter = Bau.dreh(Bau.dreh2, nummer: 2, art: .nachdrehen, teile: [1],
                               [.aufnahmeStart(0), .take(1, 1_000, 9_000, .gut), .aufnahmeEnde(10_000)])
        let clipZwei = Bau.clip(Bau.d, Bau.dreh2, start: 0, dauer: 10_000)
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]), [zweiter, erster], Bau.ganz([Bau.d]) + [clipZwei])
        let s = try #require(r.stuecke.first)
        #expect(s.take == RohschnittTake(drehId: Bau.dreh2, nummer: 2, vonMs: 1_000, bisMs: 9_000))
        #expect(s.drehVonMs == 700)
        #expect(s.drehBisMs == 9_300)
        #expect(s.bild.map(\.clipId) == [clipZwei.id])
        #expect(r.unsicher.isEmpty)
    }

    @Test("Zugabe: 300 ms vorn und hinten")
    func zugabe() throws {
        let r = Bau.einTake()
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == 9_700)
        #expect(s.drehBisMs == 20_300)
        #expect(s.filmVonMs == 0)
        #expect(s.filmBisMs == 10_600)
        #expect(s.take.vonMs == 10_000)
        #expect(r.dauerMs == 10_600)
    }

    @Test("Zugabe vorn höchstens bis zum Anfang des Clips")
    func zugabeClipAnfang() throws {
        let r = Bau.einTake(clips: [Bau.clip(Bau.d, start: 9_900, dauer: 50_000)])
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == 9_900)
        #expect(s.drehBisMs == 20_300)
        #expect(s.bild.count == 1)
        #expect(s.bild.first?.vonImClipMs == 0)
        #expect(s.bild.first?.bisImClipMs == 10_400)
        #expect(r.dauerMs == 10_400)
    }

    @Test("Zugabe hinten höchstens bis zum Ende des Clips")
    func zugabeClipEnde() throws {
        let r = Bau.einTake(clips: [Bau.clip(Bau.d, start: 0, dauer: 20_120)])
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == 9_700)
        #expect(s.drehBisMs == 20_120)
        #expect(s.bild.first?.bisImClipMs == 20_120)
    }

    @Test("Zugabe auch auf den Ton-Clip gekürzt; Bild jeder Kamera, die das ganze Stück hat")
    func zugabeTonClip() throws {
        let clips = [Bau.clip(Bau.b, start: 0, dauer: 100_000, genauigkeit: 8), Bau.clip(Bau.d, start: 0, dauer: 20_050)]
        let r = Bau.einTake(wunsch: .b, clips: clips)
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == 9_700)
        #expect(s.drehBisMs == 20_050)
        #expect(s.bild.map(\.kamera) == [.b, .d])
        #expect(s.ton?.kamera == .d)
        #expect(s.ton?.bisImClipMs == 20_050)
    }

    @Test("Dreh-Zeit: von den Take-Zeiten wird nichts abgezogen, die Stelle im Clip kommt aus start_dreh_ms")
    func drehZeitOhneAbzug() throws {
        let clipStart = 4_000
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(5_000), .take(1, 15_000, 25_000, .gut),
                                                  .aufnahmeEnde(40_000)])],
                            [Bau.clip(Bau.d, start: clipStart, dauer: 50_000)])
        let s = try #require(r.stuecke.first)
        let zugabe = Rohschnitt.zugabeMs
        let vorn = s.take.vonMs - zugabe
        let hinten = s.take.bisMs + zugabe
        #expect(s.take.vonMs == 15_000)
        #expect(s.drehVonMs == vorn)
        #expect(s.drehBisMs == hinten)
        let imClip = vorn - clipStart
        #expect(s.bild.first?.vonImClipMs == imClip)
    }

    @Test("Clips fürs Material zählen nicht")
    func materialClips() throws {
        let r = Bau.einTake(clips: [Bau.clip(Bau.d, start: 0, dauer: 100_000, ziel: .material)])
        let s = try #require(r.stuecke.first)
        #expect(s.bild.isEmpty)
        #expect(r.unsicher.first?.gruende.map(\.art) == [.keinBild])
    }

    @Test("Leerer Dreh: kein Stück, kein Absturz, jeder Teil mit „?“")
    func leererDreh() {
        let plan = Bau.plan([[Bau.teil(1), Bau.teil(2)]])
        let r = Bau.rechnen(plan, [Bau.dreh(Bau.dreh1, [])], [])
        #expect(r.stuecke.isEmpty)
        #expect(r.dauerMs == 0)
        #expect(r.unsicher.map(\.filmMs) == [0, 0])
        #expect(r.marker.isEmpty)
        #expect(r.jetztAktiv(filmMs: 0) == nil)
        let ohneDreh = Bau.rechnen(plan, [], [])
        #expect(ohneDreh.stuecke.isEmpty)
        #expect(ohneDreh.zahlUnsicher == 2)
    }

    @Test("Abschnitte: Lage im Film, ohne Stück Länge 0")
    func abschnitte() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)], [Bau.teil(2)], [Bau.teil(3)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut),
                                                  .take(3, 11_000, 21_000, .gut), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        #expect(r.abschnitte.map(\.abschnittId) == [Bau.abschnittId(0), Bau.abschnittId(1), Bau.abschnittId(2)])
        #expect(r.abschnitte.map(\.filmVonMs) == [0, 10_600, 10_600])
        #expect(r.abschnitte.map(\.filmBisMs) == [10_600, 10_600, 21_200])
        #expect(r.stuecke.map(\.abschnittId) == [Bau.abschnittId(0), Bau.abschnittId(2)])
    }

    @Test("Zweimal rechnen ergibt dasselbe, auch als JSON")
    func zweimalGleich() throws {
        let eingabe = try RohschnittBeispiel.eingabe()
        let eins = Rohschnitt.rechnen(eingabe)
        let zwei = Rohschnitt.rechnen(eingabe)
        #expect(eins == zwei)
        #expect(try Kodierung.schreiben(eins) == Kodierung.schreiben(zwei))
        var umgekehrt = eingabe
        umgekehrt.drehs.reverse()
        umgekehrt.clips.reverse()
        umgekehrt.geraete.reverse()
        #expect(Rohschnitt.rechnen(umgekehrt) == eins)
    }
}

@Suite("Rohschnitt: Kamera, Zoom, Ton, Dazu")
struct RohschnittKameraTests {
    typealias Bau = RohBau

    @Test("Kamera-Wunsch C, C war da: C (plan)")
    func wunschGilt() throws {
        let r = Bau.einTake(wunsch: .c)
        let s = try #require(r.stuecke.first)
        #expect(s.kamera == RohschnittKamera(buchstabe: .c, platz: "oben", grund: .plan, geraetId: Bau.c.id))
        #expect(r.unsicher.isEmpty)
    }

    @Test("Ohne Wunsch: die Haupt-Kamera (vorgabe)")
    func ohneWunsch() throws {
        let s = try #require(Bau.einTake().stuecke.first)
        #expect(s.kamera == RohschnittKamera(buchstabe: .d, platz: "vorne", grund: .vorgabe, geraetId: Bau.d.id))
    }

    @Test("Haupt-Kamera einstellbar: B")
    func hauptKameraB() throws {
        let r = Bau.einTake(haupt: .b)
        let s = try #require(r.stuecke.first)
        #expect(s.kamera == RohschnittKamera(buchstabe: .b, platz: "nah", grund: .vorgabe, geraetId: Bau.b.id))
        #expect(r.unsicher.isEmpty)
    }

    @Test("Wunsch C, C fällt aus: Haupt-Kamera D und „?“")
    func wunschFaelltAus() throws {
        let clips = [Bau.clip(Bau.c, start: 0, dauer: 15_000, genauigkeit: 8)] + Bau.ganz([Bau.b, Bau.d])
        let r = Bau.einTake(wunsch: .c, clips: clips)
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .d)
        #expect(s.kamera.grund == .ersatz)
        #expect(r.unsicher == [UnsichereStelle(teilId: Bau.teilId(1), filmMs: 0, gruende: [
            RohschnittGrund(art: .kamera, satz: "Kamera C war nicht da – D genommen."),
        ])])
        #expect(!s.bild.map(\.kamera).contains(.c))
    }

    @Test("Ohne Wunsch, Haupt-Kamera fehlt: die erste aus D, B, C")
    func hauptFehlt() throws {
        let r = Bau.einTake(clips: Bau.ganz([Bau.b, Bau.c]))
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .b)
        #expect(s.kamera.grund == .ersatz)
        #expect(Bau.saetze(r).first == "Kamera D war nicht da – B genommen.")
    }

    @Test("Wunsch C, weder C noch D da: B")
    func wunschUndHauptFehlen() throws {
        let r = Bau.einTake(wunsch: .c, clips: Bau.ganz([Bau.b]))
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .b)
        #expect(Bau.saetze(r).first == "Kamera C war nicht da – B genommen.")
    }

    @Test("Wunsch A: Haupt-Kamera als Platzhalter, Marker „KAMERA A“, kein „?“")
    func wunschA() throws {
        let r = Bau.einTake(wunsch: .a, clips: Bau.ganz([Bau.a, Bau.b, Bau.d]))
        let s = try #require(r.stuecke.first)
        #expect(s.kamera == RohschnittKamera(buchstabe: .d, platz: "vorne", grund: .vorgabe, geraetId: Bau.d.id))
        #expect(r.unsicher.isEmpty)
        #expect(r.marker == [RohschnittMarker(art: .kameraA, text: "KAMERA A", filmMs: 0, teilId: Bau.teilId(1))])
    }

    @Test("Keine Kamera hat den Take: Haupt-Kamera ohne Bild und „?“")
    func keineKamera() throws {
        let r = Bau.einTake(clips: [])
        let s = try #require(r.stuecke.first)
        #expect(s.kamera == RohschnittKamera(buchstabe: .d, platz: "vorne", grund: .ersatz, geraetId: nil))
        #expect(s.bild.isEmpty)
        #expect(s.ton == nil)
        #expect(s.filmBisMs == 10_600)
        #expect(Bau.saetze(r) == ["Keine Kamera hat den ganzen Take aufgenommen."])
    }

    @Test("Zoom über 4 Stücke derselben Kamera: jedes zweite 1080")
    func zoomVierStuecke() {
        let r = Bau.reihe([Bau.teil(1), Bau.teil(2), Bau.teil(3), Bau.teil(4)])
        #expect(r.stuecke.map(\.kamera.buchstabe) == [.d, .d, .d, .d])
        #expect(r.stuecke.map(\.zoomPromille) == [1000, 1080, 1000, 1080])
    }

    @Test("Zoom: nach einem Kamera-Wechsel beginnt die Zählung neu")
    func zoomNachWechsel() {
        let r = Bau.reihe([Bau.teil(1), Bau.teil(2), Bau.teil(3, wunsch: .c), Bau.teil(4), Bau.teil(5)])
        #expect(r.stuecke.map(\.kamera.buchstabe) == [.d, .d, .c, .d, .d])
        #expect(r.stuecke.map(\.zoomPromille) == [1000, 1080, 1000, 1000, 1080])
    }

    @Test("Zoom: ein Teil ohne Take unterbricht die Zählung nicht")
    func zoomUeberLuecke() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1), Bau.teil(2), Bau.teil(3)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut),
                                                  .take(3, 11_000, 21_000, .gut), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        #expect(r.stuecke.map(\.zoomPromille) == [1000, 1080])
    }

    @Test("Ton durchgehend vom Ton-Gerät")
    func tonVomTonGeraet() throws {
        let r = Bau.einTake(wunsch: .b)
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .b)
        #expect(s.ton?.kamera == .d)
        #expect(s.ton?.geraetId == Bau.d.id)
        #expect(s.ton?.vonImClipMs == 9_700)
        #expect(s.ton?.bisImClipMs == 20_300)
        #expect(s.ton?.genauigkeitMs == 0)
        #expect(r.unsicher.isEmpty)
    }

    @Test("Ton-Gerät einstellbar: C")
    func tonGeraetC() throws {
        let r = Bau.einTake(ton: .c)
        let s = try #require(r.stuecke.first)
        #expect(s.ton?.kamera == .c)
        #expect(r.unsicher.isEmpty)
    }

    @Test("Ton-Gerät fehlt: Ton der gewählten Kamera und „?“")
    func tonGeraetFehlt() throws {
        let r = Bau.einTake(wunsch: .b, clips: Bau.ganz([Bau.b, Bau.c]))
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.grund == .plan)
        #expect(s.ton?.kamera == .b)
        #expect(r.unsicher.first?.gruende == [
            RohschnittGrund(art: .tonFehlt, satz: "Ton von D fehlt – Ton von B genommen."),
        ])
    }

    @Test("Dazu: Overlay, B-Roll und Sound an den Anfang des Teils, Tafeln nicht")
    func dazu() throws {
        let material = Bau.kennung(4242)
        let liste = [
            Dazu(art: .tafel, text: "Drei Fehler"),
            Dazu(art: .overlay, text: "DAY 13 / 60"),
            Dazu(art: .bRoll, text: "Glühendes Eisen", materialId: material),
            Dazu(art: .sound, text: "Hammer-Schlag"),
        ]
        let r = Bau.reihe([Bau.teil(1, dazu: liste)])
        let s = try #require(r.stuecke.first)
        #expect(s.dazu == Array(liste.dropFirst()))
        #expect(s.dazu[1].materialId == material)
    }
}

@Suite("Rohschnitt: unsichere Stellen")
struct RohschnittUnsicherTests {
    typealias Bau = RohBau

    @Test("Teil ohne Take: Stelle ohne Dauer an seinem Platz mit „?“")
    func teilOhneTake() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1), Bau.teil(2, titel: "Abschrecken"), Bau.teil(3)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut),
                                                  .take(3, 11_000, 21_000, .gut), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        #expect(r.stuecke.count == 2)
        #expect(r.unsicher == [UnsichereStelle(teilId: Bau.teilId(2), filmMs: 10_600, gruende: [
            RohschnittGrund(art: .teilFehlt, satz: "Teil ‚Abschrecken‘ hat keinen Take."),
        ])])
    }

    @Test("✕ von Hand: der Teil fehlt, auch wenn es einen Take gibt")
    func nachdrehenVonHand() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut),
                                                  .zeichen(1, .nachdrehen, 21_000), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        #expect(r.stuecke.isEmpty)
        #expect(Bau.saetze(r) == ["Teil ‚Teil 1‘ soll nachgedreht werden."])
    }

    @Test("B-Roll-Teil ohne Take: kein „?“")
    func bRollOhneTake() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1), Bau.teil(2, art: .bRoll)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut), .aufnahmeEnde(20_000)])],
                            Bau.ganz([Bau.d]))
        #expect(r.stuecke.count == 1)
        #expect(r.unsicher.isEmpty)
    }

    @Test("Take mit „?“: der letzte Take wird genommen")
    func takeMitFrage() throws {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 9_000, .nochmal),
                                                  .take(1, 10_000, 20_000, .nochmal), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        let s = try #require(r.stuecke.first)
        #expect(s.take.nummer == 2)
        #expect(r.unsicher.first?.gruende == [
            RohschnittGrund(art: .takeFrage, satz: "Teil ‚Teil 1‘ hat ein ? – Take 2 genommen."),
        ])
    }

    @Test("„?“ von Hand über einem guten Take: der gute Take mit „?“")
    func frageVonHand() throws {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 9_000, .gut),
                                                  .take(1, 10_000, 20_000, .nochmal),
                                                  .zeichen(1, .pruefen, 21_000), .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        let s = try #require(r.stuecke.first)
        #expect(s.take.nummer == 1)
        #expect(Bau.saetze(r) == ["Teil ‚Teil 1‘ hat ein ? – Take 1 genommen."])
    }

    @Test("In einem durch, Zuordnung nicht bestätigt: „?“")
    func zuordnungUnsicher() throws {
        let dreh = Bau.dreh(Bau.dreh1, art: .inEinemDurch, teile: [1], [
            .aufnahmeStart(0), .zuordnung([(1, 10_000, 20_000, false)], 25_000), .aufnahmeEnde(30_000),
        ])
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]), [dreh], Bau.ganz([Bau.d]))
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == 9_700)
        #expect(r.unsicher.first?.gruende == [
            RohschnittGrund(art: .zuordnung, satz: "Zuordnung von Take 1 nicht bestätigt."),
        ])
    }

    @Test("Abdeckung unter 70 %: „Nur 62 % des Textes erkannt.“")
    func abdeckungNiedrig() {
        let r = Bau.einTakeMitAbdeckung(62)
        #expect(r.unsicher.first?.gruende == [RohschnittGrund(art: .abdeckung, satz: "Nur 62 % des Textes erkannt.")])
    }

    @Test("Abdeckung ab 70 %: kein „?“")
    func abdeckungGenug() {
        #expect(Bau.einTakeMitAbdeckung(Rohschnitt.abdeckungGrenzeProzent).unsicher.isEmpty)
        #expect(Bau.einTakeMitAbdeckung(Rohschnitt.abdeckungGrenzeProzent - 1).unsicher.count == 1)
    }

    @Test("Uhr der Bild-Kamera ungenauer als 40 ms: „?“")
    func uhrUngenau() {
        let clips = [Bau.clip(Bau.b, start: 0, dauer: 100_000, genauigkeit: 55), Bau.clip(Bau.d, start: 0, dauer: 100_000)]
        let r = Bau.einTake(wunsch: .b, clips: clips)
        #expect(r.unsicher.first?.gruende == [
            RohschnittGrund(art: .uhr, satz: "Kamera B: Uhr nur auf 55 ms genau – Bild und Ton können versetzt sein."),
        ])
    }

    @Test("Uhr nicht gemessen: „?“")
    func uhrNichtGemessen() {
        let clips = [Bau.clip(Bau.b, start: 0, dauer: 100_000, genauigkeit: nil), Bau.clip(Bau.d, start: 0, dauer: 100_000)]
        let r = Bau.einTake(wunsch: .b, clips: clips)
        #expect(Bau.saetze(r) == ["Kamera B: Uhr nicht gemessen – Bild und Ton können versetzt sein."])
    }

    @Test("Uhr auf genau 40 ms: kein „?“")
    func uhrGrenze() {
        let clips = [Bau.clip(Bau.b, start: 0, dauer: 100_000, genauigkeit: 40), Bau.clip(Bau.d, start: 0, dauer: 100_000)]
        #expect(Bau.einTake(wunsch: .b, clips: clips).unsicher.isEmpty)
    }

    @Test("Uhr des Ton-Geräts ungenau: „?“ mit dem Ton-Gerät")
    func uhrTonGeraet() {
        let clips = [Bau.clip(Bau.c, start: 0, dauer: 100_000, genauigkeit: 60), Bau.clip(Bau.d, start: 0, dauer: 100_000)]
        let r = Bau.einTake(clips: clips, ton: .c)
        #expect(Bau.saetze(r) == ["Kamera C: Uhr nur auf 60 ms genau – Bild und Ton können versetzt sein."])
    }

    @Test("Nur eine Kamera (Bild und Ton vom selben Gerät): kein „?“ wegen der Uhr")
    func nurEineKamera() throws {
        let r = Bau.einTake(clips: [Bau.clip(Bau.b, start: 0, dauer: 100_000, genauigkeit: 55)],
                            geraete: [Bau.b], haupt: .b, ton: .b)
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .b)
        #expect(s.ton?.geraetId == Bau.b.id)
        #expect(r.unsicher.isEmpty)
    }

    @Test("Mehrere Gründe an einer Stelle: ein „?“ mit allen Sätzen")
    func mehrereGruende() {
        let r = Bau.einTakeMitAbdeckung(50, wunsch: .c, clips: Bau.ganz([Bau.b]))
        #expect(r.unsicher.count == 1)
        #expect(r.zahlUnsicher == 1)
        #expect(r.unsicher.first?.gruende == [
            RohschnittGrund(art: .abdeckung, satz: "Nur 50 % des Textes erkannt."),
            RohschnittGrund(art: .kamera, satz: "Kamera C war nicht da – B genommen."),
            RohschnittGrund(art: .tonFehlt, satz: "Ton von D fehlt – Ton von B genommen."),
        ])
    }

    @Test("Merken: auf Film-Zeit umgerechnet, nur im verwendeten Take")
    func merken() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1), Bau.teil(2)]]),
                            [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut),
                                                  .take(2, 11_000, 21_000, .gut), .merken(15_000), .merken(25_000),
                                                  .aufnahmeEnde(30_000)])],
                            Bau.ganz([Bau.d]))
        #expect(r.marker == [RohschnittMarker(art: .merken, text: "Merken", filmMs: 14_900, teilId: Bau.teilId(2))])
    }
}

@Suite("Rohschnitt: Fragen")
struct RohschnittFragenTests {
    typealias Bau = RohBau

    /// 4 Abschnitte: [1, 2] · [3 (B, Overlay, B-Roll, Sound), 4] · [5 ohne Take] · [6]. Je Stück 10,6 s.
    static func vierAbschnitte() -> Rohschnitt {
        let dazu = [Dazu(art: .overlay, text: "Fehler Nr. 3"), Dazu(art: .bRoll, text: "Funken"),
                    Dazu(art: .sound, text: "Zischen")]
        let plan = Bau.plan([[Bau.teil(1), Bau.teil(2)], [Bau.teil(3, wunsch: .b, dazu: dazu), Bau.teil(4)],
                             [Bau.teil(5)], [Bau.teil(6)]])
        let dreh = Bau.dreh(Bau.dreh1, [
            .aufnahmeStart(0), .take(1, 1_000, 11_000, .gut), .take(2, 11_000, 21_000, .gut),
            .take(3, 21_000, 31_000, .gut), .take(4, 31_000, 41_000, .gut), .take(6, 41_000, 51_000, .gut),
            .aufnahmeEnde(55_000),
        ])
        return Bau.rechnen(plan, [dreh], Bau.ganz([Bau.b, Bau.c, Bau.d], dauer: 60_000))
    }

    @Test("Aufbau des Fragen-Beispiels")
    func aufbau() {
        let r = Self.vierAbschnitte()
        #expect(r.stuecke.map(\.filmVonMs) == [0, 10_600, 21_200, 31_800, 42_400])
        #expect(r.abschnitte.map(\.filmVonMs) == [0, 21_200, 42_400, 42_400])
        #expect(r.dauerMs == 53_000)
        #expect(r.stuecke.map(\.zoomPromille) == [1000, 1080, 1000, 1000, 1080])
    }

    @Test("Jetzt aktiv: Abschnitt „2 von 4“ mit Rest-Dauer, Kamera, Overlay, B-Roll, Sound")
    func jetztAktiv() throws {
        let a = try #require(Self.vierAbschnitte().jetztAktiv(filmMs: 25_000))
        #expect(a.stueckIndex == 2)
        #expect(a.stueck.teilId == Bau.teilId(3))
        #expect(a.abschnittText == "2 von 4")
        #expect(a.abschnittRestMs == 17_400)
        #expect(a.kamera == RohschnittKamera(buchstabe: .b, platz: "nah", grund: .plan, geraetId: Bau.b.id))
        #expect(a.overlays.map(\.text) == ["Fehler Nr. 3"])
        #expect(a.bRolls.map(\.text) == ["Funken"])
        #expect(a.sounds.map(\.text) == ["Zischen"])
    }

    @Test("Jetzt aktiv an einer Stück-Grenze: das spätere Stück")
    func jetztAktivGrenze() throws {
        let r = Self.vierAbschnitte()
        #expect(r.jetztAktiv(filmMs: 10_600)?.stueckIndex == 1)
        #expect(r.jetztAktiv(filmMs: 10_599)?.stueckIndex == 0)
        let grenze = try #require(r.jetztAktiv(filmMs: 21_200))
        #expect(grenze.stueckIndex == 2)
        #expect(grenze.abschnittNummer == 2)
        #expect(grenze.abschnittRestMs == 21_200)
        #expect(grenze.overlays.count == 1)
    }

    @Test("Jetzt aktiv am Anfang, vor 0 und am Ende; leere Abschnitte werden übersprungen")
    func jetztAktivRaender() throws {
        let r = Self.vierAbschnitte()
        #expect(r.jetztAktiv(filmMs: 0)?.stueckIndex == 0)
        #expect(r.jetztAktiv(filmMs: -500)?.stueckIndex == 0)
        #expect(r.jetztAktiv(filmMs: 53_000)?.stueckIndex == 4)
        #expect(r.jetztAktiv(filmMs: 99_000)?.abschnittRestMs == 1)
        let ende = try #require(r.jetztAktiv(filmMs: 42_400))
        #expect(ende.abschnittText == "4 von 4")
        #expect(ende.abschnittRestMs == 10_600)
        #expect(ende.overlays.isEmpty)
    }

    @Test("Anfang des laufenden und des vorigen Abschnitts")
    func abschnittAnfaenge() {
        let r = Self.vierAbschnitte()
        #expect(r.abschnittAnfang(filmMs: 30_000) == 21_200)
        #expect(r.vorigerAbschnittAnfang(filmMs: 30_000) == 0)
        #expect(r.abschnittAnfang(filmMs: 45_000) == 42_400)
        #expect(r.vorigerAbschnittAnfang(filmMs: 45_000) == 21_200)
        #expect(r.abschnittAnfang(filmMs: 5_000) == 0)
        #expect(r.vorigerAbschnittAnfang(filmMs: 5_000) == nil)
    }

    @Test("Nächste unsichere Stelle; am Ende: keine")
    func naechsteUnsichere() {
        let r = Self.vierAbschnitte()
        #expect(r.naechsteUnsichere(nachFilmMs: 0)?.teilId == Bau.teilId(5))
        #expect(r.naechsteUnsichere(nachFilmMs: 0)?.filmMs == 42_400)
        #expect(r.naechsteUnsichere(nachFilmMs: 42_400) == nil)
        #expect(r.naechsteUnsichere(nachFilmMs: r.dauerMs) == nil)
    }

    @Test("„?“-Punkte, Zahl und Kopf-Text")
    func fragePunkte() {
        let r = Self.vierAbschnitte()
        #expect(r.fragePunkte == [FragePunkt(teilId: Bau.teilId(5), filmMs: 42_400)])
        #expect(r.zahlUnsicher == 1)
        #expect(r.unsicherText == "1 unsicher")
        let sicher = Bau.einTake()
        #expect(sicher.fragePunkte.isEmpty)
        #expect(sicher.zahlUnsicher == 0)
        #expect(sicher.unsicherText == nil)
    }

    @Test("Ohne Stücke: keine Antworten, kein Absturz")
    func ohneStuecke() {
        let r = Bau.rechnen(Bau.plan([[Bau.teil(1)]]), [], [])
        #expect(r.stueckIndex(filmMs: 0) == nil)
        #expect(r.jetztAktiv(filmMs: 0) == nil)
        #expect(r.abschnittAnfang(filmMs: 0) == nil)
        #expect(r.vorigerAbschnittAnfang(filmMs: 0) == nil)
        #expect(r.naechsteUnsichere(nachFilmMs: -1)?.teilId == Bau.teilId(1))
    }
}

@Suite("Rohschnitt: Beispiel Day 13 mit drei Kameras")
struct RohschnittBeispielTests {
    @Test("Beispiel gegen erwartet_rohschnitt.json")
    func gegenErwartet() throws {
        let r = Rohschnitt.rechnen(try RohschnittBeispiel.eingabe())
        let erwartet = try Kodierung.lesen(Rohschnitt.self, aus: RohschnittBeispiel.erwartetDaten())
        #expect(r == erwartet)
        #expect(try Beispiele.kanonisch(Kodierung.schreiben(r)) == Beispiele.kanonisch(RohschnittBeispiel.erwartetDaten()))
    }

    @Test("Beispiel: Kameras, Zoom, Kopf-Zahl „3 unsicher“")
    func kamerasUndZahl() throws {
        let eingabe = try RohschnittBeispiel.eingabe()
        let r = Rohschnitt.rechnen(eingabe)
        #expect(eingabe.plan.alleTeile.count == 12)
        #expect(r.abschnitte.count == 4)
        #expect(r.stuecke.count == 11)
        #expect(r.stuecke.map(\.kamera.buchstabe) == [.d, .d, .c, .d, .d, .d, .b, .d, .d, .b, .d])
        #expect(r.stuecke.map(\.zoomPromille) == [1000, 1080, 1000, 1000, 1080, 1000, 1000, 1000, 1080, 1000, 1000])
        #expect(r.unsicherText == "3 unsicher")
        #expect(r.unsicher.flatMap { $0.gruende.map(\.satz) } == [
            "Kamera C war nicht da – D genommen.",
            "Kamera B: Uhr nur auf 55 ms genau – Bild und Ton können versetzt sein.",
            "Teil ‚Outro‘ hat keinen Take.",
        ])
        #expect(r.marker.map(\.text) == ["Merken", "KAMERA A"])
    }

    @Test("Beispiel: Teil 7 aus dem Nachdreh, Zugabe am Rand des Clips von B")
    func nachdrehTeil7() throws {
        let eingabe = try RohschnittBeispiel.eingabe()
        let r = Rohschnitt.rechnen(eingabe)
        let teil7 = eingabe.plan.alleTeile[6]
        let s = try #require(r.stuecke.first { $0.teilId == teil7.id })
        let nachdreh = try #require(eingabe.drehs.first { $0.dreh.nummer == 2 })
        #expect(s.take.drehId == nachdreh.dreh.id)
        #expect(s.take.nummer == 2)
        #expect(s.drehVonMs == 850)
        #expect(s.kamera.grund == .plan)
        #expect(s.bild.first { $0.kamera == .b }?.vonImClipMs == 0)
    }
}
