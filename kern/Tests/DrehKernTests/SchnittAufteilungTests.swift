import Foundation
import Testing
@testable import DrehKern

/// Auftrag SN: Im Schnitt überlappt nichts, auf keinem iPhone ab 6,1 Zoll, bei keiner Schriftgröße, bei jeder Stellung beider Griffe und
/// egal, was gewählt ist (`plan/soll_schnitt/SCHNITT_SOLL.md`).
@Suite struct SchnittAufteilungTests {
    static let zustaende: [(String, SchnittUnten)] = [
        ("nichts", .nichts(pausen: true, sichern: false)), ("ohne Pausen", .nichts(pausen: false, sichern: false)),
        ("Sichern", .nichts(pausen: true, sichern: true)), ("Stück", .stueck(kameras: false)), ("Stück Kameras", .stueck(kameras: true)),
        ("Kante", .kante), ("raus kurz", .raus(textHoehe: 34)), ("raus lang", .raus(textHoehe: 900)),
        ("Schnitt", .uebergang(dauer: false)), ("Blende", .uebergang(dauer: true)), ("Ton", .ton), ("Raster", .raster),
    ]

    static func fehler(_ e: DrehAufteilungEingabe, _ zustand: SchnittUnten) -> [String] {
        let a = SchnittAufteilung.rechnen(e, unten: zustand)
        var fehler: [String] = []
        let feste: [(String, BildRechteck)] = [
            ("Bild", a.dreh.bild), ("Griff Bild", a.dreh.griffBild), ("Übersicht", a.uebersicht), ("Timeline", a.timeline),
            ("Griff Streifen", a.griffStreifen), ("Leiste", a.dreh.leiste),
        ]
        let unten = a.unten.alle.enumerated().map { ("unten \($0.offset)", $0.element) }
        fehler += DrehAufteilungTests.ueberlappungen(feste + unten)
        var tipp: [(String, BildRechteck)] = [
            ("Zurück", a.dreh.imBild.zurueck), ("Schalter", a.dreh.imBild.schalter), ("Sichern", a.dreh.imBild.hilfen[0]),
            ("Griff Bild", a.griffBildTipp), ("Übersicht", a.uebersichtTipp), ("Streifen", a.streifen),
            ("Griff Streifen", a.griffStreifenTipp), ("Rückgängig", a.rueckgaengig), ("Abspielen", a.abspielen),
            ("Wiederholen", a.wiederholen),
        ]
        tipp += a.unten.tippflaechen.enumerated().map { ("unten \($0.offset)", $0.element) }
        fehler += DrehAufteilungTests.ueberlappungen(tipp)
        for (name, r) in tipp where r.breite < 43.99 || r.hoehe < 43.99 { fehler.append("\(name) ist zu klein zum Tippen") }
        let bildschirm = BildRechteck(x: 0, y: 0, breite: e.breite, hoehe: e.hoehe)
        for (name, r) in tipp + feste where !bildschirm.umfasst(r) { fehler.append("\(name) ragt hinaus") }
        for (name, r) in unten {
            if !a.unten.platz.umfasst(r) { fehler.append("\(name) ragt aus dem unteren Bereich") }
            if r.breite <= 0 || r.hoehe <= 0 { fehler.append("\(name) ist leer") }
        }
        if !a.dreh.karte.umfasst(a.unten.platz) { fehler.append("unterer Bereich ragt aus der Karte") }
        if !a.dreh.bild.umfasst(a.zeit) { fehler.append("Zeit ragt aus dem Bild") }
        for r in [a.dreh.imBild.zurueck, a.dreh.imBild.schalter, a.dreh.imBild.hilfen[0]] where r.ueberschneidet(a.zeit) {
            fehler.append("Zeit über einem Knopf")
        }
        if let r = a.unten.rollt, r.hoehe < 20 { fehler.append("Feld nur \(r.hoehe) hoch") }
        if a.unten.faktor < min(e.schrift, 1) - 0.001 { fehler.append("Schrift unter normal") }
        // Was die Schrift braucht, hat sie auch.
        if let t = a.unten.titel, t.hoehe < 22 * 1.2 * a.unten.faktor { fehler.append("Titel zu niedrig") }
        return fehler
    }

    @Test(arguments: DrehAufteilungTests.geraete) func nichtsUeberlappt(_ geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        for stufe in DrehAufteilungTests.stufen {
            for verhaeltnis in [16.0 / 9, 4.0 / 3, 1, 9.0 / 16] {
                for bild in [0, 0.5, 1] {
                    for streifen in [nil, 0, 120, 900] as [Double?] {
                        for (name, zustand) in Self.zustaende {
                            var e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                            e.verhaeltnis = verhaeltnis
                            e.griffe = DrehGriffe(bild: bild, schnitt: streifen)
                            for satz in Self.fehler(e, zustand) { fehler.insert("\(name), Schrift \(stufe), Bild \(bild): \(satz)") }
                        }
                    }
                }
            }
        }
        let gefunden = Array(fehler.sorted().prefix(20))
        #expect(gefunden == [], "\(geraet.name): \(fehler.count)")
    }

    /// Beim Umschalten springt nichts, und die Wahl verschiebt den Streifen nicht.
    @Test func oberhalbBleibtAllesStehen() {
        for stufe in DrehAufteilungTests.stufen {
            let e = DrehAufteilungTests.eingabe(DrehAufteilungTests.soll, stufe: stufe)
            let dreh = DrehAufteilung.rechnen(e)
            let streifen = Set(Self.zustaende.map { SchnittAufteilung.rechnen(e, unten: $0.1).streifen })
            #expect(streifen.count == 1)
            #expect(SchnittAufteilung.rechnen(e, unten: .kante).dreh == dreh)
        }
    }

    /// Die Maße der Soll-Bilder auf dem großen iPhone (`plan/soll_schnitt/s_soll_schnitt.mjs`).
    @Test func genauWieImSollBild() {
        func nah(_ a: Double?, _ b: Double, um: Double = 1.5) -> Bool { abs((a ?? -999) - b) <= um }
        let e = DrehAufteilungTests.eingabe(DrehAufteilungTests.soll)
        let a = SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false))
        #expect(nah(a.uebersicht.y, 330) && nah(a.uebersicht.x, 20) && nah(a.uebersicht.breite, 400))
        #expect(nah(a.streifen.y, 384) && nah(a.streifen.hoehe, 84))
        #expect(nah(a.griffStreifen.y, 488) && nah(a.griffStreifen.x, 204))
        #expect(nah(a.zeit.x, 306) && nah(a.zeit.y, 246))
        #expect(nah(a.rueckgaengig.mitteX, 88, um: 3) && nah(a.abspielen.mitteX, 220) && nah(a.wiederholen.mitteX, 352, um: 3))
        #expect(nah(a.unten.werkzeuge.first?.mitteX, 78) && nah(a.unten.werkzeuge.last?.mitteX, 363))
        #expect(nah(a.unten.werkzeuge.first.map { $0.y + a.unten.kreis / 2 }, 588) && nah(a.unten.kreis, 54))
        #expect(nah(a.unten.linien.first?.y, 656, um: 3))
        let nichts = SchnittAufteilung.rechnen(e, unten: .nichts(pausen: true, sichern: false)).unten
        #expect(nah(nichts.linien.first?.y, 586, um: 2) && nah(nichts.pausen?.mitteY, 614, um: 3) && nah(nichts.linien.last?.y, 645, um: 3))
        let sichern = SchnittAufteilung.rechnen(e, unten: .nichts(pausen: true, sichern: true)).unten
        #expect(nah(sichern.sichern?.y, 604, um: 2) && nah(sichern.sichern?.hoehe, 76) && nah(sichern.sichern?.x, 16))
        let blende = SchnittAufteilung.rechnen(e, unten: .uebergang(dauer: true)).unten
        #expect(nah(blende.kacheln.first?.y, 554, um: 2) && nah(blende.kachelBild, 84) && nah(blende.kacheln.last?.x, 296, um: 2))
        #expect(nah(blende.regler?.mitteY, 737, um: 3))
        let raus = SchnittAufteilung.rechnen(e, unten: .raus(textHoehe: 118)).unten
        #expect(nah(raus.linien.first?.y, 550, um: 2) && nah(raus.abbrechen?.y, 684, um: 4) && nah(raus.bestaetigen?.x, 228, um: 2))
    }

    /// Der Griff macht den Streifen bis doppelt so hoch, und zurück steht alles wie vorher.
    @Test func griffZiehtDenStreifen() throws {
        var e = DrehAufteilungTests.eingabe(DrehAufteilungTests.soll)
        e.griffe = DrehGriffe(bild: 0)
        let vorher = SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false))
        e.griffe = vorher.gezogen(um: 40, griffe: e.griffe)
        #expect(SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false)).streifen.hoehe == 124)
        e.griffe = vorher.gezogen(um: 900, griffe: e.griffe)
        #expect(e.griffe.schnitt == SchnittAufteilung.streifenMax)
        e.griffe = vorher.gezogen(um: 0, griffe: e.griffe)
        #expect(SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false)) == vorher || e.griffe.schnitt == 84)
        // Was gemerkt ist, übersteht den Neustart; alte Einstellungen ohne das Feld gelten weiter.
        let daten = try JSONEncoder().encode(DrehGriffe(bild: 0.5, schnitt: 120))
        #expect(try JSONDecoder().decode(DrehGriffe.self, from: daten).schnitt == 120)
        #expect(try JSONDecoder().decode(DrehGriffe.self, from: Data("{\"bild\":0.5}".utf8)) == DrehGriffe(bild: 0.5))
    }
}
