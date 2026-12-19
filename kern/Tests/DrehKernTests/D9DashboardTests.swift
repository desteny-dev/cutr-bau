import Foundation
import Testing
@testable import DrehKern

/// Auftrag D9, Dashboard: Der Rhythmus zeigt statt „2 von 3“ eine Reihe Kugeln (erledigt = gefüllt, offen = leer).
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert.
@Suite("D9 Dashboard: Kugeln im Rhythmus")
struct D9DashboardTests {
    static func zeile(erledigt: Int, ziel: Int) -> TaktZeile {
        TaktZeile(
            formatId: nil, name: "60 Days", erledigt: erledigt, ziel: ziel, zeitraum: .woche,
            von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
    }

    @Test("Eine Kugel je Video des Ziels; gefüllt so viele wie erledigt, zuerst die gefüllten")
    func kugelnTeils() throws {
        let zeile = Self.zeile(erledigt: 2, ziel: 3)
        let kugeln = try #require(zeile.kugeln)
        #expect(kugeln.count == zeile.ziel)
        #expect(kugeln.filter { $0 }.count == zeile.erledigt)
        #expect(kugeln == [true, true, false])
        #expect(zeile.mehrAlsZiel == 0)
    }

    @Test("Nichts erledigt: alle Kugeln leer; Ziel erreicht: alle gefüllt")
    func kugelnLeerUndVoll() throws {
        let leer = try #require(Self.zeile(erledigt: 0, ziel: 4).kugeln)
        #expect(leer.count == 4)
        #expect(!leer.contains(true))
        let voll = try #require(Self.zeile(erledigt: 4, ziel: 4).kugeln)
        #expect(voll.count == 4)
        #expect(!voll.contains(false))
    }

    @Test("Über dem Ziel: alle Kugeln gefüllt, der Rest kommt als „mehr als Ziel“")
    func kugelnUeberZiel() throws {
        let zeile = Self.zeile(erledigt: 5, ziel: 3)
        let kugeln = try #require(zeile.kugeln)
        #expect(kugeln.count == zeile.ziel)
        #expect(!kugeln.contains(false))
        #expect(zeile.mehrAlsZiel == zeile.erledigt - zeile.ziel)
    }

    @Test("Ohne Ziel oder mit zu großem Ziel keine Kugeln (dann bleibt es bei Text und Balken)")
    func keineKugeln() {
        #expect(Self.zeile(erledigt: 0, ziel: 0).kugeln == nil)
        #expect(Self.zeile(erledigt: 1, ziel: TaktZeile.hoechstensKugeln + 1).kugeln == nil)
        #expect(Self.zeile(erledigt: 1, ziel: TaktZeile.hoechstensKugeln).kugeln?.count == TaktZeile.hoechstensKugeln)
    }
}
