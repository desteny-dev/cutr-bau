import Foundation
import Testing
@testable import DrehKern

/// Auftrag SN, SF: Im Schnitt überlappt nichts, auf keinem iPhone, bei keiner Schriftgröße, bei jeder Stellung beider Griffe und
/// egal, was gewählt ist (`plan/soll_schnitt/SCHNITT_SOLL.md`).
@Suite struct SchnittAufteilungTests {
    /// Auch das SE, wie es der Bilder-Test auf dem Mac zeichnet: Dort bleibt oben so viel frei wie auf dem großen iPhone.
    static let geraete = DrehAufteilungTests.alleGeraete
        + [DrehAufteilungTests.Geraet(name: "SE im Katalog", breite: 375, hoehe: 667, oben: 62, unten: 0, tastatur: 260)]
    static let verhaeltnisse = [16.0 / 9, 4.0 / 3, 1, 9.0 / 16]

    static let zustaende: [(String, SchnittUnten)] = [
        ("nichts", .nichts(pausen: true, sichern: false)), ("ohne Pausen", .nichts(pausen: false, sichern: false)),
        ("Sichern", .nichts(pausen: true, sichern: true)), ("Stück", .stueck(kameras: false, takes: false)), ("Stück Kameras", .stueck(kameras: true, takes: false)),
        ("Stück Takes", .stueck(kameras: false, takes: true)), ("Stück beides", .stueck(kameras: true, takes: true)),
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
            ("Zurück", a.dreh.imBild.zurueck), ("Schalter", a.dreh.imBild.schalter), ("Sichern", a.dreh.imBild.sichern),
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
        for r in [a.dreh.imBild.zurueck, a.dreh.imBild.schalter, a.dreh.imBild.sichern] where r.ueberschneidet(a.zeit) {
            fehler.append("Zeit über einem Knopf")
        }
        if let r = a.unten.rollt, r.hoehe < 20 { fehler.append("Feld nur \(r.hoehe) hoch") }
        if a.unten.faktor < min(e.schrift, 1) - 0.001 { fehler.append("Schrift unter normal") }
        // Was die Schrift braucht, hat sie auch.
        if let t = a.unten.titel, t.hoehe < 22 * 1.2 * a.unten.faktor { fehler.append("Titel zu niedrig") }
        return fehler
    }

    @Test(arguments: geraete) func nichtsUeberlappt(_ geraet: DrehAufteilungTests.Geraet) {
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

    /// Auf jedem iPhone gleich: „Film sichern“ steht spiegelgleich zu Zurück, der Schalter genau dazwischen, die Zeit rechts am Rand.
    @Test(arguments: DrehAufteilungTests.alleGeraete) func bildBoxIstSymmetrisch(_ geraet: DrehAufteilungTests.Geraet) {
        func gleich(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
        for stufe in DrehAufteilungTests.stufen {
            for verhaeltnis in [16.0 / 9, 4.0 / 3, 1, 9.0 / 16] {
                for (bild, kameras) in [(0, 1), (0.5, 2), (1, 1), (0, 6), (1, 6)] as [(Double, Int)] {
                    var e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                    e.verhaeltnis = verhaeltnis
                    e.griffe = DrehGriffe(bild: bild)
                    e.kameras = kameras
                    let a = SchnittAufteilung.rechnen(e, unten: .kante)
                    let b = a.dreh.bild, z = a.dreh.imBild.zurueck, s = a.dreh.imBild.sichern
                    let wo = Comment(rawValue: "\(geraet.name), Schrift \(stufe), Bild \(bild), Kameras \(kameras)")
                    #expect(gleich(s.y, z.y) && gleich(s.breite, z.breite) && gleich(s.hoehe, z.hoehe), wo)
                    #expect(gleich(b.rechts - s.rechts, z.x - b.x), wo)
                    #expect(gleich(a.dreh.imBild.schalter.mitteX, b.mitteX) && gleich(a.dreh.imBild.schalter.y, z.y), wo)
                    #expect(gleich(b.rechts - a.zeit.rechts, 12) && gleich(b.unten - a.zeit.unten, 14), wo)
                }
            }
        }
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
        let a = SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false, takes: false))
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

    // MARK: Auftrag SF

    /// Wird es eng, gibt zuerst das Bild nach: Unten ist auf jedem iPhone Platz, die Knöpfe oben im Bild bleiben, wo sie im Dreh sind.
    @Test(arguments: geraete) func zuerstGibtDasBildNach(_ geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        for stufe in DrehAufteilungTests.stufen {
            for verhaeltnis in Self.verhaeltnisse {
                for bild in [0, 0.5, 1] {
                    var e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                    e.verhaeltnis = verhaeltnis
                    e.griffe = DrehGriffe(bild: bild)
                    let dreh = DrehAufteilung.rechnen(e), a = SchnittAufteilung.rechnen(e, unten: .kante)
                    let wo = "Schrift \(stufe), Verhältnis \(verhaeltnis), Bild \(bild)"
                    if a.dreh.bild.hoehe > dreh.bild.hoehe + 0.001 { fehler.insert(wo + ": höher als im Dreh") }
                    let kleiner = a.dreh.bild.hoehe < dreh.bild.hoehe - 0.001
                    if !kleiner, a.dreh != dreh { fehler.insert(wo + ": anders als im Dreh") }
                    if kleiner, a.dreh.bild.hoehe < SchnittAufteilung.bildMin - 0.001 { fehler.insert(wo + ": Bild zu niedrig") }
                    let amMindestmass = a.dreh.bild.hoehe <= SchnittAufteilung.bildMin + 0.001
                    if a.streifen.hoehe < SchnittAufteilung.streifenNormal - 0.001, !amMindestmass {
                        fehler.insert(wo + ": Streifen gibt vor dem Bild nach")
                    }
                    let schrift = min(max(e.schrift, 0.82), SchnittAufteilung.schriftHoechstens)
                    if a.unten.platz.hoehe < SchnittAufteilung.untenBequem(schrift) - 0.001, !amMindestmass {
                        fehler.insert(wo + ": unten ist es eng, das Bild gibt nicht nach")
                    }
                    let da = a.dreh.imBild, vorher = dreh.imBild
                    if da.zurueck != vorher.zurueck || da.schalter != vorher.schalter || da.sichern != vorher.sichern {
                        fehler.insert(wo + ": Knöpfe springen")
                    }
                    if a.dreh.leiste != dreh.leiste || a.dreh.karte.unten != dreh.karte.unten { fehler.insert(wo + ": Leiste springt") }
                    // Normale Schrift, quer gefilmt, Griff nicht gezogen: Ab 6,1 Zoll sieht man das Bild wie im Dreh.
                    if kleiner, geraet.hoehe > 800, stufe <= DrehAufteilung.normaleSchriftStufe, verhaeltnis > 1.7, bild == 0 {
                        fehler.insert(wo + ": Bild kleiner ohne Not")
                    }
                }
            }
        }
        #expect(fehler.sorted().prefix(12) == [], "\(geraet.name): \(fehler.count)")
    }

    /// Die roten Wörter sind immer zu sehen, zwei Zeilen haben überall Platz. Die Schrift hängt nicht davon ab, wie viele Wörter es sind.
    @Test(arguments: geraete) func dieRotenWoerterSindZuSehen(_ geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        for stufe in DrehAufteilungTests.stufen {
            for verhaeltnis in Self.verhaeltnisse {
                for (bild, streifen) in [(0, nil), (1, nil), (1, 900)] as [(Double, Double?)] {
                    var e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                    e.verhaeltnis = verhaeltnis
                    e.griffe = DrehGriffe(bild: bild, schnitt: streifen)
                    let f = SchnittAufteilung.rechnen(e, unten: .raus(textHoehe: 0)).unten.faktor
                    for zeilen in 1...8 {
                        // Ein Wort je Zeile; Maße wie `SchnittWortMass` in der App: 12 darüber, 4 darunter.
                        let u = WortUmbruch(breiten: Array(repeating: 90, count: zeilen), leer: 5, platz: 100,
                                            zeile: SchnittUntenLage.woerterZeile * f)
                        let lage = SchnittAufteilung.rechnen(e, unten: .raus(textHoehe: 12 + 4 + u.hoehe)).unten
                        let platz = (lage.rollt?.hoehe ?? 0) - 12
                        let passen = u.passen(platz: platz)
                        let wo = "Schrift \(stufe), Verhältnis \(verhaeltnis), Bild \(bild), \(zeilen) Zeilen"
                        if abs(lage.faktor - f) > 0.001 { fehler.insert(wo + ": andere Schrift als gemessen") }
                        if passen < min(zeilen, 2) { fehler.insert(wo + ": nur \(passen) zu sehen") }
                        if Double(passen) * u.zeilenHoehe > platz + 0.1 { fehler.insert(wo + ": Zeile angeschnitten") }
                        for rot in 0..<zeilen {
                            for bis in rot..<min(zeilen, rot + passen) {
                                let erste = u.ersteZeile(um: rot, bis: bis, platz: platz)
                                if rot < erste || bis >= erste + passen { fehler.insert(wo + ": rot \(rot) bis \(bis) nicht zu sehen") }
                            }
                        }
                    }
                }
            }
        }
        #expect(fehler.sorted().prefix(12) == [], "\(geraet.name): \(fehler.count)")
    }

    /// Der Griff unter dem Bild springt beim Anfassen nicht, folgt dem Finger und steht zurückgezogen wie vorher.
    @Test(arguments: geraete) func griffUnterDemBildFolgtDemFinger(_ geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        func hoehe(_ e: DrehAufteilungEingabe) -> Double { SchnittAufteilung.rechnen(e, unten: .kante).dreh.bild.hoehe }
        for stufe in DrehAufteilungTests.stufen {
            for verhaeltnis in Self.verhaeltnisse {
                for bild in [0, 0.5, 1] {
                    var e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                    e.verhaeltnis = verhaeltnis
                    e.griffe = DrehGriffe(bild: bild)
                    let a = SchnittAufteilung.rechnen(e, unten: .kante)
                    let vorher = a.dreh.bild.hoehe
                    let wo = "Schrift \(stufe), Verhältnis \(verhaeltnis), Bild \(bild)"
                    if a.bildGezogen(um: 0, griffe: e.griffe).bild != e.griffe.bild, a.bildBeweglich, vorher >= a.dreh.bildMin {
                        var neu = e
                        neu.griffe = a.bildGezogen(um: 0, griffe: e.griffe)
                        if abs(hoehe(neu) - vorher) > 0.01 { fehler.insert(wo + ": springt beim Anfassen") }
                    }
                    guard a.bildBeweglich else {
                        if a.bildGezogen(um: 50, griffe: e.griffe) != e.griffe { fehler.insert(wo + ": Griff ohne Wirkung merkt sich etwas") }
                        continue
                    }
                    for um in [-300, -20, 20, 300] as [Double] {
                        var neu = e
                        neu.griffe = a.bildGezogen(um: um, griffe: e.griffe)
                        let soll = min(max(vorher + um, a.dreh.bildMin), min(a.bildGrenze, a.dreh.bildMax))
                        if abs(hoehe(neu) - soll) > 0.01 { fehler.insert(wo + ", um \(um): \(hoehe(neu)) statt \(soll)") }
                    }
                }
            }
        }
        #expect(fehler.sorted().prefix(12) == [], "\(geraet.name): \(fehler.count)")
    }

    /// Liste | Raster steht ganz da, rechts über den Takes, und nur bei mehr als einem Take.
    @Test(arguments: geraete) func umschalterStehtUeberDenTakes(_ geraet: DrehAufteilungTests.Geraet) throws {
        for stufe in DrehAufteilungTests.stufen {
            let e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
            for zustand in [.stueck(kameras: false, takes: true), .stueck(kameras: true, takes: true), .raster] as [SchnittUnten] {
                let u = SchnittAufteilung.rechnen(e, unten: zustand).unten
                let wahl = try #require(u.takeWahl), takes = try #require(u.rollt)
                let wo = Comment(rawValue: "\(geraet.name), Schrift \(stufe), \(zustand)")
                #expect(wahl.breite == SchnittUntenLage.takeWahlBreite && wahl.hoehe == 44, wo)
                #expect(abs(u.platz.rechts - 16 - wahl.rechts) < 0.001, wo)
                #expect(wahl.unten <= takes.y + 0.001 && takes.y - wahl.unten < 8, wo)
                #expect((u.kameras == nil) == (zustand != .stueck(kameras: true, takes: true)), wo)
                // Vier Kameras nebeneinander: 44 je Knopf, 8 dazwischen.
                #expect((u.kameras?.breite ?? 200) >= 200, wo)
            }
            for kameras in [false, true] {
                let u = SchnittAufteilung.rechnen(e, unten: .stueck(kameras: kameras, takes: false)).unten
                #expect(u.takeWahl == nil && u.takeTitel == nil)
            }
        }
    }

    /// Der mitlaufende Text wie im Dreh (`DNTextTests`): Die erste sichtbare Zeile steht frei unter der Linie, der weiche Rand liegt nie
    /// auf ihr.
    @Test(arguments: geraete) func textStehtFreiUnterDerLinie(_ geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        for stufe in DrehAufteilungTests.stufen {
            for pausen in [false, true] {
                let u = SchnittAufteilung.rechnen(DrehAufteilungTests.eingabe(geraet, stufe: stufe), unten: .nichts(pausen: pausen, sichern: false))
                    .unten
                let feld = u.rollt?.hoehe ?? 0
                for aktiv in [nil, 0, 1, 2, 5] as [Int?] {
                    let oben = DrehText.oben(aktiv: aktiv, davorPasst: DrehText.davorPasst(hoehe: feld, faktor: u.faktor,
                                                                                          gross: DrehAufteilung.textJetzt))
                    var y = 0.0, ziel = 0.0
                    var zeilen: [(oben: Double, unten: Double, tipp: Double)] = []
                    for stelle in 0..<6 {
                        if stelle == oben { ziel = y }
                        let abstand = DrehText.abstandDavor(stelle, oben: oben)
                        let punkte = stelle == aktiv ? DrehAufteilung.textJetzt : DrehAufteilung.textRuhig
                        let schrift = punkte * u.faktor * 1.2
                        // Wie in der App: Die Zeile samt Abstand ist mindestens 44 hoch, die Schrift steht darin oben.
                        zeilen.append((y + abstand, y + abstand + schrift, max(44, abstand + schrift)))
                        y += max(44, abstand + schrift)
                    }
                    let weg = min(ziel, max(0, y + DrehText.untenFrei(hoehe: feld) - feld))
                    let wo = "Schrift \(stufe), Pausen \(pausen), Satz \(aktiv ?? -1)"
                    let erste = zeilen.first { $0.unten - weg > 0.001 }
                    if (erste?.oben ?? 0) - weg < DrehText.kante { fehler.insert(wo + ": Rand auf der ersten Zeile") }
                    if let aktiv, zeilen[aktiv].unten - weg > feld { fehler.insert(wo + ": der Satz am Zeiger ist nicht ganz zu sehen") }
                }
            }
        }
        #expect(fehler.sorted().prefix(12) == [], "\(geraet.name): \(fehler.count)")
    }

    /// Der Griff macht den Streifen bis doppelt so hoch, und zurück steht alles wie vorher.
    @Test func griffZiehtDenStreifen() throws {
        var e = DrehAufteilungTests.eingabe(DrehAufteilungTests.soll)
        e.griffe = DrehGriffe(bild: 0)
        let vorher = SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false, takes: false))
        e.griffe = vorher.gezogen(um: 40, griffe: e.griffe)
        #expect(SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false, takes: false)).streifen.hoehe == 124)
        e.griffe = vorher.gezogen(um: 900, griffe: e.griffe)
        #expect(e.griffe.schnitt == SchnittAufteilung.streifenMax)
        e.griffe = vorher.gezogen(um: 0, griffe: e.griffe)
        #expect(SchnittAufteilung.rechnen(e, unten: .stueck(kameras: false, takes: false)) == vorher || e.griffe.schnitt == 84)
        // Was gemerkt ist, übersteht den Neustart; alte Einstellungen ohne das Feld gelten weiter.
        let daten = try JSONEncoder().encode(DrehGriffe(bild: 0.5, schnitt: 120))
        #expect(try JSONDecoder().decode(DrehGriffe.self, from: daten).schnitt == 120)
        #expect(try JSONDecoder().decode(DrehGriffe.self, from: Data("{\"bild\":0.5}".utf8)) == DrehGriffe(bild: 0.5))
    }
}
