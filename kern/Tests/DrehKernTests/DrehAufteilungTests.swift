import Foundation
import Testing
@testable import DrehKern

/// Auftrag DR, DN: Auf der Dreh-Seite überlappt nichts, auf keinem iPhone, bei keiner Schriftgröße, quer wie hoch gefilmt, bei
/// jeder Stellung der Griffe (`plan/soll_dreh/DREH_SOLL.md`).
@Suite struct DrehAufteilungTests {
    struct Geraet: Sendable {
        let name: String
        let breite: Double, hoehe: Double, oben: Double, unten: Double
        var tastatur = 336.0
    }

    static let soll = Geraet(name: "18 Pro Max", breite: 440, hoehe: 956, oben: 62, unten: 34)
    static let geraete = [
        Geraet(name: "12 bis 14", breite: 390, hoehe: 844, oben: 47, unten: 34),
        Geraet(name: "15 und 16", breite: 393, hoehe: 852, oben: 59, unten: 34),
        Geraet(name: "16 Pro und 17", breite: 402, hoehe: 874, oben: 62, unten: 34),
        Geraet(name: "Air", breite: 420, hoehe: 912, oben: 68, unten: 34),
        Geraet(name: "13 Pro Max", breite: 428, hoehe: 926, oben: 47, unten: 34),
        Geraet(name: "15 Pro Max", breite: 430, hoehe: 932, oben: 59, unten: 34),
        soll,
    ]
    /// Das kleinste iPhone (SE, Größe `klein` im Katalog-Test): Dort weicht schon bei normaler Schrift etwas, darum steht es nicht in
    /// `geraete` („normale Schrift braucht nichts wegzulassen“).
    static let klein = Geraet(name: "SE", breite: 375, hoehe: 667, oben: 20, unten: 0, tastatur: 260)
    static let alleGeraete = geraete + [klein]
    static let stufen = Array(0...DrehAufteilung.groessteSchriftStufe)

    static func eingabe(_ g: Geraet, stufe: Int = DrehAufteilung.normaleSchriftStufe) -> DrehAufteilungEingabe {
        DrehAufteilungEingabe(breite: g.breite, hoehe: g.hoehe, obenFrei: g.oben, untenFrei: g.unten,
                              schrift: DrehAufteilung.schriftFaktor(stufe: stufe))
    }

    /// Alles, was sich auf der Seite nicht überdecken darf.
    static func flaechen(_ a: DrehAufteilung) -> [(String, BildRechteck)] {
        var alle: [(String, BildRechteck)] = [
            ("Bild", a.bild), ("Griff Bild", a.griffBild), ("Name", a.nameZeile), ("Take-Feld", a.takeFeld), ("Trennung", a.trennung),
            ("Text", a.text), ("Leiste", a.leiste),
        ]
        if let t = a.timeline { alle.append(("Timeline", t)) }
        if let g = a.griffTimeline { alle.append(("Griff Timeline", g)) }
        if let k = a.kapitelZeile { alle.append(("Kapitel", k)) }
        if let d = a.detailZeile { alle.append(("Abschnitte", d)) }
        if let n = a.neuZeile { alle.append(("Neu", n)) }
        return alle
    }

    /// Alles, was man antippt oder zieht; von der Timeline der Teil unter der Zeit am Zeiger.
    static func tippflaechen(_ a: DrehAufteilung) -> [(String, BildRechteck)] {
        var alle: [(String, BildRechteck)] = [
            ("Griff Bild", a.griffBildTipp), ("Take-Feld", a.takeFeld), ("Aufnahme", a.aufnahme), ("links", a.leisteLinks),
            ("rechts", a.leisteRechts), ("Text", a.text), ("Zurück", a.imBild.zurueck), ("Schalter", a.imBild.schalter),
            ("Zoom", a.imBild.zoom), ("Werte", a.imBild.werte),
        ]
        alle += a.imBild.hilfen.enumerated().map { ("Hilfe \($0.offset)", $0.element) }
        if let k = a.imBild.kameras { alle.append(("Kameras", k)) } else { alle.append(("Wenden", a.imBild.wenden)) }
        if let t = a.timeline {
            alle.append(("Timeline", BildRechteck(x: t.x, y: t.y + 20, breite: t.breite, hoehe: t.hoehe - 20)))
        }
        if let g = a.griffTimelineTipp { alle.append(("Griff Timeline", g)) }
        return alle
    }

    static func ueberlappungen(_ flaechen: [(String, BildRechteck)]) -> [String] {
        var fehler: [String] = []
        for (nummer, erste) in flaechen.enumerated() {
            for zweite in flaechen[(nummer + 1)...] where erste.1.ueberschneidet(zweite.1) {
                fehler.append("\(erste.0) und \(zweite.0)")
            }
        }
        return fehler
    }

    static func fehler(_ e: DrehAufteilungEingabe) -> [String] {
        let a = DrehAufteilung.rechnen(e)
        var fehler = ueberlappungen(flaechen(a)) + ueberlappungen(tippflaechen(a))
        let bildschirm = BildRechteck(x: 0, y: 0, breite: e.breite, hoehe: e.hoehe)
        for (name, r) in flaechen(a) + tippflaechen(a) {
            if !bildschirm.umfasst(r) { fehler.append("\(name) ragt hinaus") }
            if r.breite <= 0 || r.hoehe <= 0 { fehler.append("\(name) ist leer") }
        }
        for (name, r) in tippflaechen(a) where r.breite < 44 || r.hoehe < 44 { fehler.append("\(name) ist zu klein zum Tippen") }
        // Auftrag DN: gegen die Box, die man sieht. Vorher stand hier die volle Breite; so fiel nicht auf, dass das Bild schmaler war.
        for r in a.imBild.alle where !a.bild.umfasst(r) { fehler.append("ein Knopf ragt aus dem Bild") }
        if abs(a.bild.breite - (e.breite - 16)) > 0.01 { fehler.append("Bild nicht über die volle Breite") }
        for r in a.imBild.alle where r != a.imBild.warnungen && r.ueberschneidet(a.imBild.warnungen) { fehler.append("Warnung über Knopf") }
        let inKarte = [a.nameZeile, a.takeFeld, a.text] + [a.timeline, a.kapitelZeile, a.detailZeile, a.neuZeile].compactMap { $0 }
        if !inKarte.allSatisfy({ a.karte.umfasst($0) }) { fehler.append("etwas ragt aus der Karte") }
        if a.karte.ueberschneidet(a.leiste) || a.karte.ueberschneidet(a.bild) { fehler.append("Karte überdeckt") }
        if abs(a.bildInhalt.breite / a.bildInhalt.hoehe - e.verhaeltnis) > 0.001 { fehler.append("Bild hat ein falsches Verhältnis") }
        if !a.bildInhalt.umfasst(a.bild) { fehler.append("schwarze Fläche um das Bild") }
        if abs(a.bildInhalt.mitteX - a.bild.mitteX) > 0.01 || abs(a.bildInhalt.mitteY - a.bild.mitteY) > 0.01 {
            fehler.append("Bild nicht mittig")
        }
        let zeilen = (DrehAufteilung.textJetzt + DrehAufteilung.textRuhig) * 1.3 * a.textFaktor
        if a.text.hoehe < zeilen { fehler.append("keine zwei Zeilen Text") }
        return fehler
    }

    @Test(arguments: alleGeraete) func nichtsUeberlappt(_ geraet: Geraet) {
        var fehler: Set<String> = []
        for stufe in Self.stufen {
            for verhaeltnis in [16.0 / 9, 4.0 / 3, 1, 9.0 / 16] {
                for bild in [0, 0.5, 1] {
                    for timeline in [nil, 0, 180, 900] as [Double?] {
                        for lage in 0..<8 {
                            for kameras in [1, 2, 4] {
                                var e = Self.eingabe(geraet, stufe: stufe)
                                e.verhaeltnis = verhaeltnis
                                e.griffe = DrehGriffe(bild: bild, timeline: timeline)
                                e.mitPlan = lage & 1 == 0
                                e.laeuft = lage & 2 != 0
                                e.hatNeu = lage & 4 != 0
                                e.kameras = kameras
                                for satz in Self.fehler(e) { fehler.insert("Schrift \(stufe), \(satz)") }
                            }
                        }
                    }
                }
            }
        }
        let gefunden = fehler.sorted()
        #expect(gefunden.isEmpty, "\(geraet.name)")
    }

    @Test(arguments: alleGeraete) func mitTastaturBleibtPlatzZumSchreiben(_ geraet: Geraet) {
        var fehler: Set<String> = []
        for stufe in Self.stufen {
            for verhaeltnis in [16.0 / 9, 9.0 / 16] {
                var e = Self.eingabe(geraet, stufe: stufe)
                e.mitPlan = false
                e.verhaeltnis = verhaeltnis
                e.tastatur = geraet.tastatur
                let a = DrehAufteilung.rechnen(e)
                #expect(a.timeline == nil && a.griffTimelineTipp == nil)
                if a.karte.unten > geraet.hoehe - geraet.tastatur { fehler.insert("Karte unter der Tastatur") }
                if a.text.hoehe < 60 { fehler.insert("Schrift \(stufe): Text nur \(a.text.hoehe)") }
                for satz in Self.ueberlappungen(Self.flaechen(a).filter { $0.0 != "Leiste" }) { fehler.insert(satz) }
            }
        }
        #expect(fehler.isEmpty)
    }

    /// Das 6,1-Zoll-iPhone mit normaler Schrift zeigt alles wie das große.
    @Test func normaleSchriftBrauchtNichtsWegzulassen() {
        for geraet in Self.geraete {
            var e = Self.eingabe(geraet)
            e.hatNeu = true
            let a = DrehAufteilung.rechnen(e)
            #expect(a.neuZeile != nil, "\(geraet.name)")
            #expect(a.kapitelZeile != nil)
            #expect(a.timeline?.hoehe == DrehAufteilung.timelineMitPlan)
            #expect(a.bild.breite == geraet.breite - 16)
        }
    }

    // MARK: Die Soll-Bilder

    @Test func soll1Bereit() {
        var e = Self.eingabe(Self.soll)
        e.hatNeu = true
        let a = DrehAufteilung.rechnen(e)
        #expect(a.bild == BildRechteck(x: 8, y: 58, breite: 424, hoehe: 238.5))
        #expect(a.bildInhalt == a.bild)
        #expect(abs(a.karte.y - 314) < 1)
        #expect(abs(a.karte.unten - 826) < 1)
        #expect(abs((a.griffTimeline?.y ?? 0) - 472) < 1)
        #expect(abs(a.trennung.y - 618) < 2)
        #expect(a.leiste == BildRechteck(x: 34, y: 842, breite: 372, hoehe: 64))
        #expect(a.aufnahme.mitteX == 220 && a.aufnahme.mitteY == 874)
        #expect(a.takeFeld.x == 332 && a.takeFeld.breite == 88)
        // In der Mitte ihrer Tippflächen sitzen die Kreise: Zurück bei 38 / 88, Wenden bei 38 / 264.
        #expect(a.imBild.zurueck.mitteX == 38 && a.imBild.zurueck.mitteY == 88)
        #expect(abs(a.imBild.wenden.mitteY - 264) < 1)
        #expect(a.imBild.schalter.x == 142 && a.imBild.zoom.x == 138)
        #expect(a.imBild.hilfen.map { $0.mitteX } == [402, 402, 402, 402])
        #expect(a.imBild.hilfen.map { $0.mitteY } == [88, 132, 176, 220])
    }

    @Test func soll2Aufnahme() {
        var e = Self.eingabe(Self.soll)
        e.laeuft = true
        e.hatNeu = true
        let a = DrehAufteilung.rechnen(e)
        #expect(abs((a.griffTimeline?.y ?? 0) - 395) < 1)
        #expect(abs(a.trennung.y - 511) < 2)
        #expect(a.neuZeile == nil)
        #expect(a.griffTimelineTipp == nil)
    }

    @Test func soll3OhnePlan() {
        var e = Self.eingabe(Self.soll)
        e.mitPlan = false
        let a = DrehAufteilung.rechnen(e)
        #expect(abs((a.griffTimeline?.y ?? 0) - 442) < 1)
        #expect(abs(a.trennung.y - 552) < 2)
        #expect(a.detailZeile == nil)
    }

    // MARK: Was stillsteht

    @Test func bildUndLeisteStehenStill() {
        for stufe in Self.stufen {
            var e = Self.eingabe(Self.geraete[0], stufe: stufe)
            let vorher = DrehAufteilung.rechnen(e)
            for lage in 0..<8 {
                e.laeuft = lage & 1 != 0
                e.hatNeu = lage & 2 != 0
                e.takesOffen = lage & 4 != 0
                let jetzt = DrehAufteilung.rechnen(e)
                #expect(jetzt.bild == vorher.bild)
                #expect(jetzt.imBild == vorher.imBild)
                #expect(jetzt.aufnahme == vorher.aufnahme)
                #expect(jetzt.infoFaktor == vorher.infoFaktor)
            }
        }
    }

    // MARK: Griffe

    @Test func griffVerkleinertDasBildUndDerTextGewinnt() {
        var e = Self.eingabe(Self.soll)
        let vorher = DrehAufteilung.rechnen(e)
        let gezogen = vorher.gezogen(.bild, um: -40, griffe: e.griffe)
        e.griffe = gezogen
        let klein = DrehAufteilung.rechnen(e)
        #expect(abs(klein.bild.hoehe - (vorher.bild.hoehe - 40)) < 0.01)
        #expect(abs(klein.text.hoehe - (vorher.text.hoehe + 40)) < 0.01)
        #expect(klein.timeline?.hoehe == vorher.timeline?.hoehe)
        // Das Bild dahinter bleibt gleich groß, es wird nur oben und unten beschnitten.
        #expect(klein.bild.breite == vorher.bild.breite)
        #expect(klein.bildInhalt.breite == vorher.bildInhalt.breite && abs(klein.bildInhalt.hoehe - vorher.bildInhalt.hoehe) < 0.01)
        #expect(vorher.gezogen(.bild, um: -2000, griffe: DrehGriffe()).bild == 0)
        #expect(vorher.gezogen(.bild, um: 2000, griffe: DrehGriffe()).bild == 1)
    }

    /// Nachtrag 2 (Foto 063): Der Griff steht ganz oben am Anschlag, gezogen wie auf der Seite. Die Box bleibt so breit wie die Seite,
    /// alle Knöpfe stehen darin.
    @Test(arguments: alleGeraete) func griffAmAnschlagHaeltDieKnoepfeImBild(_ geraet: Geraet) {
        var fehler: Set<String> = []
        for stufe in Self.stufen {
            for verhaeltnis in [16.0 / 9, 4.0 / 3, 1, 9.0 / 16] {
                for lage in 0..<8 {
                    for kameras in [1, 2, 4] {
                        var e = Self.eingabe(geraet, stufe: stufe)
                        e.verhaeltnis = verhaeltnis
                        e.mitPlan = lage & 1 == 0
                        e.kameras = kameras
                        e.griffe = DrehAufteilung.rechnen(e).gezogen(.bild, um: -2000, griffe: e.griffe)
                        e.laeuft = lage & 2 != 0
                        e.tastatur = lage & 4 != 0 && !e.laeuft ? geraet.tastatur : 0
                        let a = DrehAufteilung.rechnen(e)
                        #expect(e.griffe.bild == 0 || a.bildMax == a.bildMin)
                        if a.bild.breite != geraet.breite - 16 { fehler.insert("Schrift \(stufe): Bild nur \(a.bild.breite) breit") }
                        for r in a.imBild.alle where !a.bild.umfasst(r) { fehler.insert("Schrift \(stufe): ein Knopf ragt aus dem Bild") }
                        for (nummer, erste) in a.imBild.alle.enumerated() {
                            for zweite in a.imBild.alle[(nummer + 1)...] where erste.ueberschneidet(zweite) {
                                fehler.insert("Schrift \(stufe): Knöpfe übereinander")
                            }
                        }
                    }
                }
            }
        }
        #expect(fehler.isEmpty, "\(geraet.name)")
    }

    @Test func griffDerTimelineAendertDasBildNicht() {
        var e = Self.eingabe(Self.soll)
        let vorher = DrehAufteilung.rechnen(e)
        e.griffe = vorher.gezogen(.timeline, um: 60, griffe: e.griffe)
        let gross = DrehAufteilung.rechnen(e)
        #expect(gross.timeline?.hoehe == DrehAufteilung.timelineMitPlan + 60)
        #expect(gross.bild == vorher.bild)
        #expect(vorher.gezogen(.timeline, um: .nan, griffe: e.griffe) == e.griffe)
    }

    @Test func hochGefilmtLaesstPlatzFuerAlles() {
        var e = Self.eingabe(Self.soll)
        e.verhaeltnis = 9.0 / 16
        e.hatNeu = true
        let a = DrehAufteilung.rechnen(e)
        #expect(a.bild.hoehe >= 238)
        // Die Box bleibt so breit wie die Seite; vom hohen Bild sieht man die Mitte.
        #expect(a.bild.breite == 424)
        #expect(a.bildInhalt.breite == 424)
        #expect(a.bildInhalt.hoehe > a.bild.hoehe)
        #expect(a.neuZeile != nil && a.kapitelZeile != nil)
        #expect(a.timeline?.hoehe == DrehAufteilung.timelineMitPlan)
    }

    @Test func unsinnigeWerteWerdenAbgefangen() {
        var e = Self.eingabe(Self.soll)
        e.verhaeltnis = 0
        e.schrift = .nan
        e.griffe = DrehGriffe(bild: .nan, timeline: .infinity)
        let a = DrehAufteilung.rechnen(e)
        #expect(a.bild == DrehAufteilung.rechnen(Self.eingabe(Self.soll)).bild)
    }
}
