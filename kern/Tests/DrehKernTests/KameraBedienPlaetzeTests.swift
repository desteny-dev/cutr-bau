import Foundation
import Testing
@testable import DrehKern

/// Auftrag KB: was beim Bedienen der Kamera dazukommt, steht auf jedem iPhone richtig.
@Suite("Kamera: Plätze und Lineal (KB)")
struct KameraBedienPlaetzeTests {
    typealias A = DrehAufteilungTests
    typealias B = KameraBeispiel

    private static func jede(_ tun: (DrehAufteilung, A.Geraet, String) -> Void) {
        for geraet in A.geraete {
            for stufe in A.stufen {
                for verhaeltnis in [16.0 / 9, 4.0 / 3, 1, 9.0 / 16] {
                    for bild in [0, 0.5, 1] {
                        for kameras in 1...4 {
                            for mitPlan in [true, false] {
                                var e = A.eingabe(geraet, stufe: stufe)
                                e.verhaeltnis = verhaeltnis
                                e.griffe = DrehGriffe(bild: bild, timeline: 0)
                                e.kameras = kameras
                                e.mitPlan = mitPlan
                                tun(DrehAufteilung.rechnen(e), geraet, "\(geraet.name), Schrift \(stufe), \(kameras) Kameras, Bild \(bild)")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func schilderVerdeckenKeinenKnopf() {
        var fehler: Set<String> = []
        Self.jede { a, _, wo in
            let p = a.imBild
            var knoepfe = [p.zurueck, p.schalter, p.zeit, p.zoom, p.werte] + p.hilfen
            knoepfe.append(p.kameras ?? p.wenden)
            let schilder = [p.zoomWert] + p.hilfen.indices.map { p.hilfeName($0) }
            for (i, schild) in schilder.enumerated() {
                if !a.buehne.umfasst(schild) { fehler.insert("Schild \(i) ragt hinaus: \(wo)") }
                if schild.breite < 48 { fehler.insert("Schild \(i) zu schmal: \(wo)") }
                if knoepfe.contains(where: { $0.ueberschneidet(schild) }) { fehler.insert("Schild \(i) auf einem Knopf: \(wo)") }
            }
        }
        #expect(fehler.isEmpty, "\(fehler.sorted().prefix(5))")
    }

    @Test func blattLaesstDasBildFreiUndHatPlatz() {
        var fehler: Set<String> = []
        Self.jede { a, geraet, wo in
            let blatt = a.kameraBlatt(schirmHoehe: geraet.hoehe)
            if blatt.ueberschneidet(a.buehne) { fehler.insert("Blatt auf dem Bild: \(wo)") }
            if blatt.ueberschneidet(a.imBild.zoom) { fehler.insert("Blatt auf dem Zoom: \(wo)") }
            if blatt.hoehe - geraet.unten < 360 { fehler.insert("Blatt nur \(Int(blatt.hoehe)) hoch: \(wo)") }
        }
        #expect(fehler.isEmpty, "\(fehler.sorted().prefix(5))")
        let soll = DrehAufteilung.rechnen(A.eingabe(A.soll)).kameraBlatt(schirmHoehe: 956)
        #expect(abs(soll.y - 310) < 1)
        #expect(soll.breite == 440 && soll.x == 0 && soll.unten == 956)
    }

    // MARK: Zoom

    private var zoom: ZoomAnsicht {
        KameraRegel.zoomAnsicht(KameraRegel.standard(B.verbundHinten), B.verbundHinten, aufnahmeLaeuft: false)
    }

    @Test func linealWandertMitDemFinger() throws {
        let start = zoom
        let vorher = try #require(start.striche(breite: 156).first { $0.gross && abs($0.x - 78) < 0.01 })
        // 20 Punkte nach links gezogen: Das Bild wird enger, der Strich der 1 steht 20 Punkte weiter links.
        let neu = start.bei(KameraRegel.gezogen(von: 1, weg: -20, start))
        #expect(neu.anzeige > 1)
        #expect(neu.striche(breite: 156).contains { $0.gross && abs($0.x - (vorher.x - 20)) < 0.01 })
    }

    @Test func linealEndetAnDenGrenzen() {
        let ganzWeit = zoom.bei(zoom.von).striche(breite: 156)
        #expect(ganzWeit.allSatisfy { $0.x >= 77.9 })
        #expect(ganzWeit.count > 5)
        for wert in [0.5, 0.7, 1, 1.9, 5, 9] {
            let x = zoom.bei(wert).striche(breite: 156).map { $0.x }
            #expect(zip(x, x.dropFirst()).allSatisfy { $1 - $0 > 4 }, "\(wert)")
        }
    }

    @Test func tipptBeimVorbeiziehenAnEinerZahl() {
        #expect(zoom.ueberStufe(von: 0.98, nach: 1))
        #expect(zoom.ueberStufe(von: 1.9, nach: 2.1))
        #expect(zoom.ueberStufe(von: 2.1, nach: 1.9))
        #expect(!zoom.ueberStufe(von: 1, nach: 1.1))
        #expect(!zoom.ueberStufe(von: 1, nach: 1))
        #expect(!zoom.ueberStufe(von: 1.2, nach: 1.6))
    }

    @Test func fingerTrifftDieZahl() {
        let felder = zoom.stufen.count
        for (i, stufe) in zoom.stufen.enumerated() {
            #expect(zoom.stufe(bei: (Double(i) + 0.5) * 40, breite: Double(felder) * 40) == stufe)
        }
        #expect(zoom.stufe(bei: -5, breite: 156) == zoom.stufen.first)
        #expect(zoom.stufe(bei: 500, breite: 156) == zoom.stufen.last)
    }

    // MARK: Blatt

    private func blatt(_ a: KameraAnpassung, _ f: KameraFaehigkeiten) -> KameraBlattAnsicht {
        KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: false, festeBildrate: nil)
    }

    private func zeile(_ feld: KameraFeld, _ b: KameraBlattAnsicht) throws -> KameraBlattZeile {
        try #require(b.zeilen.first { $0.feld == feld })
    }

    @Test func helligkeitGehtVonStrichZuStrich() throws {
        let b = blatt(KameraRegel.standard(B.verbundHinten), B.verbundHinten)
        let r = try #require(try zeile(.belichtung, b).offenerRegler(wunsch: nil))
        #expect(r.art == .korrektur)
        #expect(KameraRegler.strich(r.anteil) == 20)
        // Drei Striche von je neun Punkten: +0,3, wie im Soll-Bild.
        var a = KameraRegel.standard(B.verbundHinten)
        a.einstellung = KameraRegel.regeln(.korrektur, anteil: r.gezogen(von: r.anteil, weg: 28, breite: 360), a, B.verbundHinten)
        let danach = try zeile(.belichtung, blatt(a, B.verbundHinten))
        #expect(danach.wert == "+0,3")
        #expect(danach.vonHand)
        // Zurück zur Mitte ist wieder ganz automatisch.
        #expect(r.gezogen(von: 0.575, weg: -25, breite: 360) == 0.5)
        #expect(r.gezogen(von: 0.9, weg: 900, breite: 360) == 1)
        #expect(KameraRegler.strich(r.schritt(mehr: true)) == 21)
        #expect(KameraRegler.strich(r.schritt(mehr: false)) == 19)
    }

    @Test func segmenteFolgenDerKamera() throws {
        let b = blatt(KameraRegel.standard(B.dreiHinten), B.dreiHinten)
        let licht = try zeile(.belichtung, b)
        #expect(licht.segmente == [.automatisch, .regler(.iso), .regler(.verschluss)])
        #expect(licht.segment(wunsch: nil) == .automatisch)
        #expect(licht.offenerRegler(wunsch: .iso)?.art == .iso)
        #expect(licht.offenerRegler(wunsch: .kelvin)?.art == .korrektur)
        #expect(!licht.vonHand)
        let fokus = try zeile(.fokus, b)
        #expect(fokus.segmente == [.automatisch, .regler(.fokusLage)])
        #expect(fokus.offenerRegler(wunsch: nil) == nil)
        // Von Hand: ISO steht offen, ohne dass man es noch einmal wählt.
        var a = KameraRegel.standard(B.dreiHinten)
        a.einstellung = KameraRegel.regeln(.iso, anteil: 0.5, a, B.dreiHinten)
        let hand = try zeile(.belichtung, blatt(a, B.dreiHinten))
        #expect(hand.segment(wunsch: nil) == .regler(.iso))
        #expect(hand.vonHand)
    }

    /// Eine Kamera, die nichts von Hand kann, zeigt keine leere Wahl.
    @Test func ohneHandKeineSegmente() throws {
        let b = blatt(KameraRegel.standard(B.altVorn), B.altVorn)
        #expect(try zeile(.belichtung, b).segmente.isEmpty)
        #expect(try zeile(.belichtung, b).aufklappbar(inZeile: false))
        #expect(try zeile(.fokus, b).segmente.isEmpty)
        #expect(try !zeile(.fokus, b).aufklappbar(inZeile: false))
    }

    @Test func gehaltenHebtNichtsHervor() throws {
        var a = KameraRegel.standard(B.dreiHinten)
        a.einstellung.fokus = .fest
        let z = try zeile(.fokus, blatt(a, B.dreiHinten))
        #expect(z.segment(wunsch: nil) == nil)
        #expect(z.segmente.first == .automatisch)
        #expect(z.vonHand)
    }

    @Test func bildrateZeigtDreiUndDenRestDahinter() throws {
        let b = blatt(KameraRegel.standard(B.verbundHinten), B.verbundHinten)
        let rate = try zeile(.bildrate, b)
        #expect(rate.kurzeWahl.map { rate.angebote[$0].wort } == ["24", "25", "50"])
        #expect(rate.aufklappbar(inZeile: true))
        // Das Gewählte steht immer in der Zeile.
        for (i, angebot) in rate.angebote.enumerated() {
            let z = try zeile(.bildrate, blatt(angebot.ergebnis, B.verbundHinten))
            #expect(z.kurzeWahl.contains(z.gewaehltIndex), "\(i)")
            #expect(z.kurzeWahl.count == 3)
        }
        let groesse = try zeile(.aufloesung, b)
        #expect(groesse.kurzeWahl == Array(groesse.angebote.indices))
        #expect(!groesse.aufklappbar(inZeile: true))
    }
}
