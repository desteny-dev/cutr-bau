import Foundation
import Testing
@testable import DrehKern

/// Auftrag D9, Aufnahme (nur Aussehen): Kameras im Menü einfach antippen = an/ab, die Kamera-Daten als vier Werte ohne Sätze wie
/// „Akku knapp“ (nur Fehler des Geräts bleiben als Satz), die Farbe des Kopfs der Timeline. Erwartet wird, was aus den Eingaben
/// folgt oder was der Kern selbst liefert.
@Suite("D9 Aufnahme: Kameras an/ab, Kamera-Daten, Kopf der Timeline")
struct D9AufnahmeTests {
    static let alle: [KameraBuchstabe] = [.a, .b, .c]

    static func tippen(_ gewaehlt: [KameraBuchstabe], _ buchstabe: KameraBuchstabe) -> [KameraBuchstabe] {
        AufnahmeKameraAnzeige.umschalten(gewaehlt: gewaehlt, buchstabe: buchstabe, verfuegbar: alle)
    }

    @Test("Antippen schaltet jede Kamera an und ab: A, A + B, A + B + C, nur B + C, nur C; die letzte bleibt")
    func antippen() {
        let ab = Self.tippen([.a], .b)
        #expect(ab == [.a, .b])
        let abc = Self.tippen(ab, .c)
        #expect(abc == [.a, .b, .c])
        let bc = Self.tippen(abc, .a)
        #expect(bc == [.b, .c])
        let c = Self.tippen(bc, .b)
        #expect(c == [.c])
        // Die letzte Kamera bleibt stehen.
        #expect(Self.tippen(c, .c) == [.c])
        // Die Reihenfolge ist die der vorhandenen Kameras, nicht die des Antippens.
        let ca = Self.tippen(c, .a)
        #expect(ca == [.a, .c])
    }

    static func zeile(_ warnungen: [AufnahmeWarnung]) -> AufnahmeInfoZeile {
        AufnahmeInfoZeile(
            buchstabe: .b, name: "B nah", akkuText: "14 %", speicherText: "reicht 0 h 41", hitzeText: "normal",
            verbindungText: AufnahmeSaetze.verbunden, stand: .bereit, warnungen: warnungen)
    }

    @Test("Kamera-Daten: vier Werte in fester Reihenfolge mit Wort; das Problem steht am Wert, nicht als Satz")
    func werte() {
        let knapp = Self.zeile([AufnahmeWarnung(art: .akku, satz: AufnahmeSaetze.akkuKnapp)])
        let werte = knapp.werte
        #expect(werte.map(\.art) == [.akku, .speicher, .hitze, .verbindung])
        #expect(werte.map(\.wort) == ["Akku", "Speicher", "Temperatur", "Verbindung"])
        #expect(werte.map(\.text) == [knapp.akkuText, knapp.speicherText, knapp.hitzeText, knapp.verbindungText])
        #expect(werte.map(\.problem) == [true, false, false, false])
        // „Akku knapp“ steht nicht als Satz da: Das „!“ am Akku zeigt es schon.
        #expect(knapp.fehlerSaetze.isEmpty)
        #expect(knapp.hatProblem)
    }

    @Test("Ein Fehler des Geräts bleibt als Satz und zählt für alle Werte; ohne Warnung kein Problem")
    func fehler() {
        let satz = AufnahmeSaetze.fehler("Speicher voll")
        let voll = Self.zeile([
            AufnahmeWarnung(art: .hitze, satz: AufnahmeSaetze.zuHeiss), AufnahmeWarnung(art: .fehler, satz: satz),
        ])
        #expect(voll.fehlerSaetze == [satz])
        #expect(voll.werte.allSatisfy { $0.problem })
        let ruhig = Self.zeile([])
        #expect(ruhig.fehlerSaetze.isEmpty)
        #expect(!ruhig.werte.contains { $0.problem })
    }

    @Test("Kopf der Timeline: Farbe der Stelle am Zeiger; im zweiten Kapitel die des zweiten")
    func kopfFarbe() throws {
        let plan = D8PlanTests.beispielPlan()
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 150)
        let szenen = gliederung.szenen
        let anfang = AufnahmeStellenBau.bauen(plan: plan, tempo: 150, zeigerMs: szenen[0].vonMs)
        let erstes = try #require(anfang.aktivesKapitel)
        #expect(anfang.kopfFarbe == erstes.knoten.farbe)
        // Szene 2 hat Abschnitte: Die Farbe ist die des aktiven Abschnitts (derselbe Ton wie sein Kapitel).
        let zwei = AufnahmeStellenBau.bauen(plan: plan, tempo: 150, zeigerMs: szenen[1].vonMs)
        let abschnitt = try #require(zwei.aktiverAbschnitt)
        #expect(zwei.kopfFarbe == abschnitt.knoten.farbe)
        let schluss = AufnahmeStellenBau.bauen(plan: plan, tempo: 150, zeigerMs: szenen[3].vonMs)
        let zweites = try #require(schluss.aktivesKapitel)
        #expect(schluss.kopfFarbe == zweites.knoten.farbe)
        #expect(zweites.knoten.farbe == gliederung.kapitel[1].kapitel.farbe)
    }
}
