import Foundation
import Testing
@testable import DrehKern

@Suite("Streifen: drei Zoom-Stufen, Mindestbreite, Antippen")
struct StreifenTests {
    static let tempo = 152

    static func zeile(_ ansicht: StreifenAnsicht, _ nummer: Int) -> [StreifenRechteck] {
        ansicht.rechtecke.filter { $0.zeile == nummer }
    }

    /// Ein Abschnitt mit 12 sehr kurzen Teilen (je 2 s), danach ein langer Abschnitt (300 s).
    static func zwoelfKurze() -> Plan {
        let kurze = (1...12).map { PlanBau.handlung("K\($0)", sekunden: 2) }
        return PlanBau.plan([
            PlanBau.abschnitt("Kurz", ziel: 24, kurze),
            PlanBau.abschnitt("Lang", ziel: 300, [PlanBau.handlung("L", sekunden: 300)]),
        ])
    }

    // MARK: weit

    @Test("Beispiel in „weit“ bei 440 Punkten: Abschnitte 44, 99, 198 und 99 Punkte breit")
    func weitBreiten() {
        let ansicht = Streifen.berechnen(plan: PlanBau.beispiel(), tempo: Self.tempo, breite: 440, zoom: 1)
        #expect(ansicht.stufe == .weit)
        let abschnitte = Self.zeile(ansicht, 0)
        #expect(abschnitte.map(\.breite) == [44, 99, 198, 99])
        #expect(abschnitte.map(\.x) == [0, 44, 143, 341])
        #expect(abschnitte.map(\.nummer) == [1, 2, 3, 4])
        #expect(abschnitte.map(\.dauerText) == ["0:40", "1:30", "3:00", "1:30"])
        #expect(abschnitte.map(\.farbNummer) == [1, 2, 3, 4])
        #expect(abschnitte.map(\.beschriftung) == ["Hook & Stand", "Was schiefging", "Der zweite Guss", "Ergebnis"])
        // „weit“ zeigt nur Abschnitte.
        #expect(ansicht.rechtecke.count == 4)
        #expect(ansicht.zeilenZahl == 1)
        #expect(ansicht.inhaltBreite == 440)
        #expect(ansicht.uebersicht.gesamtMs == 400_000)
        #expect(ansicht.uebersicht.von == 0)
        #expect(ansicht.uebersicht.bis == 1)
    }

    @Test("Abschnitte ohne Teile sind gestrichelt und haben die Breite ihres Ziels")
    func planOhneTeile() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 30), PlanBau.abschnitt("B", ziel: 150),
            PlanBau.abschnitt("C", ziel: 120), PlanBau.abschnitt("D", ziel: 60),
        ])
        let weit = Streifen.berechnen(plan: plan, tempo: nil, breite: 360, zoom: 1)
        #expect(weit.rechtecke.map(\.breite) == [30, 150, 120, 60])
        #expect(weit.rechtecke.allSatisfy { $0.gestrichelt })
        // Auch in „mittel“ gibt es ohne Teile nur die Abschnitte-Zeile.
        let mittel = Streifen.berechnen(plan: plan, tempo: nil, breite: 360, zoom: 2)
        #expect(mittel.stufe == .mittel)
        #expect(mittel.rechtecke.count == 4)
    }

    @Test("Leerer Plan: kein Rechteck, kein Absturz, nichts zum Antippen")
    func leererPlan() {
        let ansicht = Streifen.berechnen(plan: PlanBau.plan([]), tempo: nil, breite: 400, zoom: 3)
        #expect(ansicht.rechtecke.isEmpty)
        #expect(ansicht.stufe == .nah)
        #expect(ansicht.uebersicht.gesamtMs == 0)
        #expect(Streifen.treffer(in: ansicht, x: 100) == nil)
    }

    // MARK: Stufen

    @Test("Die Stufe ergibt sich aus dem Zoom-Faktor; Start ist „weit“; jede Stufe hat einen festen Faktor")
    func stufen() {
        #expect(StreifenStufe.fuer(zoom: 1) == .weit)
        #expect(StreifenStufe.fuer(zoom: 1.49) == .weit)
        #expect(StreifenStufe.fuer(zoom: 1.5) == .mittel)
        #expect(StreifenStufe.fuer(zoom: 2.99) == .mittel)
        #expect(StreifenStufe.fuer(zoom: 3) == .nah)
        #expect(StreifenStufe.fuer(zoom: 40) == .nah)
        // Ungültige Werte zählen als Start.
        #expect(StreifenStufe.fuer(zoom: 0) == .weit)
        #expect(StreifenStufe.fuer(zoom: -5) == .weit)
        #expect(StreifenStufe.fuer(zoom: .nan) == .weit)
        for stufe in StreifenStufe.allCases {
            #expect(StreifenStufe.fuer(zoom: stufe.faktor) == stufe)
        }
        #expect(StreifenStufe.weit.faktor == 1)
    }

    @Test("Zoom wird auf 1…40 begrenzt, die Breite nie negativ")
    func grenzen() {
        let plan = PlanBau.beispiel()
        #expect(Streifen.berechnen(plan: plan, tempo: Self.tempo, breite: 440, zoom: 0.2).zoom == 1)
        #expect(Streifen.berechnen(plan: plan, tempo: Self.tempo, breite: 440, zoom: 1000).zoom == 40)
        let schmal = Streifen.berechnen(plan: plan, tempo: Self.tempo, breite: -50, zoom: 1)
        #expect(schmal.breite == 0)
        #expect(Streifen.treffer(in: schmal, x: 0) == nil)
    }

    // MARK: mittel

    @Test("Mittel: Abschnitte, darunter Teile, darunter Marker; mehr Zeilen gibt es nicht")
    func mittelZeilen() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", farbe: 2, ziel: 60, [
                PlanBau.sprechen("S1", woerter: 100, marker: [Marker(text: "m1", stelleMs: 5000)]),
                PlanBau.handlung("H", sekunden: 20),
            ]),
            PlanBau.abschnitt("B", farbe: 3, ziel: 40, [PlanBau.sprechen("S2", woerter: 100)]),
        ])
        let ansicht = Streifen.berechnen(plan: plan, tempo: 150, breite: 400, zoom: 2)
        #expect(ansicht.stufe == .mittel)
        #expect(Set(ansicht.rechtecke.map(\.zeile)) == [0, 1, 2])
        #expect(ansicht.zeilenZahl == 3)
        #expect(Self.zeile(ansicht, 0).map(\.art) == [.abschnitt, .abschnitt])
        let teile = Self.zeile(ansicht, 1)
        #expect(teile.map(\.beschriftung) == ["S1", "H", "S2"])
        #expect(teile.map(\.nummer) == [1, 2, 3])
        #expect(teile.map(\.farbNummer) == [2, 2, 3])
        let marker = Self.zeile(ansicht, 2)
        #expect(marker.map(\.beschriftung) == ["m1"])
        // Marker 5 s nach Beginn des Teils: Gesamt 100 s, Zoom 2, 400 pt → 8 pt je Sekunde.
        #expect(marker[0].x == 40)
        #expect(marker[0].startMs == 5000)
        #expect(marker[0].kennung == plan.abschnitte[0].teile[0].id)
    }

    @Test("Mittel mit 12 sehr kurzen Teilen: keins schmaler als 44 Punkte, Reihenfolge stimmt")
    func zwoelfKurzeTeile() {
        let plan = Self.zwoelfKurze()
        let ansicht = Streifen.berechnen(plan: plan, tempo: nil, breite: 440, zoom: 2)
        #expect(ansicht.stufe == .mittel)
        let teile = Self.zeile(ansicht, 1)
        #expect(teile.count == 13)
        #expect(teile.map(\.kennung) == plan.alleTeile.map(\.id))
        #expect(teile.map(\.nummer) == Array(1...13))
        #expect(teile.allSatisfy { $0.breite >= 44 })
        #expect(teile[0].x == 0)
        for (a, b) in zip(teile, teile.dropFirst()) {
            #expect(b.x >= a.x + a.breite - 1e-9, "Teil \(b.nummer) überlappt Teil \(a.nummer)")
            #expect(b.startMs >= a.startMs)
        }
        // Die 12 kurzen Teile sind 12 × 44 = 528 Punkte breit, der lange beginnt dahinter.
        #expect(abs(teile[12].x - 528) < 1e-9)
        #expect(ansicht.inhaltBreite >= 528 + 44)
        // Die Abschnitte-Zeile bleibt genau nach Zeit.
        let abschnitte = Self.zeile(ansicht, 0)
        #expect(abs(abschnitte[0].breite - 880 * 24_000 / 324_000) < 1e-9)
    }

    @Test("Marker: ohne Stelle am Beginn des Teils, in Zeitfolge, nie dichter als 44 Punkte")
    func markerReihenfolge() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 60, [
                PlanBau.handlung("H", sekunden: 20, marker: [Marker(text: "spaet", stelleMs: 5000), Marker(text: "anfang")]),
                PlanBau.handlung("I", sekunden: 20, marker: [Marker(text: "ende", stelleMs: 99_000)]),
            ]),
        ])
        let ansicht = Streifen.berechnen(plan: plan, tempo: nil, breite: 400, zoom: 2)
        let marker = Self.zeile(ansicht, 2)
        #expect(marker.map(\.beschriftung) == ["anfang", "spaet", "ende"])
        #expect(marker.map(\.startMs) == [0, 5000, 40_000])   // „ende“ liegt hinter dem Teil → ans Ende des Teils
        #expect(marker.map(\.nummer) == [2, 1, 1])
        for (a, b) in zip(marker, marker.dropFirst()) { #expect(b.x >= a.x + a.breite - 1e-9) }
        #expect(marker.allSatisfy { $0.breite >= 44 })
    }

    // MARK: Gestrichelt

    @Test("Teile ohne Text sind gestrichelt; Handlung mit fester Dauer ist geplant")
    func gestrichelt() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 60, [
                PlanBau.sprechen("mit", woerter: 20),
                PlanBau.sprechen("ohne", woerter: 0),
                PlanBau.handlung("Handlung", sekunden: 10),
            ]),
            PlanBau.abschnitt("B", ziel: 30),
        ])
        let ansicht = Streifen.berechnen(plan: plan, tempo: nil, breite: 400, zoom: 2)
        #expect(Self.zeile(ansicht, 1).map(\.gestrichelt) == [false, true, false])
        #expect(Self.zeile(ansicht, 0).map(\.gestrichelt) == [false, true])
    }

    // MARK: nah

    @Test("Nah: Teile tragen den Text-Anfang und den Kamera-Wunsch")
    func nahBeschriftung() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 60, [
                PlanBau.sprechen("lang", woerter: 30, kamera: .d),
                PlanBau.sprechen("kurz", woerter: 3, kamera: .b),
                PlanBau.handlung("Handlung", sekunden: 10),
            ]),
        ])
        let ansicht = Streifen.berechnen(plan: plan, tempo: nil, breite: 400, zoom: 4)
        #expect(ansicht.stufe == .nah)
        let teile = Self.zeile(ansicht, 1)
        #expect(teile[0].kamera == .d)
        #expect(teile[0].beschriftung.hasSuffix("…"))
        #expect(teile[0].beschriftung.hasPrefix("w1 w2 w3"))
        #expect(teile[0].beschriftung.count <= 41)
        #expect(teile[1].beschriftung == "w1 w2 w3")
        #expect(teile[1].kamera == .b)
        // Ohne Text steht der Titel da; ohne Wunsch keine Kamera.
        #expect(teile[2].beschriftung == "Handlung")
        #expect(teile[2].kamera == nil)
        #expect(teile.allSatisfy { $0.breite >= 44 })
    }

    // MARK: Übersicht

    @Test("Übersicht: sichtbarer Ausschnitt als Anteil von–bis, auf 0…1 begrenzt")
    func uebersicht() {
        let plan = PlanBau.beispiel()
        let mitte = Streifen.berechnen(plan: plan, tempo: Self.tempo, breite: 440, zoom: 2, linksMs: 100_000)
        #expect(mitte.uebersicht.von == 0.25)
        #expect(mitte.uebersicht.bis == 0.75)
        #expect(mitte.linksMs == 100_000)
        // Zu weit nach rechts geschoben: der Ausschnitt endet am Ende des Videos.
        let rechts = Streifen.berechnen(plan: plan, tempo: Self.tempo, breite: 440, zoom: 2, linksMs: 999_999)
        #expect(rechts.uebersicht.von == 0.5)
        #expect(rechts.uebersicht.bis == 1)
        // Negative Stelle: Anfang.
        let links = Streifen.berechnen(plan: plan, tempo: Self.tempo, breite: 440, zoom: 2, linksMs: -5)
        #expect(links.uebersicht.von == 0)
        #expect(links.uebersicht.bis == 0.5)
        // Die Stelle links verschiebt die Rechtecke: Abschnitt 3 beginnt bei 130 s → (130 − 100) s · 2,2 pt/s.
        let drei = Self.zeile(mitte, 0)[2]
        #expect(abs(drei.x - 66) < 1e-9)
        #expect(Self.zeile(mitte, 0)[0].x < 0)
    }

    // MARK: Antippen

    @Test("Antippen in „weit“: Ränder, Grenzen und außerhalb")
    func antippenWeit() throws {
        let ansicht = Streifen.berechnen(plan: PlanBau.beispiel(), tempo: Self.tempo, breite: 440, zoom: 1)
        let anfang = try #require(Streifen.treffer(in: ansicht, x: 0))
        #expect(anfang.rechteck.nummer == 1)
        #expect(anfang.zeitMs == 0)
        let ende = try #require(Streifen.treffer(in: ansicht, x: 440))
        #expect(ende.rechteck.nummer == 4)
        #expect(ende.zeitMs == 400_000)
        // Grenze: das rechte Rechteck gewinnt.
        #expect(Streifen.treffer(in: ansicht, x: 44)?.rechteck.nummer == 2)
        #expect(Streifen.treffer(in: ansicht, x: 43.9)?.rechteck.nummer == 1)
        // Mitte: 220 pt = 200 s, im 3. Abschnitt.
        let mitte = try #require(Streifen.treffer(in: ansicht, x: 220))
        #expect(mitte.rechteck.nummer == 3)
        #expect(mitte.zeitMs == 200_000)
        #expect(Streifen.treffer(in: ansicht, x: -0.1) == nil)
        #expect(Streifen.treffer(in: ansicht, x: 440.1) == nil)
        #expect(Streifen.treffer(in: ansicht, x: .nan) == nil)
    }

    @Test("Antippen der Teile in „mittel“ mit geschobenen Rechtecken")
    func antippenTeile() throws {
        let plan = Self.zwoelfKurze()
        let ansicht = Streifen.berechnen(plan: plan, tempo: nil, breite: 440, zoom: 2)
        let erstes = try #require(Streifen.treffer(in: ansicht, x: 0))
        #expect(erstes.rechteck.nummer == 1)
        #expect(erstes.zeitMs == 0)
        // Mitte des ersten Teils (2 s lang): 1 s.
        #expect(Streifen.treffer(in: ansicht, x: 22)?.zeitMs == 1000)
        #expect(Streifen.treffer(in: ansicht, x: 43.99)?.rechteck.nummer == 1)
        #expect(Streifen.treffer(in: ansicht, x: 44)?.rechteck.nummer == 2)
        // Rechter Rand der Breite: 440 / 44 = 10 → das 11. Teil.
        #expect(Streifen.treffer(in: ansicht, x: 440)?.rechteck.nummer == 11)
        // Wer die Zeile nennt, bekommt den Abschnitt darüber: 0 pt = Beginn.
        let abschnitt = try #require(Streifen.treffer(in: ansicht, x: 0, zeile: 0))
        #expect(abschnitt.rechteck.art == .abschnitt)
    }

    @Test("Antippen am rechten Rand des zugeschobenen Streifens trifft das letzte Teil")
    func antippenLetztesTeil() throws {
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 100, [PlanBau.handlung("H", sekunden: 100)])])
        let ansicht = Streifen.berechnen(plan: plan, tempo: nil, breite: 300, zoom: 2, linksMs: 50_000)
        // Sichtbar sind 50…100 s; das Teil endet genau am rechten Rand.
        let rand = try #require(Streifen.treffer(in: ansicht, x: 300))
        #expect(rand.zeitMs == 100_000)
        let links = try #require(Streifen.treffer(in: ansicht, x: 0))
        #expect(links.zeitMs == 50_000)
    }
}
